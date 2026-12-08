import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';

import '../../core/time/clock.dart';
import '../../database/app_database.dart';
import '../../domain/enums.dart';
import 'server_sync_api.dart';

/// What one sync run did, for the status line and for tests.
class SyncRunSummary {
  const SyncRunSummary({
    this.pushed = 0,
    this.pulled = 0,
    this.uploadedPhotos = 0,
    this.pending = 0,
    this.error,
  });

  final int pushed;
  final int pulled;
  final int uploadedPhotos;
  final int pending;
  final String? error;

  bool get ok => error == null;

  SyncRunSummary copyWith({int? pending}) => SyncRunSummary(
    pushed: pushed,
    pulled: pulled,
    uploadedPhotos: uploadedPhotos,
    pending: pending ?? this.pending,
    error: error,
  );
}

/// Replicates the phone's database to the server, in the background.
///
/// The order of a run matters:
///   1. pull (which doubles as the clock handshake, since every answer carries
///      the server's time),
///   2. push the outbox with the corrected clock, so a phone whose clock is
///      wrong does not lose its own edit to the last-write-wins rule,
///   3. upload the photos that are still on the phone, now that their rows have
///      server ids,
///   4. pull again for anything the push and the uploads created.
///
/// Nothing here is awaited by a screen: a failure leaves the outbox untouched
/// and the next run tries again.
class ServerSyncService {
  ServerSyncService({
    required this.db,
    required this.api,
    required this.clock,
    required this.deviceId,
    this.deviceLabel,
    this.batchSize = 50,
  });

  final AppDatabase db;
  final ServerSyncApi api;
  final Clock clock;
  final String deviceId;
  final String? deviceLabel;
  final int batchSize;

  static const _stateId = 'server';

  Future<SyncRunSummary> syncNow() async {
    var pushed = 0;
    var pulled = 0;
    var uploaded = 0;
    try {
      final state = await _state();
      final firstPull = await api.changes(since: state.cursor);
      final serverTime = (firstPull['serverTime'] as num?)?.toInt();
      final offset = serverTime == null ? state.clockOffsetMs : serverTime - clock.nowEpochMillis();

      await _syncMasterData();
      pulled += await _applyPull(firstPull);
      var cursor = (firstPull['cursor'] as num?)?.toInt() ?? state.cursor;

      // Push first: a photo belongs to a row, and the row only has a server id
      // once it has landed.
      final pushResult = await _pushOutbox(offset);
      pushed = pushResult.pushed;
      cursor = pushResult.cursor ?? cursor;

      uploaded = await _uploadPendingPhotos();

      final secondPull = await api.changes(since: cursor);
      pulled += await _applyPull(secondPull);
      cursor = (secondPull['cursor'] as num?)?.toInt() ?? cursor;

      await _saveState(
        cursor: cursor,
        clockOffsetMs: offset,
        lastPushed: pushed,
        lastPulled: pulled,
        error: null,
      );
      return SyncRunSummary(
        pushed: pushed,
        pulled: pulled,
        uploadedPhotos: uploaded,
        pending: await pendingCount(),
      );
    } on ServerSyncException catch (error) {
      await _saveState(
        cursor: (await _state()).cursor,
        clockOffsetMs: (await _state()).clockOffsetMs,
        lastPushed: pushed,
        lastPulled: pulled,
        error: error.message,
      );
      return SyncRunSummary(
        pushed: pushed,
        pulled: pulled,
        uploadedPhotos: uploaded,
        pending: await pendingCount(),
        error: error.message,
      );
    } catch (error) {
      await _saveState(
        cursor: (await _state()).cursor,
        clockOffsetMs: (await _state()).clockOffsetMs,
        lastPushed: pushed,
        lastPulled: pulled,
        error: '$error',
      );
      return SyncRunSummary(
        pushed: pushed,
        pulled: pulled,
        uploadedPhotos: uploaded,
        pending: await pendingCount(),
        error: '$error',
      );
    }
  }

  /// Entries still waiting for the server, for the status line.
  Future<int> pendingCount() async {
    final count = db.syncOutbox.operationId.count();
    final query = db.selectOnly(db.syncOutbox)
      ..addColumns([count])
      ..where(
        db.syncOutbox.status.isInValues([
              SyncOperationStatus.pending,
              SyncOperationStatus.failed,
            ]) &
            db.syncOutbox.entityType.isIn(['trip', 'expense']),
      );
    final row = await query.getSingle();
    return row.read(count) ?? 0;
  }

