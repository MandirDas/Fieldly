import 'dart:typed_data';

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
        version: 1,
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
        },
      ),
    );
    return VisitStore(db);
  }

  Future<void> save(
    String shop,
    int outcome,
    String note, {
    Uint8List? photo,
    DateTime? time,
  }) async {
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
    SELECT id,shop,outcome,note,created,synced,attempts,photo IS NOT NULL AS attached
    FROM visits WHERE day=? ORDER BY created DESC, rowid DESC''',
    [day(date)],
  );

  Future<int> pending() async => Sqflite.firstIntValue(
    await db.rawQuery('SELECT count(*) FROM visits WHERE synced IS NULL'),
  )!;
  Future<int?> nextDue() async => Sqflite.firstIntValue(
    await db.rawQuery('SELECT min(due) FROM visits WHERE synced IS NULL'),
  );
  Future<VisitRow?> next(int now) async => (await db.query(
    'visits',
    where: 'synced IS NULL AND due<=?',
    whereArgs: [now],
    orderBy: 'created',
    limit: 1,
  )).firstOrNull;
  Future<void> update(String id, VisitRow fields) async {
    await db.update(
      'visits',
      fields,
      where: 'id=? AND synced IS NULL',
      whereArgs: [id],
    );
  }

  Future<void> retry() async {
    await db.execute('UPDATE visits SET due=0 WHERE synced IS NULL');
  }
}
