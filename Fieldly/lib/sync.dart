import 'dart:async';
import 'dart:math';

import 'package:sqflite/sqflite.dart';

import 'store.dart';

typedef Upload = Future<void> Function(VisitRow visit);

// Simulate an idempotent server. Receipt and local acknowledgement are
// intentionally separate commits so we can test losing the response.
class DemoServer {
  DemoServer(this.db);
  final Database db;
  bool failNext = false;
  Future<void> send(VisitRow visit) async {
    await Future<void>.delayed(const Duration(milliseconds: 850));
    if (failNext) {
      failNext = false;
      throw TimeoutException('Demo');
    }
    await db.insert('receipts', {
      'id': visit['id'],
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
  }
}

class SyncEngine {
  SyncEngine(
    this.store,
    this.upload,
    this.changed, {
    this.clock = DateTime.now,
  });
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
          final row = await store.next(now);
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
            await upload(row).timeout(const Duration(seconds: 15));
          } catch (_) {
            final count = row['attempts'] as int;
            await store.update(id, {
              'attempts': count + 1,
              'due': now + 1000 * min(300, 5 << min(6, count)),
            });
            active = null;
            changed();
            continue;
          }
          await store.update(id, {'synced': now});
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
