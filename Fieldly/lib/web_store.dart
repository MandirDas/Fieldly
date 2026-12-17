import 'dart:js_interop';

import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

import 'store.dart';

Future<VisitStore> openStore() =>
    VisitStore.open(databaseFactoryFfiWeb, 'fieldly.db');

@JS('BroadcastChannel')
extension type _Channel._(JSObject _) implements JSObject {
  external _Channel(String name);
  external set onmessage(JSFunction listener);
  external void postMessage(JSString value);
  external void close();
}

class TabUpdates {
  _Channel? _channel;
  TabUpdates(void Function() refresh) {
    try {
      _channel = _Channel('fieldly-visits')
        ..onmessage = ((JSAny? _) => refresh()).toJS;
    } catch (_) {
      /* Older browsers refresh on resume. */
    }
  }
  void notify() => _channel?.postMessage('refresh'.toJS);
  void close() => _channel?.close();
}
