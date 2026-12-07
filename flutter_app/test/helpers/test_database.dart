import 'package:drift/native.dart';

import 'package:fleet_system/database/app_database.dart';

/// Opens an in-memory database for tests, with the same schema and migrations
/// the app uses.
Future<AppDatabase> openTestDatabase() async {
  final db = AppDatabase(NativeDatabase.memory());
  await db.customSelect('SELECT 1').get();
  return db;
}

/// Seeds one driver, because the settlement marks and the ledger point at a
/// driver row and foreign keys are on in tests.
Future<void> seedDriver(
  AppDatabase db, {
  String id = 'drv-1',
  String fullName = 'Test Driver',
  String phoneNumber = '01000000000',
  int now = 0,
}) {
  return db
      .into(db.drivers)
      .insert(
        DriversCompanion.insert(
          id: id,
          fullName: fullName,
          phoneNumber: phoneNumber,
          createdAt: now,
          updatedAt: now,
        ),
      );
}
