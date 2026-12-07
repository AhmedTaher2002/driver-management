import 'dart:convert';

import 'package:drift/drift.dart';

import '../../app/permissions.dart';
import '../../database/app_database.dart';
import '../../domain/enums.dart';
import '../../services/commission_service.dart';
import 'base.dart';

class DriverRepository extends RepositoryBase {
  DriverRepository({required super.db, required super.clock, super.deviceId});

  /// [ownerId] scopes the list to one owner account. Null means every driver,
  /// which only the super admin is allowed to ask for.
  Stream<List<Driver>> watchAll({bool includeInactive = true, String? ownerId}) {
    final query = db.select(db.drivers)
      ..orderBy([(t) => OrderingTerm(expression: t.fullName)]);
    if (!includeInactive) {
      query.where((t) => t.isActive.equals(true));
    }
    if (ownerId != null) {
      query.where((t) => t.ownerId.equals(ownerId));
    }
    return query.watch();
  }

  Future<List<Driver>> listAll({bool includeInactive = true, String? ownerId}) async {
    final query = db.select(db.drivers)
      ..orderBy([(t) => OrderingTerm(expression: t.fullName)]);
    if (!includeInactive) {
      query.where((t) => t.isActive.equals(true));
    }
    if (ownerId != null) {
      query.where((t) => t.ownerId.equals(ownerId));
    }
    return query.get();
  }

  Future<Driver?> findById(String id) =>
      (db.select(db.drivers)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<Driver> create({
    required String fullName,
    required String phoneNumber,
    String? ownerId,
    String? address,
    String? licenseNumber,
    DateTime? licenseExpiry,
    bool isActive = true,
  }) async {
    final now = nowMs();
    final id = newId();
    await db.transaction(() async {
      await db
          .into(db.drivers)
          .insert(
            DriversCompanion.insert(
              id: id,
              ownerId: Value(ownerId),
              fullName: fullName.trim(),
              phoneNumber: phoneNumber.trim(),
              address: Value(address?.trim()),
              licenseNumber: Value(licenseNumber?.trim()),
              licenseExpiryDate: Value(
                licenseExpiry?.toUtc().millisecondsSinceEpoch,
              ),
              isActive: Value(isActive),
              createdAt: now,
              updatedAt: now,
            ),
          );
      final row = await findById(id);
      await audit(
        action: AuditAction.create,
        entityType: 'driver',
        entityId: id,
        afterJson: jsonEncode(row?.toJson()),
      );
    });
    return (await findById(id))!;
  }

  Future<void> update(
    Driver driver, {
    String? fullName,
    String? phoneNumber,
    String? address,
    String? licenseNumber,
    DateTime? licenseExpiry,
    bool? isActive,
  }) async {
    final before = jsonEncode(driver.toJson());
    final updated = driver.copyWith(
      fullName: fullName?.trim() ?? driver.fullName,
      phoneNumber: phoneNumber?.trim() ?? driver.phoneNumber,
      address: Value(address ?? driver.address),
      licenseNumber: Value(licenseNumber ?? driver.licenseNumber),
      licenseExpiryDate: Value(
        licenseExpiry?.toUtc().millisecondsSinceEpoch ??
            driver.licenseExpiryDate,
      ),
      isActive: isActive ?? driver.isActive,
      updatedAt: nowMs(),
      version: driver.version + 1,
    );
    await db.transaction(() async {
      await db.update(db.drivers).replace(updated);
      await audit(
        action: AuditAction.update,
        entityType: 'driver',
        entityId: driver.id,
        beforeJson: before,
        afterJson: jsonEncode(updated.toJson()),
      );
    });
  }

  Future<void> setActive(Driver driver, bool active) async {
    await update(driver, isActive: active);
    await audit(
      action: active ? AuditAction.activate : AuditAction.deactivate,
      entityType: 'driver',
      entityId: driver.id,
    );
  }
}

class VehicleRepository extends RepositoryBase {
  VehicleRepository({required super.db, required super.clock, super.deviceId});

