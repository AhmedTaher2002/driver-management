import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../app/permissions.dart';
import '../../core/time/clock.dart';
import '../../database/app_database.dart';
import '../../domain/enums.dart';

/// Shared dependencies and helpers for the Drift-backed repositories.
class RepositoryBase {
  RepositoryBase({
    required this.db,
    required this.clock,
    this.deviceId,
    Uuid? uuid,
    RoleGuard? guard,
  }) : _uuid = uuid ?? const Uuid(),
       guard = guard ?? RoleGuard.fixed(AppRole.admin);

  final AppDatabase db;
  final Clock clock;
  final String? deviceId;
  final Uuid _uuid;

  /// Who is using this device. Money-writing methods ask it before they write.
  final RoleGuard guard;

  /// Blocks an action the current role may not take. Call before mutating.
  void requireCapability(Capability capability) => guard.require(capability);

  int nowMs() => clock.nowEpochMillis();
  String newId() => _uuid.v4();

  /// Deterministic identifier for records that must not be duplicated when the
  /// same evidence is processed twice (for example an automatically detected
  /// trip for one device starting in one minute).
  String deterministicId(String name) => _uuid.v5(Namespace.url.value, name);

  /// Queues a sync operation. Call inside the same transaction as the business
  /// change so the two can never diverge.
  Future<void> enqueueSync({
    required String entityType,
    required String entityId,
    required SyncOperationType operationType,
    required Map<String, Object?> payload,
    DatabaseConnectionUser? executor,
    String? operationId,
  }) async {
    await (executor ?? db)
        .into(db.syncOutbox)
        .insert(
          SyncOutboxCompanion.insert(
            operationId: operationId ?? newId(),
            entityType: entityType,
            entityId: entityId,
            operationType: operationType,
            payloadJson: jsonEncode(payload),
            sourceDeviceId: deviceId ?? 'local',
            createdAt: nowMs(),
            status: SyncOperationStatus.pending,
          ),
        );
  }

  Future<void> audit({
    required AuditAction action,
    required String entityType,
    required String entityId,
    String? beforeJson,
    String? afterJson,
    DatabaseConnectionUser? executor,
  }) async {
    await (executor ?? db)
        .into(db.auditLogs)
        .insert(
          AuditLogsCompanion.insert(
            id: newId(),
            actorDeviceId: Value(deviceId),
            action: action,
            entityType: entityType,
            entityId: entityId,
            beforeJson: Value(beforeJson),
            afterJson: Value(afterJson),
            createdAt: nowMs(),
          ),
        );
  }
}