  Future<ServerSyncStateData> _state() async {
    final existing = await (db.select(
      db.serverSyncState,
    )..where((t) => t.id.equals(_stateId))).getSingleOrNull();
    if (existing != null) return existing;
    await db
        .into(db.serverSyncState)
        .insertOnConflictUpdate(
          ServerSyncStateCompanion.insert(id: _stateId),
        );
    return (db.select(
      db.serverSyncState,
    )..where((t) => t.id.equals(_stateId))).getSingle();
  }

  Future<void> _saveState({
    required int cursor,
    required int clockOffsetMs,
    required int lastPushed,
    required int lastPulled,
    required String? error,
  }) async {
    await (db.update(
      db.serverSyncState,
    )..where((t) => t.id.equals(_stateId))).write(
      ServerSyncStateCompanion(
        cursor: Value(cursor),
        clockOffsetMs: Value(clockOffsetMs),
        lastSyncAt: Value(clock.nowEpochMillis()),
        lastError: Value(error),
        lastPushed: Value(lastPushed),
        lastPulled: Value(lastPulled),
      ),
    );
  }

  Future<String?> _serverId(String entityType, String localId) async {
    final row = await (db.select(db.serverIdMap)..where(
          (t) => t.entityType.equals(entityType) & t.localId.equals(localId),
        ))
        .getSingleOrNull();
    return row?.serverId;
  }

  Future<String?> _localId(String entityType, String serverId) async {
    final row = await (db.select(db.serverIdMap)..where(
          (t) => t.entityType.equals(entityType) & t.serverId.equals(serverId),
        ))
        .getSingleOrNull();
    return row?.localId;
  }

  Future<void> _mapId(String entityType, String localId, String serverId) {
    return db
        .into(db.serverIdMap)
        .insertOnConflictUpdate(
          ServerIdMapCompanion.insert(
            entityType: entityType,
            localId: localId,
            serverId: serverId,
            syncedAt: clock.nowEpochMillis(),
          ),
        );
  }

  /// Vehicles and drivers exist on both sides under different ids. They are
  /// matched once by plate and by phone number, and the pairs are remembered.
  Future<void> _syncMasterData() async {
    final vehicles = (await api.vehicles())['vehicles'] as List? ?? const [];
    for (final entry in vehicles) {
      final row = (entry as Map).cast<String, Object?>();
      final plate = row['plate'] as String?;
      final serverId = row['id'] as String?;
      if (plate == null || serverId == null) continue;
      final local = await (db.select(
        db.vehicles,
      )..where((t) => t.registrationNumber.equals(plate))).getSingleOrNull();
      if (local != null) await _mapId('vehicle', local.id, serverId);
    }

    final drivers = (await api.drivers())['drivers'] as List? ?? const [];
    for (final entry in drivers) {
      final row = (entry as Map).cast<String, Object?>();
      final phone = row['phone'] as String?;
      final serverId = row['id'] as String?;
      if (phone == null || serverId == null) continue;
      final local = await (db.select(
        db.drivers,
      )..where((t) => t.phoneNumber.equals(phone))).getSingleOrNull();
      if (local != null) await _mapId('driver', local.id, serverId);
    }
  }