  Stream<List<Vehicle>> watchAll({bool includeInactive = true, String? ownerId}) {
    final query = db.select(db.vehicles)
      ..orderBy([(t) => OrderingTerm(expression: t.registrationNumber)]);
    if (!includeInactive) {
      query.where((t) => t.isActive.equals(true));
    }
    if (ownerId != null) {
      query.where((t) => t.ownerId.equals(ownerId));
    }
    return query.watch();
  }

  Future<List<Vehicle>> listAll({bool includeInactive = true, String? ownerId}) async {
    final query = db.select(db.vehicles)
      ..orderBy([(t) => OrderingTerm(expression: t.registrationNumber)]);
    if (!includeInactive) {
      query.where((t) => t.isActive.equals(true));
    }
    if (ownerId != null) {
      query.where((t) => t.ownerId.equals(ownerId));
    }
    return query.get();
  }

  Future<Vehicle?> findById(String id) =>
      (db.select(db.vehicles)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<Vehicle> create({
    required String registrationNumber,
    required String vehicleName,
    String? ownerId,
    String? vehicleType,
    String? brand,
    String? model,
    int? modelYear,
    String? chassisNumber,
    String? notes,
  }) async {
    final now = nowMs();
    final id = newId();
    await db.transaction(() async {
      await db
          .into(db.vehicles)
          .insert(
            VehiclesCompanion.insert(
              id: id,
              ownerId: Value(ownerId),
              registrationNumber: registrationNumber.trim(),
              vehicleName: vehicleName.trim(),
              vehicleType: Value(vehicleType),
              brand: Value(brand),
              model: Value(model),
              modelYear: Value(modelYear),
              chassisNumber: Value(chassisNumber),
              notes: Value(notes),
              createdAt: now,
              updatedAt: now,
            ),
          );
      await audit(
        action: AuditAction.create,
        entityType: 'vehicle',
        entityId: id,
      );
    });
    return (await findById(id))!;
  }

  Future<void> update(
    Vehicle vehicle, {
    String? registrationNumber,
    String? vehicleName,
    String? vehicleType,
    String? brand,
    String? model,
    int? modelYear,
    String? chassisNumber,
    String? notes,
    bool? isActive,
  }) async {
    final updated = vehicle.copyWith(
      registrationNumber:
          registrationNumber?.trim() ?? vehicle.registrationNumber,
      vehicleName: vehicleName?.trim() ?? vehicle.vehicleName,
      vehicleType: Value(vehicleType ?? vehicle.vehicleType),
      brand: Value(brand ?? vehicle.brand),
      model: Value(model ?? vehicle.model),
      modelYear: Value(modelYear ?? vehicle.modelYear),
      chassisNumber: Value(chassisNumber ?? vehicle.chassisNumber),
      notes: Value(notes ?? vehicle.notes),
      isActive: isActive ?? vehicle.isActive,
      updatedAt: nowMs(),
      version: vehicle.version + 1,
    );
    await db.transaction(() async {
      await db.update(db.vehicles).replace(updated);
      await audit(
        action: AuditAction.update,
        entityType: 'vehicle',
        entityId: vehicle.id,
        beforeJson: jsonEncode(vehicle.toJson()),
        afterJson: jsonEncode(updated.toJson()),
      );
    });
  }

  /// The driver currently responsible for a vehicle, based on the open
  /// assignment row.
  Future<Driver?> currentDriver(String vehicleId) async {
    final query =
        db.select(db.vehicleAssignments).join([
            innerJoin(
              db.drivers,
              db.drivers.id.equalsExp(db.vehicleAssignments.driverId),
            ),
          ])
          ..where(
            db.vehicleAssignments.vehicleId.equals(vehicleId) &
                db.vehicleAssignments.unassignedAt.isNull(),
          )
          ..limit(1);
    final row = await query.getSingleOrNull();
    return row?.readTable(db.drivers);
  }

  Stream<Driver?> watchCurrentDriver(String vehicleId) {
    final query =
        db.select(db.vehicleAssignments).join([
            innerJoin(
              db.drivers,
              db.drivers.id.equalsExp(db.vehicleAssignments.driverId),
            ),
          ])
          ..where(
            db.vehicleAssignments.vehicleId.equals(vehicleId) &
                db.vehicleAssignments.unassignedAt.isNull(),
          )
          ..limit(1);
    return query.watchSingleOrNull().map((row) => row?.readTable(db.drivers));
  }

  Future<List<VehicleAssignment>> assignmentHistory(String vehicleId) {
    final query = db.select(db.vehicleAssignments)
      ..where((t) => t.vehicleId.equals(vehicleId))
      ..orderBy([
        (t) => OrderingTerm(expression: t.assignedAt, mode: OrderingMode.desc),
      ]);
    return query.get();
  }

  Future<void> assignDriver({
    required String vehicleId,
    required String driverId,
    String? note,
  }) async {
    await db.transaction(() async {
      final now = nowMs();
      await (db.update(db.vehicleAssignments)..where(
            (t) => t.vehicleId.equals(vehicleId) & t.unassignedAt.isNull(),
          ))
          .write(VehicleAssignmentsCompanion(unassignedAt: Value(now)));
      await db
          .into(db.vehicleAssignments)
          .insert(
            VehicleAssignmentsCompanion.insert(
              id: newId(),
              vehicleId: vehicleId,
              driverId: driverId,
              assignedAt: now,
              assignedByDeviceId: Value(deviceId),
              note: Value(note),
            ),
          );
      await audit(
        action: AuditAction.assign,
        entityType: 'vehicle',
        entityId: vehicleId,
        afterJson: jsonEncode({'driverId': driverId, 'assignedAt': now}),
      );
    });
  }
}

class CommissionRuleRepository extends RepositoryBase {
  CommissionRuleRepository({
    required super.db,
    required super.clock,
    super.deviceId,
    super.guard,
  });

