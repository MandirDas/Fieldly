import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:fieldly/store.dart';
import 'package:fieldly/sync.dart';
import 'package:fieldly/visit_form.dart';
import 'package:fieldly/visuals.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class FullStore extends VisitStore {
  FullStore(super.db);
  @override
  Future<void> save(
    String shop,
    int outcome,
    String note, {
    Uint8List? photo,
    DateTime? time,
  }) async {
    throw const FileSystemException('No space');
  }
}

void main() {
  sqfliteFfiInit();
  late VisitStore store;
  late Directory dir;
  late String path;
  final date = DateTime(2026, 12, 17);
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('fieldly');
    path = '${dir.path}/test.db';
    store = await VisitStore.open(databaseFactoryFfi, path);
  });
  tearDown(() async {
    await store.db.close();
    await dir.delete(recursive: true);
  });

  test(
    'offline visit and photo survive restart and sync on another day',
    () async {
      await store.save(
        'Corner',
        1,
        'note',
        time: date,
        photo: Uint8List.fromList([1, 2]),
      );
      await store.db.close();
      store = await VisitStore.open(databaseFactoryFfi, path);
      expect((await store.today(date)).single['note'], 'note');
      expect(await store.today(date.add(const Duration(days: 1))), isEmpty);
      final sent = <VisitRow>[];
      final engine = SyncEngine(store, (v) async {
        sent.add(v);
        return acknowledgement(v);
      }, () {});
      addTearDown(engine.dispose);
      await engine.run();
      expect(sent, isEmpty);
      engine.online = true;
      await engine.run();
      expect(sent.single['photo'], [1, 2]);
      expect(await store.pending(), 0);
    },
  );

  test(
    'lost acknowledgement survives restart and retry is idempotent',
    () async {
      await store.save('A', 0, '', time: date);
      var time = date;
      var calls = 0;
      Future<Ack> upload(VisitRow row) async {
        final stub = DemoServer(store.db, delay: Duration.zero)
          ..loseResponse = ++calls == 1;
        return stub.send(row);
      }

      SyncEngine worker() =>
          SyncEngine(store, upload, () {}, clock: () => time)..online = true;
      final first = worker();
      await first.run();
      first.dispose();
      await store.db.close();
      store = await VisitStore.open(databaseFactoryFfi, path);
      final second = worker();
      addTearDown(second.dispose);
      await second.run();
      expect(calls, 1);
      expect(await store.pending(), 1);
      time = time.add(const Duration(seconds: 5));
      await second.run();
      await second.run();
      expect(calls, 2);
      expect(await store.pending(), 0);
      expect(await store.db.query('receipts'), hasLength(1));
    },
  );

  test('concurrent triggers share one worker and failures do not block other shops', () async {
    await store.save('A', 0, '', time: date);
    await store.save('B', 1, '', time: date.add(const Duration(seconds: 1)));
    final calls = <String>[];
    final engine = SyncEngine(store, (v) async {
      calls.add(v['shop'] as String);
      if (calls.length == 1) throw Exception();
      return acknowledgement(v);
    }, () {})..online = true;
    addTearDown(engine.dispose);
    await Future.wait([engine.run(), engine.run()]);
    expect(calls, ['A', 'B']);
    await engine.run(retry: true);
    expect(calls, ['A', 'B', 'A']);
  });

  testWidgets('empty form explains both missing fields', (tester) async {
    await tester.pumpWidget(MaterialApp(home: VisitForm(store)));
    await tester.tap(find.text('Save visit'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a shop name'), findsOneWidget);
    expect(find.text('Choose an outcome'), findsOneWidget);
  });
  testWidgets('summary and populated card fit compact screen', (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              SummaryCard(total: 2, synced: 1, date: date),
              VisitTile(
                row: {
                  'shop': 'Market',
                  'outcome': 0,
                  'created': 0,
                  'attempts': 0,
                },
                active: false,
                open: () {},
              ),
            ],
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });
  testWidgets('storage error leaves a retryable draft', (tester) async {
    await tester.pumpWidget(MaterialApp(home: VisitForm(FullStore(store.db))));
    await tester.enterText(find.byType(TextField).first, 'Hill Market');
    await tester.tap(find.text('No order'));
    await tester.tap(find.text('Save visit'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Couldn’t save'), findsOneWidget);
    expect(find.text('Hill Market'), findsOneWidget);
    expect(find.text('Save visit'), findsOneWidget);
  });

  test('stale worker cannot acknowledge a reclaimed visit', () async {
    await store.save('A', 0, '');
    final first = (await store.claim(1))!;
    expect(await store.claim(2), isNull);
    final recovered = (await store.claim(30002))!;
    await store.finish(first, {'synced': 1});
    expect(await store.pending(), 1);
    await store.finish(recovered, {'synced': 30003});
    expect(await store.pending(), 0);
  });

  test('two workers claim a visit once', () async {
    await store.save('A', 0, '');
    var calls = 0;
    Future<Ack> upload(VisitRow v) async {
      calls++;
      await Future<void>.delayed(const Duration(milliseconds: 10));
      return acknowledgement(v);
    }

    final workers = List.generate(
      2,
      (_) => SyncEngine(store, upload, () {})..online = true,
    );
    for (final w in workers) {
      addTearDown(w.dispose);
    }
    await Future.wait(workers.map((w) => w.run()));
    expect(calls, 1);
  });

  test('conflicts and incorrect acknowledgements stay local without blocking others', () async {
    for (final shop in ['Conflict', 'Mismatch', 'OK']) {
      await store.save(shop, 1, '', time: date);
    }
    final stub = DemoServer(store.db, delay: Duration.zero);
    final row = (await store.db.query(
      'visits',
      where: "shop='Conflict'",
    )).single;
    await stub.send({...row, 'note': 'different'});
    final worker = SyncEngine(store, (v) async {
      if (v['shop'] == 'Mismatch') return (id: 'wrong', digest: 'bad');
      return stub.send(v);
    }, () {})..online = true;
    addTearDown(worker.dispose);
    await worker.run();
    expect(await store.pending(), 2);
    expect(await store.nextDue(), isNull);
    expect(
      (await store.today(date)).where((v) => v['problem'] != null),
      hasLength(2),
    );
    expect(await store.db.query('receipts'), hasLength(2));
  });

  test(
    'seeded transport failures converge and never duplicate accepted IDs',
    () async {
      final faults = Random(74);
      var time = date;
      final stub = DemoServer(store.db, delay: Duration.zero);
      final worker = SyncEngine(
        store,
        (v) async {
          if (time == date) {
            final fault = faults.nextInt(3);
            if (fault == 0) {
              throw const Rejected(429, retryAfter: Duration(seconds: 60));
            }
            stub.loseResponse = fault == 1;
          }
          return stub.send(v);
        },
        () {},
        clock: () => time,
        random: Random(123),
      )..online = true;
      addTearDown(worker.dispose);
      for (var i = 0; i < 100; i++) {
        await store.save('Shop $i', 1, '', time: date);
      }
      await worker.run();
      final delays = (await store.db.query(
        'visits',
        where: 'synced IS NULL',
      )).map((v) => (v['due'] as int) - date.millisecondsSinceEpoch).toSet();
      expect(delays, contains(60000));
      expect(
        delays.where((d) => d >= 1000 && d <= 5000).length,
        greaterThan(1),
      );
      time = date.add(const Duration(minutes: 1));
      await worker.run();
      expect(await store.pending(), 0);
      expect(await store.db.query('receipts'), hasLength(100));
    },
  );

  test(
    'version 1 upgrade preserves pending visits and legacy receipts',
    () async {
      await store.db.close();
      final oldPath = '${dir.path}/legacy.db';
      final old = await databaseFactoryFfi.openDatabase(
        oldPath,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, _) async {
            await db.execute(
              '''CREATE TABLE visits(id TEXT PRIMARY KEY, shop TEXT, outcome INTEGER, note TEXT, photo BLOB, created INTEGER, day TEXT, synced INTEGER, attempts INTEGER, due INTEGER)''',
            );
            await db.execute('CREATE TABLE receipts(id TEXT PRIMARY KEY)');
            await db.execute(
              "INSERT INTO visits VALUES ('old','Corner',1,'hello',NULL,1,'2026-12-17',NULL,2,0)",
            );
            await db.execute("INSERT INTO receipts VALUES ('old')");
          },
        ),
      );
      await old.close();
      store = await VisitStore.open(databaseFactoryFfi, oldPath);
      expect((await store.today(date)).single['note'], 'hello');
      final worker = SyncEngine(
        store,
        DemoServer(store.db, delay: Duration.zero).send,
        () {},
      )..online = true;
      addTearDown(worker.dispose);
      await worker.run();
      expect(await store.pending(), 0);
      expect((await store.db.query('receipts')).single['digest'], isNotNull);
    },
  );
}
