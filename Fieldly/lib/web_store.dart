import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

import 'store.dart';

Future<VisitStore> openStore() =>
    VisitStore.open(databaseFactoryFfiWeb, 'fieldly.db');
