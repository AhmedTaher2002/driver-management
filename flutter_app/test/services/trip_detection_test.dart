import 'package:fleet_system/services/detection/trip_detection_engine.dart';
import 'package:flutter_test/flutter_test.dart';

DetectionSample sample(
  int minute,
  int second, {
  double lat = 30.0,
  double lon = 31.0,
  int speed = 30,
  int acc = 1,
}) {
  return DetectionSample(
    imei: '111111111111111',
    latitude: lat,
    longitude: lon,
    gpsTime: DateTime.utc(2026, 1, 1, 10, minute, second),
    speedKph: speed,
    accStatus: acc,
  );
}

void main() {
  const imei = '111111111111111';

  test('ACC on alone does not start a trip', () {
    final engine = TripDetectionEngine(imei: imei);
    final events = engine.onSample(sample(0, 0, speed: 0, acc: 1));
    expect(events, isEmpty);
    expect(engine.state.state.name, 'idle');
  });

  test('a single fast sample does not start a trip', () {
    final engine = TripDetectionEngine(imei: imei);
    final events = engine.onSample(sample(0, 0));
    expect(events.whereType<TripStarted>(), isEmpty);
  });

  test('sustained movement starts one trip and never duplicates it', () {
    final engine = TripDetectionEngine(imei: imei);
    final started = <TripStarted>[];
    var lat = 30.0;
    for (var i = 0; i < 6; i++) {
      lat += 0.002; // ~220 m per sample
      started.addAll(
        engine.onSample(sample(0, i * 30, lat: lat)).whereType<TripStarted>(),
      );
    }
    expect(started, hasLength(1));
    expect(engine.state.state.name, 'inProgress');

    // Replaying the same movement through a fresh engine with the persisted
    // state must not start a second trip.
    final resumed = TripDetectionEngine(imei: imei, initial: engine.state);
    final more = resumed.onSample(sample(3, 0, lat: lat + 0.002));
    expect(more.whereType<TripStarted>(), isEmpty);
  });

  test('short stop keeps the trip open and a long stop completes it', () {
    final engine = TripDetectionEngine(imei: imei);
    var lat = 30.0;
    for (var i = 0; i < 6; i++) {
      lat += 0.002;
      engine.onSample(sample(0, i * 30, lat: lat));
    }
    // Two minutes stopped: not enough.
    engine.onSample(sample(3, 0, lat: lat, speed: 0));
    engine.onSample(sample(5, 0, lat: lat, speed: 0));
    expect(engine.state.state.name, 'stopCandidate');

    // Another four minutes: completed.
    final completed = engine
        .onSample(sample(9, 0, lat: lat, speed: 0))
        .whereType<TripCompleted>()
        .toList();
    expect(completed, hasLength(1));
    expect(completed.single.distanceMeters, greaterThan(300));
  });

  test('a long GPS gap marks uncertainty', () {
    final engine = TripDetectionEngine(imei: imei);
    var lat = 30.0;
    for (var i = 0; i < 6; i++) {
      lat += 0.002;
      engine.onSample(sample(0, i * 30, lat: lat));
    }
    final events = engine.onSample(sample(45, 0, lat: lat + 0.002));
    expect(events.whereType<DetectionUncertainty>(), isNotEmpty);
  });

  test('invalid coordinates are ignored', () {
    final engine = TripDetectionEngine(imei: imei);
    expect(engine.onSample(sample(0, 0, lat: 0, lon: 0)), isEmpty);
    expect(engine.state.state.name, 'idle');
  });
}
