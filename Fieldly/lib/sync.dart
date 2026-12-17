import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'dart:math';

import 'package:sqflite/sqflite.dart';

import 'store.dart';

typedef Ack = ({String id, String digest});
typedef Upload = Future<Ack> Function(VisitRow visit);

class Rejected implements Exception {
  const Rejected(this.status, {this.retryAfter});
  final int status;
  final Duration? retryAfter;
  bool get permanent =>
      status >= 400 && status < 500 && ![408, 425, 429].contains(status);
}

// Hash immutable business fields only. Keep one copy of the photo bytes.
String payload(VisitRow row) => jsonEncode({
  for (final key in ['id', 'shop', 'outcome', 'note', 'created', 'day'])
    key: row[key],
  'photoHash': row['photo'] == null
      ? null
      : sha256.convert(row['photo'] as List<int>).toString(),
});
Ack acknowledgement(VisitRow row) => (
  id: row['id'] as String,
  digest: sha256.convert(utf8.encode(payload(row))).toString(),
);

class DemoServer {
  DemoServer(this.db, {this.delay = const Duration(milliseconds: 850)});
  final Database db;
  final Duration delay;
  bool failNext = false, loseResponse = false;
  Future<Ack> send(VisitRow visit) async {
    await Future<void>.delayed(delay);
    if (failNext) {
      failNext = false;
      throw const Rejected(503);
    }
    final ack = acknowledgement(visit);
    await db.transaction((tx) async {
      final receipt = {
        'payload': payload(visit),
        'digest': ack.digest,
        'received': DateTime.now().millisecondsSinceEpoch,
      };
      await tx.insert('receipts', {
        'id': ack.id,
        ...receipt,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
      final existing = (await tx.query(
        'receipts',
        where: 'id=?',
        whereArgs: [ack.id],
      )).single;
      if (existing['digest'] == null) {
        // v1 stored only IDs. Hydrate on the first replay.
        await tx.update(
          'receipts',
          receipt,
          where: 'id=?',
          whereArgs: [ack.id],
        );
      } else if (existing['digest'] != ack.digest ||
          existing['payload'] != receipt['payload']) {
        throw const Rejected(409);
      }
    });
    if (loseResponse) {
      loseResponse = false;
      throw TimeoutException('Lost acknowledgement');
    }
    return ack;
  }
}

class SyncEngine {
  SyncEngine(
    this.store,
    this.upload,
    this.changed, {
    this.clock = DateTime.now,
    Random? random,
  }) : random = random ?? Random();
  final Random random;
  final VisitStore store;
  final Upload upload;
  final void Function() changed;
  final DateTime Function() clock;
  bool online = false,
      _again = false,
      _disposed = false,
      _manual = false,
      storageError = false;
  String? active;
  Timer? _timer;
  Future<void>? _running;
  int get now => clock().millisecondsSinceEpoch;

  Future<void> run({bool retry = false}) {
    _again = true;
    _manual |= retry;
    return _running ??= _drain().whenComplete(() {
      _running = null;
    });
  }

  Future<void> _drain() async {
    try {
      do {
        _again = false;
        _timer?.cancel();
        if (!online || _disposed) return;
        if (_manual) {
          _manual = false;
          await store.retry();
        }
        storageError = false;
        while (online && !_disposed) {
          final row = await store.claim(now);
          if (row == null) {
            final due = await store.nextDue();
            if (due != null && !_disposed) {
              _timer = Timer(Duration(milliseconds: max(0, due - now)), run);
            }
            break;
          }
          final id = row['id'] as String;
          active = id;
          changed();
          try {
            final expected = acknowledgement(row);
            final ack = await upload(row).timeout(const Duration(seconds: 15));
            if (ack != expected) throw const Rejected(409);
          } catch (error) {
            final count = row['attempts'] as int;
            final failure = error is Rejected ? error : null;
            final cap = min<int>(300000, 5000 << min<int>(6, count));
            final delay = max(
              failure?.retryAfter?.inMilliseconds ?? 0,
              1000 + random.nextInt(cap - 999),
            );
            await store.finish(row, {
              'attempts': count + 1,
              'due': now + delay,
              'problem': failure?.permanent == true
                  ? (failure!.status == 409
                        ? 'Conflicting visit. Original kept on device.'
                        : 'Upload rejected. Check the visit before retrying.')
                  : null,
            });
            active = null;
            changed();
            continue;
          }
          await store.finish(row, {'synced': now});
          active = null;
          changed();
        }
      } while (_again);
    } catch (_) {
      storageError = true;
      if (!_disposed) _timer = Timer(const Duration(seconds: 30), run);
    } finally {
      active = null;
      if (!_disposed) changed();
    }
  }

  void dispose() {
    _disposed = true;
    _timer?.cancel();
  }
}
