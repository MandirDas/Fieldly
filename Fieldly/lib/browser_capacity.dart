import 'dart:js_interop';

import 'capacity.dart';

@JS('navigator.storage.persist')
external JSPromise<JSBoolean> _persist();
@JS('navigator.storage.estimate')
external JSPromise<Estimate> _estimate();

extension type Estimate(JSObject _) implements JSObject {
  external double? get usage;
  external double? get quota;
}

bool _requested = false;

Future<void> checkCapacity(int bytes) async {
  if (!_requested) {
    _requested = true;
    try {
      await _persist().toDart;
    } catch (_) {
      /* Optional browser capability. */
    }
  }
  // Estimates are advisory. SQLite remains the authority on write success.
  try {
    final info = await _estimate().toDart;
    if (info.quota != null &&
        info.usage != null &&
        info.quota! - info.usage! < bytes) {
      throw StorageFull();
    }
  } on StorageFull {
    rethrow;
  } catch (_) {
    /* Continue on unsupported browsers. */
  }
}