  Stream<List<CommissionRule>> watchAll() =>
      (db.select(db.commissionRules)..orderBy([
            (t) => OrderingTerm(
              expression: t.effectiveFrom,
              mode: OrderingMode.desc,
            ),
          ]))
          .watch();

  /// The fleet-wide default: 20% of the trip price to the driver.
  static const int defaultPercentageBasisPoints = 2000;

  /// Creates the default 20% rule when the fleet has no active rule yet, so a
  /// trip never ends up with no commission simply because nobody configured a
  /// rule. Trips that already exist keep their own snapshot.
  Future<void> ensureDefaultRule() async {
    final existing = await (db.select(
      db.commissionRules,
    )..where((t) => t.isActive.equals(true))).get();
    if (existing.isNotEmpty) return;
    await create(
      name: 'Default 20%',
      type: CommissionRuleType.percentage,
      value: defaultPercentageBasisPoints,
      effectiveFrom: DateTime.utc(2020),
    );
  }

  /// Changes the percentage on an existing rule. Only trips created after this
  /// point use the new value: every trip carries the snapshot it was priced
  /// with.
  Future<CommissionRule> updateValue(
    CommissionRule rule, {
    required int basisPoints,
  }) async {
    requireCapability(Capability.setCommission);
    if (basisPoints < 0 || basisPoints > 10000) {
      throw ArgumentError('basis points must be between 0 and 10000');
    }
    final updated = rule.copyWith(
      value: basisPoints,
      updatedAt: nowMs(),
      version: rule.version + 1,
    );
    await db.transaction(() async {
      await db.update(db.commissionRules).replace(updated);
      await audit(
        action: AuditAction.update,
        entityType: 'commissionRule',
        entityId: rule.id,
        beforeJson: '{"value":${rule.value}}',
        afterJson: '{"value":$basisPoints}',
      );
      await enqueueSync(
        entityType: 'commissionRule',
        entityId: rule.id,
        operationType: SyncOperationType.update,
        payload: updated.toJson(),
      );
    });
    return updated;
  }

