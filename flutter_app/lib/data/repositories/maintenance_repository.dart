import 'package:drift/drift.dart';

import '../../app/permissions.dart';
import '../../core/money/money.dart';
import '../../database/app_database.dart';
import '../../domain/enums.dart';
import 'base.dart';

/// Driver-recorded maintenance: an oil change, tyres, brakes and so on.
///
/// Records are written locally first (that is the only thing the driver can
/// rely on offline) and queued for the next sync in the same transaction.
class MaintenanceRepository extends RepositoryBase {
  MaintenanceRepository({
    required super.db,
    required super.clock,
    super.deviceId,
    super.guard,
  });

  Stream<List<MaintenanceRecord>> watchAll({
    String? vehicleId,
    String? driverId,
    int limit = 200,
  }) {
    final query = db.select(db.maintenanceRecords);
    if (vehicleId != null) {
      query.where((t) => t.vehicleId.equals(vehicleId));
    }
    if (driverId != null) {
      query.where((t) => t.driverId.equals(driverId));
    }
    query
      ..orderBy([
        (t) => OrderingTerm(expression: t.occurredAt, mode: OrderingMode.desc),
      ])
      ..limit(limit);
    return query.watch();
  }

  Future<List<MaintenanceRecord>> list({
    String? vehicleId,
    String? driverId,
    int limit = 200,
  }) {
    final query = db.select(db.maintenanceRecords);
    if (vehicleId != null) {
      query.where((t) => t.vehicleId.equals(vehicleId));
    }
    if (driverId != null) {
      query.where((t) => t.driverId.equals(driverId));
    }
    query
      ..orderBy([
        (t) => OrderingTerm(expression: t.occurredAt, mode: OrderingMode.desc),
      ])
      ..limit(limit);
    return query.get();
  }

  Future<MaintenanceRecord> create({
    required MaintenanceType type,
    DateTime? occurredAt,
    String? vehicleId,
    String? driverId,
    String? tripId,
    int? odometerKm,
    Money? cost,
    String? description,
  }) async {
    final id = newId();
    final now = nowMs();
    final at = (occurredAt ?? clock.nowLocal()).toUtc().millisecondsSinceEpoch;
    await db.transaction(() async {
      await db
          .into(db.maintenanceRecords)
          .insert(
            MaintenanceRecordsCompanion.insert(
              id: id,
              vehicleId: Value(vehicleId),
              driverId: Value(driverId),
              tripId: Value(tripId),
              type: type,
              occurredAt: at,
              odometerKm: Value(odometerKm),
              approvalStatus: const Value(ApprovalStatus.pending),
              costMinor: Value(cost?.minorUnits ?? 0),
              currency: Value(cost?.currency ?? 'EGP'),
              description: Value(description),
              createdByDeviceId: Value(deviceId),
              createdAt: now,
              updatedAt: now,
            ),
          );
      await audit(
        action: AuditAction.create,
        entityType: 'maintenance',
        entityId: id,
        afterJson:
            '{"type":"${type.name}","vehicleId":"${vehicleId ?? ''}","odometerKm":${odometerKm ?? 'null'}}',
      );
      final row = await (db.select(
        db.maintenanceRecords,
      )..where((t) => t.id.equals(id))).getSingle();
      await enqueueSync(
        entityType: 'maintenance',
        entityId: id,
        operationType: SyncOperationType.create,
        payload: row.toJson(),
      );
    });
    return (db.select(
      db.maintenanceRecords,
    )..where((t) => t.id.equals(id))).getSingle();
  }

  Future<List<MaintenanceRecord>> pending() => (db.select(
    db.maintenanceRecords,
  )..where((t) => t.approvalStatus.equalsValue(ApprovalStatus.pending))).get();

  /// An admin approves or rejects a driver's maintenance record.
  Future<void> review(
    MaintenanceRecord record, {
    required bool approve,
    String? reason,
  }) async {
    requireCapability(Capability.approveExpenses);
    final updated = record.copyWith(
      approvalStatus: approve
          ? ApprovalStatus.approved
          : ApprovalStatus.rejected,
      rejectionReason: Value(approve ? null : reason),
      reviewedAt: Value(nowMs()),
      updatedAt: nowMs(),
      version: record.version + 1,
    );
    await db.transaction(() async {
      await db.update(db.maintenanceRecords).replace(updated);
      await audit(
        action: approve ? AuditAction.approve : AuditAction.reject,
        entityType: 'maintenance',
        entityId: record.id,
        afterJson: '{"approved":$approve}',
      );
      await enqueueSync(
        entityType: 'maintenance',
        entityId: record.id,
        operationType: SyncOperationType.statusChange,
        payload: updated.toJson(),
      );
    });
  }
}
