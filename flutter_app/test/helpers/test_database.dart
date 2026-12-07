import 'package:drift/native.dart';

import 'package:fleet_system/database/app_database.dart';

/// Opens an in-memory database for tests, with the same schema and migrations
/// the app uses.
Future<AppDatabase> openTestDatabase() async {
  final db = AppDatabase(NativeDatabase.memory());
  await db.customSelect('SELECT 1').get();
  return db;
}
