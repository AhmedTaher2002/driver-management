import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:fleet_system/core/money/money.dart';
import 'package:fleet_system/core/time/clock.dart';
import 'package:fleet_system/data/repositories/master_data_repository.dart';
import 'package:fleet_system/data/repositories/operations_repository.dart';
import 'package:fleet_system/data/repositories/tracking_repository.dart';
import 'package:fleet_system/database/app_database.dart';
import 'package:fleet_system/domain/enums.dart';
import 'package:fleet_system/services/tracking/gps_feed.dart';
import 'package:fleet_system/services/tracking/trip_ingestion_service.dart';

import '../helpers/test_database.dart';

void main() {
  late AppDatabase db;
  late FixedClock clock;
  late TrackingRepository tracking;
  late TripRepository trips;
  late VehicleRepository vehicles;

  setUp(() async {
    db = await openTestDatabase();
    clock = FixedClock(DateTime.utc(2026, 12, 5, 12));
    tracking = TrackingRepository(
      db: db,
      clock: clock,
      deviceId: 'device-test',
    );
    trips = TripRepository(db: db, clock: clock, deviceId: 'device-test');
    vehicles = VehicleRepository(db: db, clock: clock, deviceId: 'device-test');
    final now = clock.nowEpochMillis();
    await db
        .into(db.drivers)
        .insert(
          DriversCompanion.insert(
            id: 'drv-1',
            fullName: 'Test Driver',
            phoneNumber: '01000000000',
            createdAt: now,
            updatedAt: now,
          ),
        );
    await db
        .into(db.vehicles)
        .insert(
          VehiclesCompanion.insert(
            id: 'veh-1',
            registrationNumber: 'ABC-123',
            vehicleName: 'Truck',
            createdAt: now,
            updatedAt: now,
          ),
        );
    await db
        .into(db.vehicleAssignments)
        .insert(
          VehicleAssignmentsCompanion.insert(
            id: 'asg-1',
            vehicleId: 'veh-1',
            driverId: 'drv-1',
            assignedAt: now,
          ),
        );
    await db
        .into(db.trackingDevices)
        .insert(
          TrackingDevicesCompanion.insert(
            id: 'dev-1',
            imei: '358899123456789',
            vehicleId: const Value('veh-1'),
            createdAt: now,
            updatedAt: now,
          ),
        );
  });

  tearDown(() async => db.close());

  test('GPS playback becomes one reviewed trip with route and stops', () async {
    final service = TripIngestionService(
      tracking: tracking,
      trips: trips,
      vehicles: vehicles,
      feed: DemoGpsFeed(),
      deviceId: 'device-test',
    );
    final from = DateTime.utc(2026, 12, 5, 5);
    final result = await service.ingestDevice(
      imei: '358899123456789',
      from: from,
      to: from.add(const Duration(hours: 10)),
    );

    expect(result.pointsStored, greaterThan(100));
    expect(result.tripsStarted, 1);
    expect(result.tripsCompleted, 1);

    final all = await trips.watchAll().first;
    expect(all, hasLength(1));
    final trip = all.single;
    expect(trip.tripSource, TripSource.automaticGps);
    expect(trip.status, TripStatus.pendingReview);
    expect(trip.driverId, 'drv-1');
    expect(trip.trackingDeviceImei, '358899123456789');
    expect(trip.endTime, isNotNull);
    expect(trip.distanceMeters, greaterThan(100000));
    expect(trip.startLatitude, isNotNull);
    expect(trip.endLatitude, isNotNull);
    expect(trip.hasDetectionUncertainty, isFalse);

    final route = await trips.routePoints(trip.id);
    expect(route.length, greaterThan(100));
    final stops = await trips.stops(trip.id);
    expect(stops, isNotEmpty);
    expect(stops.first.durationSeconds, greaterThanOrEqualTo(60));
  });

  test('replaying the same window never duplicates a trip', () async {
    final service = TripIngestionService(
      tracking: tracking,
      trips: trips,
      vehicles: vehicles,
      feed: DemoGpsFeed(),
      deviceId: 'device-test',
    );
    final from = DateTime.utc(2026, 12, 5, 5);
    final to = from.add(const Duration(hours: 10));
    await service.ingestDevice(imei: '358899123456789', from: from, to: to);
    final second = await service.ingestDevice(
      imei: '358899123456789',
      from: from,
      to: to,
    );

    expect(second.tripsStarted, 0);
    expect(second.tripsCompleted, 0);
    expect(await trips.watchAll().first, hasLength(1));
  });

  test('a device with no vehicle records points but creates no trip', () async {
    final now = clock.nowEpochMillis();
    await db
        .into(db.trackingDevices)
        .insert(
          TrackingDevicesCompanion.insert(
            id: 'dev-2',
            imei: '358899123456790',
            createdAt: now,
            updatedAt: now,
          ),
        );
    final service = TripIngestionService(
      tracking: tracking,
      trips: trips,
      vehicles: vehicles,
      feed: DemoGpsFeed(),
      deviceId: 'device-test',
    );
    final from = DateTime.utc(2026, 12, 5, 5);
    final result = await service.ingestDevice(
      imei: '358899123456790',
      from: from,
      to: from.add(const Duration(hours: 10)),
    );

    expect(result.pointsStored, greaterThan(0));
    expect(result.tripsStarted, 0);
    expect(await trips.watchAll().first, isEmpty);
  });

  test(
    'setting a price on a detected trip stores it and keeps it pending',
    () async {
      final service = TripIngestionService(
        tracking: tracking,
        trips: trips,
        vehicles: vehicles,
        feed: DemoGpsFeed(),
        deviceId: 'device-test',
      );
      final from = DateTime.utc(2026, 12, 5, 5);
      await service.ingestDevice(
        imei: '358899123456789',
        from: from,
        to: from.add(const Duration(hours: 10)),
      );
      final trip = (await trips.watchAll().first).single;

      final updated = await trips.updatePrice(trip, Money.parse('2,000'));

      expect(updated.tripPriceMinor, 200000);
      expect(updated.status, TripStatus.pendingReview);
      expect(updated.version, trip.version + 1);
    },
  );
}
