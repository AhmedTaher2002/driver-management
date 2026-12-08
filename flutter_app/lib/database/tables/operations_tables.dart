import 'package:drift/drift.dart';

import '../../domain/enums.dart';
import 'master_data_tables.dart';

class Trips extends Table {
  TextColumn get id => text()();
  TextColumn get tripNumber => text()();
  TextColumn get driverId => text().nullable().references(Drivers, #id)();
  TextColumn get vehicleId => text().references(Vehicles, #id)();
  TextColumn get trackingDeviceImei => text().nullable()();
  TextColumn get tripSource => textEnum<TripSource>()();
  TextColumn get loadingLocation => text().nullable()();
  TextColumn get unloadingLocation => text().nullable()();
  RealColumn get startLatitude => real().nullable()();
  RealColumn get startLongitude => real().nullable()();
  RealColumn get endLatitude => real().nullable()();
  RealColumn get endLongitude => real().nullable()();
  IntColumn get startTime => integer()();
  IntColumn get endTime => integer().nullable()();
  IntColumn get tripDate => integer()();

  /// Route distance in metres, computed locally from GPS samples.
  IntColumn get distanceMeters => integer().withDefault(const Constant(0))();

  /// Provider-reported mileage in metres, when available.
  IntColumn get providerMileageMeters => integer().nullable()();
  IntColumn get tripPriceMinor => integer().withDefault(const Constant(0))();
  TextColumn get currency => text().withDefault(const Constant('EGP'))();
  TextColumn get commissionRuleId => text().nullable()();
  TextColumn get commissionSnapshotJson => text().nullable()();
  IntColumn get commissionAmountMinor => integer().nullable()();
  TextColumn get notes => text().nullable()();
  TextColumn get status => textEnum<TripStatus>()();

  /// Set when the trip's commission was paid to the driver. A settled trip can
  /// never be paid again; the payment it belongs to is named here.
  IntColumn get settledAt => integer().nullable()();
  TextColumn get settlementTransactionId => text().nullable()();
  TextColumn get createdByDeviceId => text().nullable()();
  TextColumn get detectionMetadataJson => text().nullable()();
  BoolColumn get hasDetectionUncertainty =>
      boolean().withDefault(const Constant(false))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  IntColumn get version => integer().withDefault(const Constant(1))();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
    {tripNumber},
  ];
}

class TripStops extends Table {
  TextColumn get id => text()();
  TextColumn get tripId => text().references(Trips, #id)();
  IntColumn get startedAt => integer()();
  IntColumn get endedAt => integer().nullable()();
  RealColumn get latitude => real()();
  RealColumn get longitude => real()();
  IntColumn get durationSeconds => integer().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class TripRoutePoints extends Table {
  TextColumn get id => text()();
  TextColumn get tripId => text().references(Trips, #id)();
  RealColumn get latitude => real()();
  RealColumn get longitude => real()();
  IntColumn get speedKph => integer().nullable()();
  IntColumn get course => integer().nullable()();
  IntColumn get gpsTime => integer()();
  IntColumn get accStatus => integer().nullable()();
  TextColumn get dataSource => textEnum<GpsDataSource>()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
    {tripId, gpsTime},
  ];
}

class LoadingOperations extends Table {
  TextColumn get id => text()();
  TextColumn get tripId => text().references(Trips, #id)();
  TextColumn get location => text().nullable()();
  IntColumn get occurredAt => integer().nullable()();
  TextColumn get cargoDescription => text().nullable()();
  RealColumn get quantity => real().nullable()();
  TextColumn get notes => text().nullable()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

class UnloadingOperations extends Table {
  TextColumn get id => text()();
  TextColumn get tripId => text().references(Trips, #id)();
  TextColumn get location => text().nullable()();
  IntColumn get occurredAt => integer().nullable()();
  TextColumn get cargoDescription => text().nullable()();
  RealColumn get quantity => real().nullable()();
  TextColumn get notes => text().nullable()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

class Expenses extends Table {
  TextColumn get id => text()();
  TextColumn get tripId => text().nullable().references(Trips, #id)();
  TextColumn get driverId => text().nullable().references(Drivers, #id)();
  TextColumn get vehicleId => text().nullable().references(Vehicles, #id)();
  TextColumn get category => textEnum<ExpenseCategory>()();
  IntColumn get amountMinor => integer()();
  TextColumn get currency => text().withDefault(const Constant('EGP'))();
  TextColumn get description => text().nullable()();
  IntColumn get expenseDate => integer()();
  TextColumn get approvalStatus => textEnum<ApprovalStatus>()();
  TextColumn get rejectionReason => text().nullable()();

  /// The toll card this expense was paid with, when it is a toll expense and a
  /// card was used. Null for cash and for every other category.
  TextColumn get tollCardId => text().nullable().references(TollCards, #id)();

  /// The receipt thumbnail that rides with this row: a small JPEG, base64
  /// encoded, made on the phone when the photo is saved. The full-size photo
  /// stays on the device. Null when the expense has no photo.
  TextColumn get thumbnail => text().nullable()();
  TextColumn get createdByDeviceId => text().nullable()();
  IntColumn get reviewedAt => integer().nullable()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  IntColumn get version => integer().withDefault(const Constant(1))();

  @override
  Set<Column> get primaryKey => {id};
}

class FuelRecords extends Table {
  TextColumn get id => text()();
  TextColumn get tripId => text().nullable().references(Trips, #id)();
  TextColumn get driverId => text().nullable().references(Drivers, #id)();
  TextColumn get vehicleId => text().nullable().references(Vehicles, #id)();
  IntColumn get fuelDate => integer()();
  TextColumn get stationName => text().nullable()();
  TextColumn get fuelType => text().nullable()();

  /// Litres in thousandths of a litre, integer arithmetic only.
  IntColumn get quantityMilliLitres => integer()();
  IntColumn get pricePerLitreMinor => integer()();
  IntColumn get totalCostMinor => integer()();
  TextColumn get currency => text().withDefault(const Constant('EGP'))();
  IntColumn get odometerKm => integer().nullable()();
  TextColumn get notes => text().nullable()();

  /// A driver's fill-up is a claim until an admin approves it. Rows that existed
  /// before approvals were introduced default to approved.
  TextColumn get approvalStatus =>
      textEnum<ApprovalStatus>().withDefault(const Constant('approved'))();
  TextColumn get rejectionReason => text().nullable()();
  IntColumn get reviewedAt => integer().nullable()();
  TextColumn get createdByDeviceId => text().nullable()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

/// A physical toll card the fleet uses. Several cards can exist at once; a toll
/// expense points at one, or at none when the driver paid cash.
///
/// There is no balance or top-up on the card yet: it is an identity to group
/// spending by. Balances would be a separate table when they are asked for.
class TollCards extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().withLength(min: 1, max: 120)();
  TextColumn get cardNumber => text().nullable()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  TextColumn get notes => text().nullable()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  IntColumn get version => integer().withDefault(const Constant(1))();

  @override
  Set<Column> get primaryKey => {id};
}

class MaintenanceRecords extends Table {
  TextColumn get id => text()();
  TextColumn get vehicleId => text().nullable().references(Vehicles, #id)();
  TextColumn get driverId => text().nullable().references(Drivers, #id)();
  TextColumn get tripId => text().nullable().references(Trips, #id)();
  TextColumn get type => textEnum<MaintenanceType>()();
  IntColumn get occurredAt => integer()();
  IntColumn get odometerKm => integer().nullable()();
  IntColumn get costMinor => integer().withDefault(const Constant(0))();
  TextColumn get currency => text().withDefault(const Constant('EGP'))();
  TextColumn get description => text().nullable()();

  /// A driver's maintenance record is a claim until an admin approves it.
  TextColumn get approvalStatus =>
      textEnum<ApprovalStatus>().withDefault(const Constant('approved'))();
  TextColumn get rejectionReason => text().nullable()();
  IntColumn get reviewedAt => integer().nullable()();
  TextColumn get createdByDeviceId => text().nullable()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  IntColumn get version => integer().withDefault(const Constant(1))();

  @override
  Set<Column> get primaryKey => {id};
}

class Attachments extends Table {
  TextColumn get id => text()();
  TextColumn get ownerType => textEnum<AttachmentOwnerType>()();
  TextColumn get ownerId => text()();
  TextColumn get kind => textEnum<AttachmentKind>()();
  TextColumn get localPath => text()();
  TextColumn get mimeType => text()();
  IntColumn get byteSize => integer()();
  TextColumn get sha256 => text()();
  IntColumn get createdAt => integer()();
  IntColumn get transferredAt => integer().nullable()();

  /// Where the server replica serves this photo from, once it has been
  /// uploaded. Null for a photo that only exists on this device so far.
  TextColumn get remoteUrl => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class CommissionSnapshots extends Table {
  TextColumn get id => text()();
  TextColumn get tripId => text().references(Trips, #id)();
  TextColumn get ruleId => text().nullable()();
  TextColumn get ruleJson => text()();
  IntColumn get amountMinor => integer()();
  TextColumn get currency => text()();
  IntColumn get computedAt => integer()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
    {tripId},
  ];
}

class Notifications extends Table {
  TextColumn get id => text()();
  TextColumn get type => textEnum<NotificationType>()();
  TextColumn get title => text()();
  TextColumn get body => text().nullable()();
  TextColumn get entityType => text().nullable()();
  TextColumn get entityId => text().nullable()();
  IntColumn get createdAt => integer()();
  IntColumn get readAt => integer().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}
