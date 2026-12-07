import 'package:drift/drift.dart';

import '../../core/time/clock.dart';
import '../../database/app_database.dart';
import '../../domain/enums.dart';

enum TrackingAlarmKind { noSignal, overspeed, longStop, unlinkedDevice }

/// Something the owner should look at now.
class TrackingAlarm {
  const TrackingAlarm({
    required this.kind,
    required this.subject,
    this.minutes = 0,
    this.speedKph = 0,
  });

  final TrackingAlarmKind kind;

  /// Vehicle registration, or the device IMEI when no vehicle is linked.
  final String subject;

  /// Minutes since the last fix, or how long the vehicle has been standing.
  final int minutes;
  final int speedKph;
}

class LiveVehiclePosition {
  const LiveVehiclePosition({
    required this.label,
    required this.latitude,
    required this.longitude,
    required this.fixTime,
    required this.speedKph,
    required this.moving,
    required this.age,
    this.vehicleId,
    this.isDemo = false,
  });

  final String label;
  final String? vehicleId;
  final double latitude;
  final double longitude;
  final DateTime fixTime;
  final int speedKph;
  final bool moving;
  final Duration age;

  /// Playback data is synthetic, so the screen can say so.
  final bool isDemo;
}

class LiveTrackingSnapshot {
  const LiveTrackingSnapshot({
    required this.generatedAt,
    required this.positions,
    required this.alarms,
    required this.unlinkedDevices,
  });

  final DateTime generatedAt;
  final List<LiveVehiclePosition> positions;
  final List<TrackingAlarm> alarms;

  /// Devices with no vehicle linked: their points cannot be attributed.
  final int unlinkedDevices;

  bool get isEmpty => positions.isEmpty && alarms.isEmpty;

  /// True when everything on screen came from the demo feed.
  bool get isDemo =>
      positions.isNotEmpty && positions.every((position) => position.isDemo);
}

class LiveTrackingSettings {
  const LiveTrackingSettings({
    this.noSignalAfter = const Duration(minutes: 20),
    this.overspeedKph = 100,
    this.longStopAfter = const Duration(minutes: 30),
    this.stationaryKph = 3,
  });

  /// No fix for this long is an alarm: the device may be off or out of cover.
  final Duration noSignalAfter;
  final int overspeedKph;

  /// Standing still for this long is an alarm: a breakdown or a long wait.
  final Duration longStopAfter;

  /// Below this speed a vehicle counts as standing.
  final int stationaryKph;
}

/// The points of one vehicle, oldest first.
class VehicleTrack {
  const VehicleTrack({
    required this.label,
    required this.points,
    this.vehicleId,
  });

  final String label;
  final String? vehicleId;
  final List<TrackingPoint> points;

  TrackingPoint? get latest => points.isEmpty ? null : points.last;
}

/// Turns stored GPS points into what the owner needs right now: where each
/// vehicle is, how fresh the fix is, and what is wrong.
class LiveTrackingService {
  LiveTrackingService({
    required this.db,
    required this.clock,
    this.settings = const LiveTrackingSettings(),
  });

  final AppDatabase db;
  final Clock clock;
  final LiveTrackingSettings settings;

  Future<LiveTrackingSnapshot> snapshot() async {
    final now = clock.nowUtc();
    final devices = await db.select(db.trackingDevices).get();
    final vehicles = await db.select(db.vehicles).get();
    final plates = {
      for (final vehicle in vehicles) vehicle.id: vehicle.registrationNumber,
    };

    final windowStart = now.subtract(settings.longStopAfter * 3);
    final tracks = <VehicleTrack>[];
    var unlinked = 0;
    for (final device in devices) {
      final vehicleId = device.vehicleId;
      if (vehicleId == null) {
        unlinked++;
        continue;
      }
      final points =
          await (db.select(db.trackingPoints)
                ..where((t) => t.vehicleId.equals(vehicleId))
                ..where(
                  (t) =>
                      t.gpsTime.isBiggerOrEqualValue(
                        windowStart.millisecondsSinceEpoch,
                      ) &
                      t.isValid.equals(true),
                )
                ..orderBy([
                  (t) => OrderingTerm(
                    expression: t.gpsTime,
                    mode: OrderingMode.asc,
                  ),
                ]))
              .get();
      tracks.add(
        VehicleTrack(
          label: plates[vehicleId] ?? device.deviceName ?? device.imei,
          vehicleId: vehicleId,
          points: points,
        ),
      );
    }

    return build(
      now: now,
      tracks: tracks,
      settings: settings,
      unlinkedDevices: unlinked,
    );
  }

  /// Pure: builds the snapshot from tracks that are already loaded.
  static LiveTrackingSnapshot build({
    required DateTime now,
    required List<VehicleTrack> tracks,
    LiveTrackingSettings settings = const LiveTrackingSettings(),
    int unlinkedDevices = 0,
  }) {
    final positions = <LiveVehiclePosition>[];
    final alarms = <TrackingAlarm>[];

    for (final track in tracks) {
      final latest = track.latest;
      if (latest == null) continue;
      final fixTime = DateTime.fromMillisecondsSinceEpoch(
        latest.gpsTime,
        isUtc: true,
      );
      final age = now.difference(fixTime);
      final speed = latest.speedKph ?? 0;
      positions.add(
        LiveVehiclePosition(
          label: track.label,
          vehicleId: track.vehicleId,
          latitude: latest.latitude,
          longitude: latest.longitude,
          fixTime: fixTime,
          speedKph: speed,
          moving: speed > settings.stationaryKph,
          age: age.isNegative ? Duration.zero : age,
          isDemo: latest.dataSource == GpsDataSource.playback,
        ),
      );

      if (age > settings.noSignalAfter) {
        alarms.add(
          TrackingAlarm(
            kind: TrackingAlarmKind.noSignal,
            subject: track.label,
            minutes: age.inMinutes,
          ),
        );
      }
      if (speed > settings.overspeedKph) {
        alarms.add(
          TrackingAlarm(
            kind: TrackingAlarmKind.overspeed,
            subject: track.label,
            speedKph: speed,
          ),
        );
      }
      final standing = _standingFor(track.points, settings.stationaryKph);
      if (standing >= settings.longStopAfter) {
        alarms.add(
          TrackingAlarm(
            kind: TrackingAlarmKind.longStop,
            subject: track.label,
            minutes: standing.inMinutes,
          ),
        );
      }
    }

    if (unlinkedDevices > 0) {
      alarms.add(
        TrackingAlarm(
          kind: TrackingAlarmKind.unlinkedDevice,
          subject: '',
          minutes: unlinkedDevices,
        ),
      );
    }

    return LiveTrackingSnapshot(
      generatedAt: now,
      positions: positions,
      alarms: alarms,
      unlinkedDevices: unlinkedDevices,
    );
  }

  /// How long the vehicle has been standing, counted from the newest point
  /// backwards while the speed stays under [stationaryKph].
  static Duration _standingFor(List<TrackingPoint> points, int stationaryKph) {
    if (points.isEmpty) return Duration.zero;
    var index = points.length - 1;
    final newest = points[index].gpsTime;
    var oldest = newest;
    while (index >= 0 && (points[index].speedKph ?? 0) <= stationaryKph) {
      oldest = points[index].gpsTime;
      index--;
    }
    if (oldest == newest) return Duration.zero;
    return Duration(milliseconds: newest - oldest);
  }
}
