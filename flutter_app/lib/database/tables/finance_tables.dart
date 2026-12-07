import 'package:drift/drift.dart';

import '../../domain/enums.dart';
import 'master_data_tables.dart';
import 'operations_tables.dart';

/// Cached balance per driver. The ledger in [FinancialTransactions] is the
/// source of truth; this row is a derived read model updated in the same
/// transaction as every ledger insert.
class DriverFinancialAccounts extends Table {
  TextColumn get driverId => text().references(Drivers, #id)();
  TextColumn get currency => text().withDefault(const Constant('EGP'))();
  IntColumn get confirmedBalanceMinor =>
      integer().withDefault(const Constant(0))();
  IntColumn get pendingDeltaMinor => integer().withDefault(const Constant(0))();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {driverId};
}

/// Append-only driver ledger. Rows are never updated or deleted; corrections
/// are reversal or adjustment rows that reference the original.
class FinancialTransactions extends Table {
  TextColumn get id => text()();
  TextColumn get driverId => text().references(Drivers, #id)();
  TextColumn get transactionType => textEnum<FinancialTransactionType>()();

  /// Signed amount in minor units: credit positive, debit negative.
  IntColumn get amountMinor => integer()();
  TextColumn get currency => text().withDefault(const Constant('EGP'))();
  TextColumn get relatedTripId => text().nullable().references(Trips, #id)();
  TextColumn get reversesTransactionId => text().nullable()();
  TextColumn get description => text().nullable()();
  IntColumn get transactionDate => integer()();
  TextColumn get createdByDeviceId => text().nullable()();
  TextColumn get approvalStatus => textEnum<ApprovalStatus>()();
  IntColumn get createdAt => integer()();
  IntColumn get version => integer().withDefault(const Constant(1))();

  @override
  Set<Column> get primaryKey => {id};
}