  Future<({int pushed, int? cursor})> _pushOutbox(int clockOffsetMs) async {
    final rows =
        await (db.select(db.syncOutbox)..where(
              (t) =>
                  t.entityType.isIn(['trip', 'expense']) &
                  t.status.isInValues([
                    SyncOperationStatus.pending,
                    SyncOperationStatus.failed,
                  ]),
            )
            ..orderBy([(t) => OrderingTerm(expression: t.createdAt)])
            ..limit(batchSize))
            .get();
    if (rows.isEmpty) return (pushed: 0, cursor: null);

    final entries = <Map<String, Object?>>[];
    final byClientId = <String, SyncOutboxData>{};
    for (final row in rows) {
      final payload = jsonDecode(row.payloadJson) as Map<String, Object?>;
      final serverId = await _serverId(row.entityType, row.entityId);
      final entry = <String, Object?>{
        'clientId': row.operationId,
        'entity': row.entityType,
        'op': row.operationType == SyncOperationType.delete ? 'delete' : 'upsert',
        'clientUpdatedAt': row.createdAt + clockOffsetMs,
        'payload': await _serverPayload(row, payload, serverId),
      };
      entries.add(entry);
      byClientId[row.operationId] = row;
    }

    final answer = await api.push(
      deviceId: deviceId,
      label: deviceLabel,
      entries: entries,
    );
    final results = (answer['results'] as List? ?? const []).cast<Map>();
    var pushed = 0;

    for (final raw in results) {
      final result = raw.cast<String, Object?>();
      final row = byClientId['${result['clientId']}'];
      if (row == null) continue;
      final status = '${result['status']}';
      final serverId = result['serverId'] as String?;

      if (status == 'applied' || status == 'duplicate' || status == 'stale') {
        if (serverId != null) {
          await _mapId(row.entityType, row.entityId, serverId);
        }
        if (status == 'stale' && result['row'] is Map) {
          await _applyRow(
            row.entityType,
            row.entityId,
            (result['row'] as Map).cast<String, Object?>(),
          );
        }
        await (db.update(db.syncOutbox)..where(
              (t) => t.operationId.equals(row.operationId),
            ))
            .write(
              SyncOutboxCompanion(
                status: const Value(SyncOperationStatus.acknowledged),
                acknowledgedAt: Value(clock.nowEpochMillis()),
                lastAttemptAt: Value(clock.nowEpochMillis()),
              ),
            );
        pushed += 1;
      } else {
        await (db.update(db.syncOutbox)..where(
              (t) => t.operationId.equals(row.operationId),
            ))
            .write(
              SyncOutboxCompanion(
                status: const Value(SyncOperationStatus.failed),
                retryCount: Value(row.retryCount + 1),
                lastAttemptAt: Value(clock.nowEpochMillis()),
              ),
            );
      }
    }

    return (pushed: pushed, cursor: (answer['cursor'] as num?)?.toInt());
  }

  Future<Map<String, Object?>> _serverPayload(
    SyncOutboxData row,
    Map<String, Object?> payload,
    String? serverId,
  ) async {
    if (row.operationType == SyncOperationType.delete) {
      return {'serverId': serverId};
    }
    if (row.entityType == 'trip') {
      final status = _serverTripStatus('${payload['status']}');
      return {
        if (serverId != null) 'serverId': serverId,
        if (serverId == null)
          'vehicleId': await _serverId(
            'vehicle',
            '${payload['vehicleId']}',
          ),
        if (serverId == null && payload['driverId'] != null)
          'driverId': await _serverId('driver', '${payload['driverId']}'),
        'number': payload['tripNumber'],
        'source': _serverTripSource('${payload['tripSource']}'),
        'from': payload['loadingLocation'],
        'to': payload['unloadingLocation'],
        'startTime': payload['startTime'],
        'endTime': payload['endTime'],
        'distanceM': payload['distanceMeters'],
        'priceMinor': payload['tripPriceMinor'],
        'currency': payload['currency'] ?? 'EGP',
        if (status != null) 'status': status,
        'notes': payload['notes'],
      };
    }
    return {
      if (serverId != null) 'serverId': serverId,
      if (serverId == null)
        'vehicleId': await _serverId('vehicle', '${payload['vehicleId']}'),
      if (serverId == null && payload['driverId'] != null)
        'driverId': await _serverId('driver', '${payload['driverId']}'),
      if (serverId == null && payload['tripId'] != null)
        'tripId': await _serverId('trip', '${payload['tripId']}'),
      'category': _serverCategory('${payload['category']}'),
      'amountMinor': payload['amountMinor'],
      'currency': payload['currency'] ?? 'EGP',
      'description': payload['description'],
      'expenseDate': payload['expenseDate'],
      // The receipt thumbnail rides inside the row; the full-size photo stays
      // on the driver's phone unless a bucket is configured.
      if (payload['thumbnail'] != null) 'thumbnail': payload['thumbnail'],
    };
  }

