import 'dart:async';
import 'dart:io';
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
      final engine = SyncEngine(store, (v) async => sent.add(v), () {});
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
      Future<void> upload(VisitRow row) async {
        await store.db.insert('receipts', {
          'id': row['id'],
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
        if (++calls == 1) throw TimeoutException('lost response');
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
}
