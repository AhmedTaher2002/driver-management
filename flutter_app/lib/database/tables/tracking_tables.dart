import 'package:drift/drift.dart';

import '../../domain/enums.dart';
import 'master_data_tables.dart';

class TrackingProviderAccounts extends Table {
  TextColumn get id => text()();
  TextColumn get provider => text().withDefault(const Constant('etrack'))();
  TextColumn get accountName => text()();

  /// Reference to the secure-storage entry holding the credential. The secret
  /// itself is never written to the database.
  TextColumn get credentialRef => text()();
  IntColumn get tokenExpiresAt => integer().nullable()();
  IntColumn get lastAuthenticatedAt => integer().nullable()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  IntColumn get createdAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

class TrackingDevices extends Table {
  TextColumn get id => text()();
  TextColumn get imei => text().withLength(min: 14, max: 17)();
  TextColumn get deviceName => text().nullable()();
  TextColumn get deviceType => text().nullable()();
  TextColumn get plateNumber => text().nullable()();
  TextColumn get simCard => text().nullable()();
  TextColumn get iccid => text().nullable()();
  IntColumn get activatedTime => integer().nullable()();
  IntColumn get platformDueTime => integer().nullable()();
  TextColumn get providerAccountId =>
      text().nullable().references(TrackingProviderAccounts, #id)();
  TextColumn get vehicleId => text().nullable().references(Vehicles, #id)();
  BoolColumn get isEnabled => boolean().withDefault(const Constant(true))();
  IntColumn get lastSeenAt => integer().nullable()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
    {imei},
  ];
}

class TrackingPoints extends Table {
  TextColumn get id => text()();
  TextColumn get imei => text()();
  TextColumn get vehicleId => text().nullable()();
  RealColumn get latitude => real()();
  RealColumn get longitude => real()();
  IntColumn get speedKph => integer().nullable()();
  IntColumn get course => integer().nullable()();

  /// Provider GPS time, epoch milliseconds UTC.
  IntColumn get gpsTime => integer()();

  /// Provider server time, epoch milliseconds UTC.
  IntColumn get serverTime => integer().nullable()();
  IntColumn get accStatus => integer().nullable()();
  TextColumn get dataSource => textEnum<GpsDataSource>()();
  TextColumn get tripId => text().nullable()();
  BoolColumn get isValid => boolean().withDefault(const Constant(true))();
  TextColumn get invalidReason => text().nullable()();
  IntColumn get createdAt => integer()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
    {imei, gpsTime, dataSource},
  ];
}

class VehicleMovementEvents extends Table {
  TextColumn get id => text()();
  TextColumn get vehicleId => text().nullable().references(Vehicles, #id)();
  TextColumn get imei => text()();
  TextColumn get eventType => text()();
  IntColumn get occurredAt => integer()();
  RealColumn get latitude => real().nullable()();
  RealColumn get longitude => real().nullable()();
  IntColumn get speedKph => integer().nullable()();
  TextColumn get detailsJson => text().nullable()();
  IntColumn get createdAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Persisted state of the automatic trip detector, one row per tracking device.
/// Survives restarts and reboots so a trip is never created twice.
class TripDetectionStates extends Table {
  TextColumn get imei => text()();
  TextColumn get vehicleId => text().nullable()();
  TextColumn get state => textEnum<DetectionPhase>()();
  TextColumn get activeTripId => text().nullable()();
  IntColumn get consecutiveMovementSamples =>
      integer().withDefault(const Constant(0))();
  IntColumn get candidateSince => integer().nullable()();
  IntColumn get lastMovementAt => integer().nullable()();
  IntColumn get lastSampleAt => integer().nullable()();
  IntColumn get stopSince => integer().nullable()();
  RealColumn get lastLatitude => real().nullable()();
  RealColumn get lastLongitude => real().nullable()();
  IntColumn get lastSpeedKph => integer().nullable()();
  IntColumn get lastAccStatus => integer().nullable()();
  BoolColumn get hasUncertainty =>
      boolean().withDefault(const Constant(false))();
  TextColumn get uncertaintyReason => text().nullable()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {imei};
}