  Future<int> _uploadPendingPhotos() async {
    final rows =
        await (db.select(db.attachments)..where(
              (t) =>
                  t.transferredAt.isNull() &
                  t.remoteUrl.isNull() &
                  t.ownerType.isInValues([
                    AttachmentOwnerType.expense,
                    AttachmentOwnerType.trip,
                  ]),
            ))
            .get();
    var uploaded = 0;
    for (final attachment in rows) {
      final entityType = attachment.ownerType == AttachmentOwnerType.trip
          ? 'trip'
          : 'expense';
      final serverId = await _serverId(entityType, attachment.ownerId);
      if (serverId == null) continue; // the row it belongs to has not landed yet

      final file = File(attachment.localPath);
      if (!await file.exists()) continue;
      final bytes = await file.readAsBytes();
      final answer = await api.uploadPhoto(
        entityType: entityType,
        entityId: serverId,
        filename: attachment.localPath.split(Platform.pathSeparator).last,
        mimeType: attachment.mimeType,
        bytes: bytes,
      );
      final photo = (answer['attachment'] as Map).cast<String, Object?>();
      await (db.update(
        db.attachments,
      )..where((t) => t.id.equals(attachment.id))).write(
        AttachmentsCompanion(
          remoteUrl: Value('${photo['url']}'),
          transferredAt: Value(clock.nowEpochMillis()),
        ),
      );
      uploaded += 1;
    }
    return uploaded;
  }

  Future<int> _applyPull(Map<String, Object?> answer) async {
    final changes = (answer['changes'] as List? ?? const []).cast<Map>();
    var applied = 0;
    for (final raw in changes) {
      final change = raw.cast<String, Object?>();
      final entity = '${change['entity']}';
      final rowId = '${change['rowId']}';
      if (change['op'] == 'delete') {
        await _deleteLocal(entity, rowId);
        applied += 1;
        continue;
      }
      final row = change['row'];
      if (row is! Map) continue;
      final ok = await _applyRow(entity, null, row.cast<String, Object?>());
      if (ok) applied += 1;
    }
    return applied;
  }

  Future<bool> _applyRow(
    String entity,
    String? localIdHint,
    Map<String, Object?> row,
  ) async {
    final serverId = '${row['id']}';
    final localId =
        localIdHint ?? await _localId(entity, serverId) ?? serverId;

    if (entity == 'trip') {
      final vehicleId = await _localId('vehicle', '${row['vehicleId']}');
      if (vehicleId == null) return false;
      final driverId = row['driverId'] == null
          ? null
          : await _localId('driver', '${row['driverId']}');
      final startTime = (row['startTime'] as num?)?.toInt() ?? 0;
      await db
          .into(db.trips)
          .insertOnConflictUpdate(
            TripsCompanion.insert(
              id: localId,
              tripNumber: '${row['number']}',
              vehicleId: vehicleId,
              driverId: Value(driverId),
              tripSource: _localTripSource('${row['source']}'),
              loadingLocation: Value(row['from'] as String?),
              unloadingLocation: Value(row['to'] as String?),
              startTime: startTime,
              endTime: Value((row['endTime'] as num?)?.toInt()),
              tripDate: startTime,
              distanceMeters: Value((row['distanceM'] as num?)?.toInt() ?? 0),
              tripPriceMinor: Value((row['priceMinor'] as num?)?.toInt() ?? 0),
              currency: Value('${row['currency'] ?? 'EGP'}'),
              status: _localTripStatus('${row['status']}'),
              notes: Value(row['notes'] as String?),
              createdAt: (row['createdAt'] as num?)?.toInt() ??
                  clock.nowEpochMillis(),
              updatedAt: (row['updatedAt'] as num?)?.toInt() ??
                  clock.nowEpochMillis(),
            ),
          );
      await _mapId('trip', localId, serverId);
      return true;
    }

    if (entity == 'expense') {
      final vehicleId = await _localId('vehicle', '${row['vehicleId']}');
      final driverId = row['driverId'] == null
          ? null
          : await _localId('driver', '${row['driverId']}');
      final tripId = row['tripId'] == null
          ? null
          : await _localId('trip', '${row['tripId']}');
      await db
          .into(db.expenses)
          .insertOnConflictUpdate(
            ExpensesCompanion.insert(
              id: localId,
              tripId: Value(tripId),
              driverId: Value(driverId),
              vehicleId: Value(vehicleId),
              category: _localCategory('${row['category']}'),
              amountMinor: (row['amountMinor'] as num?)?.toInt() ?? 0,
              currency: Value('${row['currency'] ?? 'EGP'}'),
              description: Value(row['description'] as String?),
              expenseDate: (row['expenseDate'] as num?)?.toInt() ??
                  clock.nowEpochMillis(),
              approvalStatus: _localApproval('${row['approvalStatus']}'),
              thumbnail: Value(row['thumbnail'] as String?),
              createdAt: (row['createdAt'] as num?)?.toInt() ??
                  clock.nowEpochMillis(),
              updatedAt: (row['updatedAt'] as num?)?.toInt() ??
                  clock.nowEpochMillis(),
            ),
          );
      await _mapId('expense', localId, serverId);
      await _applyPhotos(localId, row['photos']);
      return true;
    }
    return false;
  }

