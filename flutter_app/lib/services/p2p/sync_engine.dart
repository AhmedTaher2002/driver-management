import 'dart:convert';

import 'package:drift/drift.dart';

import '../../core/time/clock.dart';
import '../../database/app_database.dart';
import '../../domain/enums.dart';

class SyncOperation {
  const SyncOperation({
    required this.operationId,
    required this.entityType,
    required this.entityId,
    required this.operationType,
    required this.payloadVersion,
    required this.payload,
    required this.sourceDeviceId,
    required this.createdAt,
  });

  final String operationId;
  final String entityType;
  final String entityId;
  final SyncOperationType operationType;
  final int payloadVersion;
  final Map<String, Object?> payload;
  final String sourceDeviceId;
  final DateTime createdAt;

  factory SyncOperation.fromOutbox(SyncOutboxData row) => SyncOperation(
    operationId: row.operationId,
    entityType: row.entityType,
    entityId: row.entityId,
    operationType: row.operationType,
    payloadVersion: row.payloadVersion,
    payload: jsonDecode(row.payloadJson) as Map<String, Object?>,
    sourceDeviceId: row.sourceDeviceId,
    createdAt: DateTime.fromMillisecondsSinceEpoch(row.createdAt, isUtc: true),
  );

  Map<String, Object?> toJson() => {
    'operationId': operationId,
    'entityType': entityType,
    'entityId': entityId,
    'operationType': operationType.name,
    'payloadVersion': payloadVersion,
    'payload': payload,
    'sourceDeviceId': sourceDeviceId,
    'createdAt': createdAt.toUtc().toIso8601String(),
  };

  factory SyncOperation.fromJson(Map<String, Object?> json) => SyncOperation(
    operationId: json['operationId']! as String,
    entityType: json['entityType']! as String,
    entityId: json['entityId']! as String,
    operationType: SyncOperationType.values.byName(
      json['operationType']! as String,
    ),
    payloadVersion: (json['payloadVersion'] as num?)?.toInt() ?? 1,
    payload: (json['payload'] as Map).cast<String, Object?>(),
    sourceDeviceId: json['sourceDeviceId']! as String,
    createdAt: DateTime.parse(json['createdAt']! as String).toUtc(),
  );
}

enum SyncApplyOutcome { applied, duplicate, conflict, failed }

class SyncConflictException implements Exception {
  SyncConflictException(this.message);
  final String message;

  @override
  String toString() => 'SyncConflictException: $message';
}

/// Applies incoming sync operations exactly once.
///
/// Duplicate delivery is detected by the inbox primary key, so a repeated
/// operation never creates a second trip or a second financial entry. Financial
/// values are never merged with last-write-wins: a mismatch is recorded as a
/// conflict for the administrator.
class SyncEngine {
  SyncEngine({required this.db, required this.clock, required this.deviceId});

  final AppDatabase db;
  final Clock clock;
  final String deviceId;

  Future<SyncApplyOutcome> applyIncoming(SyncOperation operation) async {
    return db.transaction(() async {
      final existing =
          await (db.select(db.syncInbox)
                ..where((t) => t.operationId.equals(operation.operationId)))
              .getSingleOrNull();
      if (existing != null) return SyncApplyOutcome.duplicate;

      await db
          .into(db.syncInbox)
          .insert(
            SyncInboxCompanion.insert(
              operationId: operation.operationId,
              sourceDeviceId: operation.sourceDeviceId,
              entityType: operation.entityType,
              entityId: operation.entityId,
              receivedAt: clock.nowEpochMillis(),
              processingStatus: SyncProcessingStatus.pending,
            ),
          );

      try {
        await _apply(operation);
        await _markInbox(operation.operationId, SyncProcessingStatus.applied);
        return SyncApplyOutcome.applied;
      } on SyncConflictException catch (error) {
        await _recordConflict(operation, error.message);
        await _markInbox(
          operation.operationId,
          SyncProcessingStatus.conflict,
          error.message,
        );
        return SyncApplyOutcome.conflict;
      } catch (error) {
        await _markInbox(
          operation.operationId,
          SyncProcessingStatus.failed,
          error.toString(),
        );
        return SyncApplyOutcome.failed;
      }
    });
  }

