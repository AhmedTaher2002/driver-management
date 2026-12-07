import 'package:drift/drift.dart';

import '../../database/app_database.dart';
import '../../domain/enums.dart';
import '../../services/detection/trip_detection_engine.dart';
import '../../services/etrack/models.dart';
import 'base.dart';

class TrackingRepository extends RepositoryBase {
  TrackingRepository({required super.db, required super.clock, super.deviceId});

  Stream<List<TrackingDevice>> watchDevices() => (db.select(
    db.trackingDevices,
  )..orderBy([(t) => OrderingTerm(expression: t.imei)])).watch();

  Future<List<TrackingDevice>> listDevices() =>
      db.select(db.trackingDevices).get();

  Future<TrackingDevice?> findByImei(String imei) => (db.select(
    db.trackingDevices,
  )..where((t) => t.imei.equals(imei))).getSingleOrNull();

  Future<TrackingDevice> upsertProviderDevice(
    NormalizedDevice device, {
    String? providerAccountId,
  }) async {
    final existing = await findByImei(device.imei);
    final now = nowMs();
    if (existing != null) {
      final updated = existing.copyWith(
        deviceName: Value(device.deviceName ?? existing.deviceName),
        deviceType: Value(device.deviceType ?? existing.deviceType),
        plateNumber: Value(device.plateNumber ?? existing.plateNumber),
        simCard: Value(device.simCard ?? existing.simCard),
        iccid: Value(device.iccid ?? existing.iccid),
        activatedTime: Value(
          device.activatedTime?.millisecondsSinceEpoch ??
              existing.activatedTime,
        ),
        platformDueTime: Value(
          device.platformDueTime?.millisecondsSinceEpoch ??
              existing.platformDueTime,
        ),
        providerAccountId: Value(
          providerAccountId ?? existing.providerAccountId,
        ),
        updatedAt: now,
      );
      await db.update(db.trackingDevices).replace(updated);
      return updated;
    }
    final id = newId();
    await db
        .into(db.trackingDevices)
        .insert(
          TrackingDevicesCompanion.insert(
            id: id,
            imei: device.imei,
            deviceName: Value(device.deviceName),
            deviceType: Value(device.deviceType),
            plateNumber: Value(device.plateNumber),
            simCard: Value(device.simCard),
            iccid: Value(device.iccid),
            activatedTime: Value(device.activatedTime?.millisecondsSinceEpoch),
            platformDueTime: Value(
              device.platformDueTime?.millisecondsSinceEpoch,
            ),
            providerAccountId: Value(providerAccountId),
            createdAt: now,
            updatedAt: now,
          ),
        );
    return (await findByImei(device.imei))!;
  }

  /// Links an imported device to a vehicle. An unknown IMEI is never attached
  /// automatically: the administrator picks the vehicle explicitly.
  Future<void> linkToVehicle({
    required String imei,
    required String vehicleId,
  }) async {
    final device = await findByImei(imei);
    if (device == null)
      throw StateError('tracking device $imei is not imported');
    await db.transaction(() async {
      await (db.update(
        db.trackingDevices,
      )..where((t) => t.imei.equals(imei))).write(
        TrackingDevicesCompanion(
          vehicleId: Value(vehicleId),
          updatedAt: Value(nowMs()),
        ),
      );
      await audit(
        action: AuditAction.assign,
        entityType: 'trackingDevice',
        entityId: device.id,
        beforeJson:
            '{"vehicleId":${device.vehicleId == null ? 'null' : '"${device.vehicleId}"'}}',
        afterJson: '{"vehicleId":"$vehicleId"}',
      );
    });
  }

  /// Stores normalised points. Duplicate (imei, gpsTime, source) rows are
  /// ignored by the unique index, so a replayed batch cannot duplicate history.
  Future<void> storePoints(
    Iterable<NormalizedTrackPoint> points, {
    String? vehicleId,
  }) async {
    final now = nowMs();
    final companions = points.map((point) {
      return TrackingPointsCompanion.insert(
        id: deterministicId(
          'track:${point.imei}:${point.gpsTime.millisecondsSinceEpoch}:${point.source.name}',
        ),
        imei: point.imei,
        vehicleId: Value(vehicleId),
        latitude: point.latitude,
        longitude: point.longitude,
        speedKph: Value(point.speedKph),
        course: Value(point.course),
        gpsTime: point.gpsTime.toUtc().millisecondsSinceEpoch,
        serverTime: Value(point.serverTime?.toUtc().millisecondsSinceEpoch),
        accStatus: Value(point.accStatus),
        dataSource: switch (point.source) {
          TrackPointSource.live => GpsDataSource.live,
          TrackPointSource.playback => GpsDataSource.playback,
          TrackPointSource.alarm => GpsDataSource.alarm,
        },
        isValid: Value(point.isValid),
        invalidReason: Value(point.invalidReason),
        createdAt: now,
      );
    }).toList();
    if (companions.isEmpty) return;
    await db.batch((batch) {
      batch.insertAll(
        db.trackingPoints,
        companions,
        mode: InsertMode.insertOrIgnore,
      );
    });
  }