  /// A photo that came from the server keeps its URL and its id; the bytes are
  /// fetched when someone opens it.
  Future<void> _applyPhotos(String expenseLocalId, Object? photos) async {
    if (photos is! List) return;
    for (final raw in photos) {
      if (raw is! Map) continue;
      final photo = raw.cast<String, Object?>();
      final id = '${photo['id']}';
      await db
          .into(db.attachments)
          .insertOnConflictUpdate(
            AttachmentsCompanion.insert(
              id: id,
              ownerType: AttachmentOwnerType.expense,
              ownerId: expenseLocalId,
              kind: AttachmentKind.receipt,
              localPath: '',
              mimeType: '${photo['mimeType'] ?? 'image/jpeg'}',
              byteSize: (photo['byteSize'] as num?)?.toInt() ?? 0,
              sha256: '',
              createdAt: (photo['createdAt'] as num?)?.toInt() ??
                  clock.nowEpochMillis(),
              transferredAt: Value(clock.nowEpochMillis()),
              remoteUrl: Value('${photo['url']}'),
            ),
          );
    }
  }

  Future<void> _deleteLocal(String entity, String serverId) async {
    final localId = await _localId(entity, serverId) ?? serverId;
    if (entity == 'trip') {
      await (db.delete(db.trips)..where((t) => t.id.equals(localId))).go();
    } else if (entity == 'expense') {
      await (db.delete(db.attachments)..where(
            (t) =>
                t.ownerType.equalsValue(AttachmentOwnerType.expense) &
                t.ownerId.equals(localId),
          ))
          .go();
      await (db.delete(db.expenses)..where((t) => t.id.equals(localId))).go();
    }
  }

  static String _serverTripSource(String value) => switch (value) {
    'automaticGps' => 'automatic_gps',
    'adminManual' => 'admin_manual',
    _ => 'driver_manual',
  };

  static String? _serverTripStatus(String value) => switch (value) {
    'draft' => 'draft',
    'pendingReview' => 'pending_review',
    'cancelled' => 'cancelled',
    // Approval is not part of sync: it creates a commission.
    _ => null,
  };

  static String _serverCategory(String value) => switch (value) {
    'roadCard' => 'road_card',
    'fuel' => 'fuel',
    'tolls' => 'tolls',
    'maintenance' => 'maintenance',
    'food' => 'food',
    'accommodation' => 'accommodation',
    _ => 'other',
  };

  static TripSource _localTripSource(String value) => switch (value) {
    'automatic_gps' => TripSource.automaticGps,
    'admin_manual' => TripSource.adminManual,
    _ => TripSource.driverManual,
  };

  static TripStatus _localTripStatus(String value) => switch (value) {
    'approved' => TripStatus.approved,
    'rejected' => TripStatus.rejected,
    'cancelled' => TripStatus.cancelled,
    'draft' => TripStatus.draft,
    _ => TripStatus.pendingReview,
  };

  static ExpenseCategory _localCategory(String value) => switch (value) {
    'road_card' => ExpenseCategory.roadCard,
    'fuel' => ExpenseCategory.fuel,
    'tolls' => ExpenseCategory.tolls,
    'maintenance' => ExpenseCategory.maintenance,
    'food' => ExpenseCategory.food,
    'accommodation' => ExpenseCategory.accommodation,
    _ => ExpenseCategory.other,
  };

  static ApprovalStatus _localApproval(String value) => switch (value) {
    'approved' => ApprovalStatus.approved,
    'rejected' => ApprovalStatus.rejected,
    _ => ApprovalStatus.pending,
  };
}