  Future<void> _markInbox(
    String operationId,
    SyncProcessingStatus status, [
    String? error,
  ]) async {
    await (db.update(
      db.syncInbox,
    )..where((t) => t.operationId.equals(operationId))).write(
      SyncInboxCompanion(
        processingStatus: Value(status),
        errorMessage: Value(error),
      ),
    );
  }

  Future<void> _recordConflict(SyncOperation operation, String message) async {
    await db
        .into(db.syncConflicts)
        .insert(
          SyncConflictsCompanion.insert(
            id: 'conflict-${operation.operationId}',
            operationId: operation.operationId,
            entityType: operation.entityType,
            entityId: operation.entityId,
            localVersionJson: jsonEncode({'note': message}),
            remoteVersionJson: jsonEncode(operation.payload),
            detectedAt: clock.nowEpochMillis(),
          ),
        );
  }

  Future<void> _apply(SyncOperation operation) async {
    switch (operation.entityType) {
      case 'financialTransaction':
        return _applyFinancialTransaction(operation.payload);
      case 'trip':
        return _applyTrip(operation.payload);
      case 'expense':
        return _applyExpense(operation.payload);
      case 'attachment':
        // Metadata only: the bytes arrive over the attachment channel and the
        // receiver writes the row itself once the SHA-256 checks out. Applying
        // the metadata here would create a row pointing at a file that does not
        // exist on this device.
        return Future<void>.value();
      default:
        throw StateError('unsupported entity type ${operation.entityType}');
    }
  }

