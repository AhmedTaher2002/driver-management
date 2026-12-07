import 'package:drift/drift.dart';

import '../../domain/enums.dart';

/// A car owner: the account that groups a set of vehicles and drivers. Only
/// the super admin creates owners; an owner admin never sees another owner's
/// rows.
class Owners extends Table {
  TextColumn get id => text()();
  TextColumn get companyName => text().withLength(min: 1, max: 200)();
  TextColumn get ownerName => text().withLength(min: 1, max: 200)();
  TextColumn get phoneNumber => text().withLength(min: 3, max: 32)();
  TextColumn get email => text().nullable()();
  TextColumn get city => text().nullable()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  IntColumn get version => integer().withDefault(const Constant(1))();

  @override
  Set<Column> get primaryKey => {id};
}

class Drivers extends Table {
  TextColumn get id => text()();
  TextColumn get ownerId => text().nullable().references(Owners, #id)();
  TextColumn get fullName => text().withLength(min: 1, max: 200)();
  TextColumn get phoneNumber => text().withLength(min: 3, max: 32)();
  TextColumn get address => text().nullable()();
  TextColumn get licenseNumber => text().nullable()();
  IntColumn get licenseExpiryDate => integer().nullable()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  TextColumn get deviceIdentityId => text().nullable()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  IntColumn get version => integer().withDefault(const Constant(1))();

  @override
  Set<Column> get primaryKey => {id};
}

class Vehicles extends Table {
  TextColumn get id => text()();
  TextColumn get ownerId => text().nullable().references(Owners, #id)();
  TextColumn get registrationNumber => text().withLength(min: 1, max: 32)();
  TextColumn get vehicleName => text().withLength(min: 1, max: 120)();
  TextColumn get vehicleType => text().nullable()();
  TextColumn get brand => text().nullable()();
  TextColumn get model => text().nullable()();
  IntColumn get modelYear => integer().nullable()();
  TextColumn get chassisNumber => text().nullable()();
  TextColumn get notes => text().nullable()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  IntColumn get version => integer().withDefault(const Constant(1))();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
    {registrationNumber},
  ];
}

/// One row per assignment period. The current driver of a vehicle is the row
/// with a null [unassignedAt]. Historical trips keep their own driverId, so a
/// reassignment never rewrites history.
class VehicleAssignments extends Table {
  TextColumn get id => text()();
  TextColumn get vehicleId => text().references(Vehicles, #id)();
  TextColumn get driverId => text().references(Drivers, #id)();
  IntColumn get assignedAt => integer()();
  IntColumn get unassignedAt => integer().nullable()();
  TextColumn get assignedByDeviceId => text().nullable()();
  TextColumn get note => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class CommissionRules extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get ruleType => textEnum<CommissionRuleType>()();

  /// Basis points for percentage rules (10000 = 100%), minor units for fixed.
  IntColumn get value => integer()();
  TextColumn get currency => text().withDefault(const Constant('EGP'))();
  TextColumn get driverId => text().nullable().references(Drivers, #id)();
  TextColumn get vehicleId => text().nullable().references(Vehicles, #id)();
  IntColumn get effectiveFrom => integer()();
  IntColumn get effectiveTo => integer().nullable()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  IntColumn get version => integer().withDefault(const Constant(1))();

  @override
  Set<Column> get primaryKey => {id};
}
