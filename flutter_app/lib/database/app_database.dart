import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';

import '../domain/enums.dart';
import 'tables/finance_tables.dart';
import 'tables/master_data_tables.dart';
import 'tables/operations_tables.dart';
import 'tables/server_sync_tables.dart';
import 'tables/sync_tables.dart';
import 'tables/system_tables.dart';
import 'tables/tracking_tables.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [
    // Master data
    Owners,
    Drivers,
    Vehicles,
    VehicleAssignments,
    CommissionRules,
    // Tracking
    TrackingProviderAccounts,
    TrackingDevices,
    TrackingPoints,
    VehicleMovementEvents,
    TripDetectionStates,
    // Operations
    Trips,
    TripStops,
    TripRoutePoints,
    LoadingOperations,
    UnloadingOperations,
    Expenses,
    FuelRecords,
    MaintenanceRecords,
    TollCards,
    Attachments,
    CommissionSnapshots,
    Notifications,
    // Finance
    DriverFinancialAccounts,
    FinancialTransactions,
    StatementSettlements,
    StatementSettlementEvents,
    // Sync
    DeviceIdentities,
    TrustedDevices,
    SyncOutbox,
    SyncInbox,
    SyncHistory,
    SyncConflicts,
    // Server replica
    ServerSyncState,
    ServerIdMap,
    // System
    AuditLogs,
    BackupHistory,
    AppSettings,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  @override
  int get schemaVersion => 8;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
    },
    onUpgrade: (m, from, to) async {
      // v2 added driver-recorded maintenance. Older databases keep their data
      // and only gain the new table.
      if (from < 2) {
        await m.createTable(maintenanceRecords);
        await m.createTable(tollCards);
        await m.addColumn(expenses, expenses.tollCardId);
      }
      if (from < 8) {
        // v8 adds the receipt thumbnail that travels inside the expense row, so
        // the owner sees the receipt even with no photo bucket configured.
        await m.addColumn(expenses, expenses.thumbnail);
      }
      if (from < 7) {
        // v7 added the connection to the server replica: where the pull got to,
        // the measured clock offset, and the local-id to server-id map. Photos
        // also learn the URL the server serves them from.
        await m.createTable(serverSyncState);
        await m.createTable(serverIdMap);
        await m.addColumn(attachments, attachments.remoteUrl);
      }
      if (from < 6) {
        // v6 added statement settlement marks: a line of the driver statement
        // can be marked as accounted for, with a history of every mark and
        // un-mark. Existing data is untouched.
        await m.createTable(statementSettlements);
        await m.createTable(statementSettlementEvents);
      }
      if (from < 5) {
        // v5 added car owners: a super admin creates owners, each owner admin
        // sees only his own vehicles and drivers.
        await m.createTable(owners);
        await m.addColumn(drivers, drivers.ownerId);
        await m.addColumn(vehicles, vehicles.ownerId);
      }
      if (from < 4) {
        // Trip settlement: which payment covered this trip's commission.
        await m.addColumn(trips, trips.settledAt);
        await m.addColumn(trips, trips.settlementTransactionId);
      }
      if (from == 2) {
        // Approvals for fuel and maintenance. Existing rows keep working: the
        // column defaults to approved.
        await m.addColumn(fuelRecords, fuelRecords.approvalStatus);
        await m.addColumn(fuelRecords, fuelRecords.rejectionReason);
        await m.addColumn(fuelRecords, fuelRecords.reviewedAt);
        await m.addColumn(
          maintenanceRecords,
          maintenanceRecords.approvalStatus,
        );
        await m.addColumn(
          maintenanceRecords,
          maintenanceRecords.rejectionReason,
        );
        await m.addColumn(maintenanceRecords, maintenanceRecords.reviewedAt);
      }
    },
    beforeOpen: (details) async {
      // Foreign keys are off by default in SQLite and must be enabled per
      // connection.
      await customStatement('PRAGMA foreign_keys = ON');
      await customStatement('PRAGMA journal_mode = WAL');
    },
  );
}

/// Opens the local database.
///
/// The database is always encrypted at rest with SQLCipher. [hexKey] is a
/// 64-character hexadecimal key held in the platform secure storage, never in
/// the database or in application settings.
class DatabaseOpener {
  const DatabaseOpener._();

  static QueryExecutor openEncrypted({
    required File file,
    required String hexKey,
    bool logStatements = false,
  }) {
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(hexKey)) {
      throw ArgumentError('database key must be 64 lowercase hex characters');
    }
    return NativeDatabase.createInBackground(
      file,
      logStatements: logStatements,
      setup: (raw) {
        // Must be the first statement executed on the connection.
        raw.execute("PRAGMA key = '$hexKey'");
        raw.execute('PRAGMA cipher_memory_security = ON');
      },
    );
  }

  /// In-memory database used by tests. Never used by the app itself.
  static QueryExecutor openInMemory() => NativeDatabase.memory();
}