  Future<void> _applyFinancialTransaction(Map<String, Object?> payload) async {
    final id = payload['id']! as String;
    final existing = await (db.select(
      db.financialTransactions,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    final amount = (payload['amountMinor']! as num).toInt();
    final driverId = payload['driverId']! as String;
    final currency = payload['currency']! as String;
    if (existing != null) {
      if (existing.amountMinor != amount ||
          existing.driverId != driverId ||
          existing.currency != currency) {
        throw SyncConflictException(
          'financial transaction $id differs from the local record',
        );
      }
      return;
    }
    await db
        .into(db.financialTransactions)
        .insert(
          FinancialTransactionsCompanion.insert(
            id: id,
            driverId: driverId,
            transactionType: FinancialTransactionType.values.byName(
              payload['transactionType']! as String,
            ),
            amountMinor: amount,
            currency: Value(currency),
            relatedTripId: Value(payload['relatedTripId'] as String?),
            reversesTransactionId: Value(
              payload['reversesTransactionId'] as String?,
            ),
            description: Value(payload['description'] as String?),
            transactionDate: (payload['transactionDate']! as num).toInt(),
            createdByDeviceId: Value(payload['createdByDeviceId'] as String?),
            approvalStatus: ApprovalStatus.values.byName(
              payload['approvalStatus']! as String,
            ),
            createdAt: (payload['createdAt']! as num).toInt(),
          ),
        );
  }

  Future<void> _applyTrip(Map<String, Object?> payload) async {
    final id = payload['id']! as String;
    final existing = await (db.select(
      db.trips,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    final incomingStatus = TripStatus.values.byName(
      payload['status']! as String,
    );
    final incomingPrice = (payload['tripPriceMinor'] as num?)?.toInt() ?? 0;
    final incomingCommission = (payload['commissionAmountMinor'] as num?)
        ?.toInt();
    if (existing == null) {
      await db
          .into(db.trips)
          .insert(
            TripsCompanion.insert(
              id: id,
              tripNumber: payload['tripNumber']! as String,
              driverId: Value(payload['driverId'] as String?),
              vehicleId: payload['vehicleId']! as String,
              tripSource: TripSource.values.byName(
                payload['tripSource']! as String,
              ),
              loadingLocation: Value(payload['loadingLocation'] as String?),
              unloadingLocation: Value(payload['unloadingLocation'] as String?),
              startTime: (payload['startTime']! as num).toInt(),
              endTime: Value((payload['endTime'] as num?)?.toInt()),
              tripDate: (payload['tripDate']! as num).toInt(),
              tripPriceMinor: Value(incomingPrice),
              currency: Value(payload['currency'] as String? ?? 'EGP'),
              commissionAmountMinor: Value(incomingCommission),
              notes: Value(payload['notes'] as String?),
              status: incomingStatus,
              createdAt: (payload['createdAt']! as num).toInt(),
              updatedAt: (payload['updatedAt']! as num).toInt(),
            ),
          );
      return;
    }
    if (existing.tripPriceMinor != incomingPrice ||
        existing.commissionAmountMinor != incomingCommission) {
      throw SyncConflictException(
        'trip $id has different financial values on the two devices',
      );
    }
    if (existing.status == TripStatus.approved &&
        incomingStatus != TripStatus.approved) {
      throw SyncConflictException(
        'trip $id is approved locally and cannot be reopened by a peer',
      );
    }
    final incomingVersion =
        (payload['version'] as num?)?.toInt() ?? existing.version;
    if (incomingVersion > existing.version) {
      await db
          .update(db.trips)
          .replace(
            existing.copyWith(
              status: incomingStatus,
              notes: Value(payload['notes'] as String? ?? existing.notes),
              loadingLocation: Value(
                payload['loadingLocation'] as String? ??
                    existing.loadingLocation,
              ),
              unloadingLocation: Value(
                payload['unloadingLocation'] as String? ??
                    existing.unloadingLocation,
              ),
              version: incomingVersion,
              updatedAt: (payload['updatedAt']! as num).toInt(),
            ),
          );
    }
  }

  Future<void> _applyExpense(Map<String, Object?> payload) async {
    final id = payload['id']! as String;
    final existing = await (db.select(
      db.expenses,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    final amount = (payload['amountMinor']! as num).toInt();
    if (existing != null) {
      if (existing.amountMinor != amount) {
        throw SyncConflictException(
          'expense $id has a different amount on the two devices',
        );
      }
      final incoming = ApprovalStatus.values.byName(
        payload['approvalStatus']! as String,
      );
      if (existing.approvalStatus == ApprovalStatus.pending &&
          incoming != ApprovalStatus.pending) {
        await (db.update(db.expenses)..where((t) => t.id.equals(id))).write(
          ExpensesCompanion(
            approvalStatus: Value(incoming),
            rejectionReason: Value(payload['rejectionReason'] as String?),
            reviewedAt: Value((payload['reviewedAt'] as num?)?.toInt()),
            updatedAt: Value(clock.nowEpochMillis()),
          ),
        );
      }
      return;
    }
    await db
        .into(db.expenses)
        .insert(
          ExpensesCompanion.insert(
            id: id,
            tripId: Value(payload['tripId'] as String?),
            driverId: Value(payload['driverId'] as String?),
            vehicleId: Value(payload['vehicleId'] as String?),
            category: ExpenseCategory.values.byName(
              payload['category']! as String,
            ),
            amountMinor: amount,
            currency: Value(payload['currency'] as String? ?? 'EGP'),
            description: Value(payload['description'] as String?),
            expenseDate: (payload['expenseDate']! as num).toInt(),
            approvalStatus: ApprovalStatus.values.byName(
              payload['approvalStatus']! as String,
            ),
            createdAt: (payload['createdAt']! as num).toInt(),
            updatedAt: (payload['updatedAt']! as num).toInt(),
          ),
        );
  }
}