  Future<List<CommissionRuleInput>> activeRules() async {
    await ensureDefaultRule();
    final rows = await (db.select(
      db.commissionRules,
    )..where((t) => t.isActive.equals(true))).get();
    return rows
        .map(
          (row) => CommissionRuleInput(
            id: row.id,
            name: row.name,
            type: row.ruleType,
            value: row.value,
            currency: row.currency,
            effectiveFrom: DateTime.fromMillisecondsSinceEpoch(
              row.effectiveFrom,
              isUtc: true,
            ),
            effectiveTo: row.effectiveTo == null
                ? null
                : DateTime.fromMillisecondsSinceEpoch(
                    row.effectiveTo!,
                    isUtc: true,
                  ),
            driverId: row.driverId,
            vehicleId: row.vehicleId,
            isActive: row.isActive,
          ),
        )
        .toList();
  }

  Future<CommissionRule> create({
    required String name,
    required CommissionRuleType type,
    required int value,
    String currency = 'EGP',
    String? driverId,
    String? vehicleId,
    required DateTime effectiveFrom,
    DateTime? effectiveTo,
  }) async {
    final id = newId();
    final now = nowMs();
    await db
        .into(db.commissionRules)
        .insert(
          CommissionRulesCompanion.insert(
            id: id,
            name: name,
            ruleType: type,
            value: value,
            currency: Value(currency),
            driverId: Value(driverId),
            vehicleId: Value(vehicleId),
            effectiveFrom: effectiveFrom.toUtc().millisecondsSinceEpoch,
            effectiveTo: Value(effectiveTo?.toUtc().millisecondsSinceEpoch),
            createdAt: now,
            updatedAt: now,
          ),
        );
    return (await (db.select(
      db.commissionRules,
    )..where((t) => t.id.equals(id))).getSingle());
  }

  Future<void> setActive(CommissionRule rule, bool active) async {
    await db
        .update(db.commissionRules)
        .replace(
          rule.copyWith(
            isActive: active,
            updatedAt: nowMs(),
            version: rule.version + 1,
          ),
        );
  }
}

/// Owner accounts. Only the super admin creates them; the owner admin works
/// inside his own account and never lists the others.
class OwnerRepository extends RepositoryBase {
  OwnerRepository({required super.db, required super.clock, super.deviceId});

  Stream<List<Owner>> watchAll({bool includeInactive = true}) {
    final query = db.select(db.owners)
      ..orderBy([(t) => OrderingTerm(expression: t.companyName)]);
    if (!includeInactive) {
      query.where((t) => t.isActive.equals(true));
    }
    return query.watch();
  }

  Future<List<Owner>> listAll() => (db.select(
    db.owners,
  )..orderBy([(t) => OrderingTerm(expression: t.companyName)])).get();

  Future<Owner?> findById(String id) =>
      (db.select(db.owners)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<Owner> create({
    required String companyName,
    required String ownerName,
    required String phoneNumber,
    String? email,
    String? city,
  }) async {
    final now = nowMs();
    final id = newId();
    await db.transaction(() async {
      await db
          .into(db.owners)
          .insert(
            OwnersCompanion.insert(
              id: id,
              companyName: companyName.trim(),
              ownerName: ownerName.trim(),
              phoneNumber: phoneNumber.trim(),
              email: Value(email?.trim()),
              city: Value(city?.trim()),
              createdAt: now,
              updatedAt: now,
            ),
          );
      await audit(
        action: AuditAction.create,
        entityType: 'owner',
        entityId: id,
        afterJson: jsonEncode((await findById(id))?.toJson()),
      );
    });
    return (await findById(id))!;
  }

  Future<void> setActive(Owner owner, bool active) async {
    final updated = owner.copyWith(
      isActive: active,
      updatedAt: nowMs(),
      version: owner.version + 1,
    );
    await db.update(db.owners).replace(updated);
    await audit(
      action: active ? AuditAction.activate : AuditAction.deactivate,
      entityType: 'owner',
      entityId: owner.id,
    );
  }
}