  Future<TrackingPoint?> latestPointForVehicle(String vehicleId) =>
      (db.select(db.trackingPoints)
            ..where((t) => t.vehicleId.equals(vehicleId))
            ..orderBy([
              (t) =>
                  OrderingTerm(expression: t.gpsTime, mode: OrderingMode.desc),
            ])
            ..limit(1))
          .getSingleOrNull();

  Stream<TrackingPoint?> watchLatestPointForVehicle(String vehicleId) =>
      (db.select(db.trackingPoints)
            ..where((t) => t.vehicleId.equals(vehicleId))
            ..orderBy([
              (t) =>
                  OrderingTerm(expression: t.gpsTime, mode: OrderingMode.desc),
            ])
            ..limit(1))
          .watchSingleOrNull();

  Future<void> recordMovementEvent({
    required String imei,
    String? vehicleId,
    required String eventType,
    required DateTime occurredAt,
    double? latitude,
    double? longitude,
    int? speedKph,
    String? detailsJson,
  }) async {
    await db
        .into(db.vehicleMovementEvents)
        .insert(
          VehicleMovementEventsCompanion.insert(
            id: newId(),
            vehicleId: Value(vehicleId),
            imei: imei,
            eventType: eventType,
            occurredAt: occurredAt.toUtc().millisecondsSinceEpoch,
            latitude: Value(latitude),
            longitude: Value(longitude),
            speedKph: Value(speedKph),
            detailsJson: Value(detailsJson),
            createdAt: nowMs(),
          ),
        );
  }

  Future<DetectionState> loadDetectionState(String imei) async {
    final row = await (db.select(
      db.tripDetectionStates,
    )..where((t) => t.imei.equals(imei))).getSingleOrNull();
    if (row == null) return const DetectionState();
    return DetectionState(
      state: row.state,
      consecutiveMovementSamples: row.consecutiveMovementSamples,
      candidateSince: _date(row.candidateSince),
      tripStartTime: null,
      lastMovementAt: _date(row.lastMovementAt),
      lastSampleAt: _date(row.lastSampleAt),
      stopSince: _date(row.stopSince),
      lastLatitude: row.lastLatitude,
      lastLongitude: row.lastLongitude,
      lastSpeedKph: row.lastSpeedKph,
      lastAccStatus: row.lastAccStatus,
      distanceMeters: 0,
      hasUncertainty: row.hasUncertainty,
      uncertaintyReason: row.uncertaintyReason,
    );
  }

  Future<void> saveDetectionState(
    String imei,
    DetectionState state, {
    String? vehicleId,
    String? activeTripId,
  }) async {
    await db
        .into(db.tripDetectionStates)
        .insertOnConflictUpdate(
          TripDetectionStatesCompanion.insert(
            imei: imei,
            vehicleId: Value(vehicleId),
            state: state.state,
            activeTripId: Value(activeTripId),
            consecutiveMovementSamples: Value(state.consecutiveMovementSamples),
            candidateSince: Value(state.candidateSince?.millisecondsSinceEpoch),
            lastMovementAt: Value(state.lastMovementAt?.millisecondsSinceEpoch),
            lastSampleAt: Value(state.lastSampleAt?.millisecondsSinceEpoch),
            stopSince: Value(state.stopSince?.millisecondsSinceEpoch),
            lastLatitude: Value(state.lastLatitude),
            lastLongitude: Value(state.lastLongitude),
            lastSpeedKph: Value(state.lastSpeedKph),
            lastAccStatus: Value(state.lastAccStatus),
            hasUncertainty: Value(state.hasUncertainty),
            uncertaintyReason: Value(state.uncertaintyReason),
            updatedAt: nowMs(),
          ),
        );
  }

  static DateTime? _date(int? millis) => millis == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(millis, isUtc: true);
}
