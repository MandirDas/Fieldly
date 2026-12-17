import 'package:sqflite/sqflite.dart';

import 'store.dart';

Future<VisitStore> openStore() async =>
    VisitStore.open(databaseFactory, '${await getDatabasesPath()}/fieldly.db');
