import 'dart:typed_data';
import 'dart:convert';

import 'capacity.dart' if (dart.library.js_interop) 'browser_capacity.dart';

import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

String day(DateTime t) => t.toLocal().toIso8601String().substring(0, 10);
typedef VisitRow = Map<String, Object?>;

class VisitStore {
  VisitStore(this.db);
  final Database db;
  static Future<VisitStore> open(DatabaseFactory factory, String path) async {
    final db = await factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 2,
        onUpgrade: (db, old, _) => _upgrade(db),
        onOpen: (db) => db.execute(
          'CREATE TABLE IF NOT EXISTS demo(offline INTEGER PRIMARY KEY)',
        ),
        onCreate: (db, _) async {
          await db.execute(
            '''CREATE TABLE visits(
          id TEXT PRIMARY KEY, shop TEXT NOT NULL CHECK(length(trim(shop))>0),
          outcome INTEGER NOT NULL CHECK(outcome BETWEEN 0 AND 3),
          note TEXT NOT NULL, photo BLOB, created INTEGER NOT NULL, day TEXT NOT NULL,
          synced INTEGER, attempts INTEGER NOT NULL DEFAULT 0, due INTEGER NOT NULL DEFAULT 0)''',
          );
          await db.execute('CREATE INDEX by_day ON visits(day, created)');
          await db.execute(
            'CREATE INDEX outstanding ON visits(due) WHERE synced IS NULL',
          );
          await db.execute('CREATE TABLE receipts(id TEXT PRIMARY KEY)');
          await _upgrade(db);
        },
      ),
    );
    return VisitStore(db);
  }

  static Future<void> _upgrade(Database db) async {
    await db.execute('ALTER TABLE visits ADD COLUMN problem TEXT');
    await db.execute('ALTER TABLE visits ADD COLUMN owner TEXT');
    await db.execute(
      'ALTER TABLE visits ADD COLUMN expires INTEGER NOT NULL DEFAULT 0',
    );
    await db.execute('ALTER TABLE receipts ADD COLUMN payload TEXT');
    await db.execute('ALTER TABLE receipts ADD COLUMN digest TEXT');
    await db.execute('ALTER TABLE receipts ADD COLUMN received INTEGER');
  }

  Future<void> save(
    String shop,
    int outcome,
    String note, {
    Uint8List? photo,
    DateTime? time,
  }) async {
    await checkCapacity(utf8.encode(shop + note).length + (photo?.length ?? 0));
    final now = time ?? DateTime.now();
    await db.insert('visits', {
      'id': const Uuid().v4(),
      'shop': shop.trim(),
      'outcome': outcome,
      'note': note.trim(),
      'photo': photo,
      'created': now.millisecondsSinceEpoch,
      'day': day(now),
    });
  }

  Future<List<VisitRow>> today(DateTime date) => db.rawQuery(
    '''
    SELECT id,shop,outcome,note,created,synced,attempts,problem,photo IS NOT NULL AS attached
    FROM visits WHERE day=? ORDER BY created DESC, rowid DESC''',
    [day(date)],
  );

  Future<int> pending() async => Sqflite.firstIntValue(
    await db.rawQuery('SELECT count(*) FROM visits WHERE synced IS NULL'),
  )!;
  Future<int?> nextDue() async => Sqflite.firstIntValue(
    await db.rawQuery(
      'SELECT min(max(due,expires)) FROM visits WHERE synced IS NULL AND problem IS NULL',
    ),
  );
  // Claims expire after a crash. Only the current token can finish a claim.
  Future<VisitRow?> claim(int now) => db.transaction((tx) async {
    final token = const Uuid().v4();
    final count = await tx.rawUpdate(
      '''
      UPDATE visits SET owner=?, expires=? WHERE id=(
        SELECT id FROM visits WHERE synced IS NULL AND problem IS NULL
        AND due<=? AND expires<=? ORDER BY created,rowid LIMIT 1
      )''',
      [token, now + 30000, now, now],
    );
    if (count == 0) return null;
    return (await tx.query(
      'visits',
      where: 'owner=?',
      whereArgs: [token],
    )).single;
  });

  Future<void> finish(VisitRow row, VisitRow fields) async {
    await db.update(
      'visits',
      {...fields, 'owner': null, 'expires': 0},
      where: 'id=? AND owner=? AND synced IS NULL',
      whereArgs: [row['id'], row['owner']],
    );
  }

  Future<void> retry() async {
    await db.execute(
      'UPDATE visits SET due=0,problem=NULL WHERE synced IS NULL AND owner IS NULL',
    );
  }
}
