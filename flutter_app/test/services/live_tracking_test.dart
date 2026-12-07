import 'package:fleet_system/database/app_database.dart';
import 'package:fleet_system/domain/enums.dart';
import 'package:fleet_system/services/tracking/live_tracking.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime.utc(2026, 12, 5, 12);

  TrackingPoint point({
    required DateTime at,
    int speedKph = 60,
    GpsDataSource source = GpsDataSource.live,
  }) => TrackingPoint(
    id: 'p-${at.millisecondsSinceEpoch}',
    imei: 'imei-1',
    vehicleId: 'vehicle-1',
    latitude: 30.05,
    longitude: 31.23,
    speedKph: speedKph,
    gpsTime: at.toUtc().millisecondsSinceEpoch,
    dataSource: source,
    isValid: true,
    createdAt: 0,
  );

  List<TrackingPoint> driving(DateTime from, int minutes) => [
    for (var i = 0; i <= minutes; i++)
      point(at: from.add(Duration(minutes: i)), speedKph: 70),
  ];

  test('the latest point becomes the position, with its age', () {
    final track = VehicleTrack(
      label: 'ABC-123',
      vehicleId: 'vehicle-1',
      points: driving(now.subtract(const Duration(minutes: 5)), 5),
    );

    final snapshot = LiveTrackingService.build(now: now, tracks: [track]);

    expect(snapshot.positions, hasLength(1));
    final position = snapshot.positions.single;
    expect(position.label, 'ABC-123');
    expect(position.speedKph, 70);
    expect(position.moving, isTrue);
    expect(position.age, Duration.zero);
    expect(snapshot.alarms, isEmpty);
  });

  test('a stale fix is an alarm', () {
    final track = VehicleTrack(
      label: 'ABC-123',
      points: driving(now.subtract(const Duration(hours: 1)), 5),
    );

    final snapshot = LiveTrackingService.build(now: now, tracks: [track]);

    expect(
      snapshot.alarms.map((alarm) => alarm.kind),
      contains(TrackingAlarmKind.noSignal),
    );
    expect(snapshot.alarms.first.minutes, greaterThanOrEqualTo(20));
  });

  test('speeding is an alarm', () {
    final track = VehicleTrack(
      label: 'ABC-123',
      points: [point(at: now, speedKph: 140)],
    );

    final snapshot = LiveTrackingService.build(now: now, tracks: [track]);

    expect(snapshot.alarms.single.kind, TrackingAlarmKind.overspeed);
    expect(snapshot.alarms.single.speedKph, 140);
  });

  test('standing for longer than the limit is an alarm', () {
    final start = now.subtract(const Duration(minutes: 40));
    final track = VehicleTrack(
      label: 'ABC-123',
      points: [
        for (var i = 0; i <= 40; i++)
          point(at: start.add(Duration(minutes: i)), speedKph: 0),
      ],
    );

    final snapshot = LiveTrackingService.build(now: now, tracks: [track]);

    final alarm = snapshot.alarms.single;
    expect(alarm.kind, TrackingAlarmKind.longStop);
    expect(alarm.minutes, greaterThanOrEqualTo(30));
    expect(snapshot.positions.single.moving, isFalse);
  });

  test('a short stop is not an alarm', () {
    final start = now.subtract(const Duration(minutes: 10));
    final track = VehicleTrack(
      label: 'ABC-123',
      points: [
        for (var i = 0; i <= 10; i++)
          point(at: start.add(Duration(minutes: i)), speedKph: 0),
      ],
    );

    final snapshot = LiveTrackingService.build(now: now, tracks: [track]);

    expect(snapshot.alarms, isEmpty);
  });

  test('a device with no vehicle linked is flagged', () {
    final snapshot = LiveTrackingService.build(
      now: now,
      tracks: const [],
      unlinkedDevices: 2,
    );

    expect(snapshot.alarms, hasLength(1));
    expect(snapshot.alarms.single.kind, TrackingAlarmKind.unlinkedDevice);
    expect(snapshot.unlinkedDevices, 2);
  });

  test('playback points are marked as demo data', () {
    final track = VehicleTrack(
      label: 'DEMO',
      points: [point(at: now, source: GpsDataSource.playback)],
    );

    final snapshot = LiveTrackingService.build(now: now, tracks: [track]);

    expect(snapshot.positions.single.isDemo, isTrue);
    expect(snapshot.isDemo, isTrue);
  });
}
