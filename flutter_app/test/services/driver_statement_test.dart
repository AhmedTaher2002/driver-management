import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:fleet_system/core/time/clock.dart';
import 'package:fleet_system/data/repositories/driver_statement_repository.dart';
import 'package:fleet_system/database/app_database.dart';
import 'package:fleet_system/domain/enums.dart';

import '../helpers/test_database.dart';

void main() {
  late AppDatabase db;
  late FixedClock clock;
  late DriverStatementRepository statements;

  setUp(() async {
    db = await openTestDatabase();
    clock = FixedClock(DateTime.utc(2026, 12, 5, 9));
    statements = DriverStatementRepository(
      db: db,
      clock: clock,
      deviceId: 'device-a',
    );
    await db
        .into(db.vehicles)
        .insert(
          VehiclesCompanion.insert(
            id: 'vehicle-1',
            registrationNumber: 'ABC-123',
            vehicleName: 'Truck',
            createdAt: 0,
            updatedAt: 0,
          ),
        );
    await db
        .into(db.drivers)
        .insert(
          DriversCompanion.insert(
            id: 'driver-1',
            fullName: 'Driver One',
            phoneNumber: '01000000000',
            createdAt: 0,
            updatedAt: 0,
          ),
        );
  });

  tearDown(() async {
    await db.close();
  });

  Future<void> addTrip({
    required String id,
    required DateTime start,
    required int commissionMinor,
    TripStatus status = TripStatus.approved,
  }) async {
    await db
        .into(db.trips)
        .insert(
          TripsCompanion.insert(
            id: id,
            tripNumber: id,
            driverId: const Value('driver-1'),
            vehicleId: 'vehicle-1',
            tripSource: TripSource.driverManual,
            startTime: start.toUtc().millisecondsSinceEpoch,
            tripDate: start.toUtc().millisecondsSinceEpoch,
            tripPriceMinor: const Value(100000),
            commissionAmountMinor: Value(commissionMinor),
            status: status,
            createdAt: 0,
            updatedAt: 0,
          ),
        );
  }

  final december = (DateTime.utc(2026, 12, 1), DateTime.utc(2026, 12, 31, 23));

  test(
    'the statement shows each trip, the commission and what is due',
    () async {
      await addTrip(
        id: 't1',
        start: DateTime.utc(2026, 12, 3),
        commissionMinor: 20000,
      );
      await addTrip(
        id: 't2',
        start: DateTime.utc(2026, 12, 4),
        commissionMinor: 10000,
      );
      await addTrip(
        id: 't3',
        start: DateTime.utc(2026, 12, 5),
        commissionMinor: 50000,
        status: TripStatus.pendingReview,
      );

      final statement = await statements.statement(
        driverId: 'driver-1',
        from: december.$1,
        to: december.$2,
      );

      expect(statement.trips, hasLength(2));
      expect(statement.commissionMinor, 30000);
      expect(statement.dueMinor, 30000);
      expect(statement.paymentsMinor, 0);
    },
  );

  test('paying settles the period and a second payment is refused', () async {
    await addTrip(
      id: 't1',
      start: DateTime.utc(2026, 12, 3),
      commissionMinor: 20000,
    );
    await addTrip(
      id: 't2',
      start: DateTime.utc(2026, 12, 4),
      commissionMinor: 10000,
    );

    final payment = await statements.payDue(
      driverId: 'driver-1',
      from: december.$1,
      to: december.$2,
    );
    expect(payment.amountMinor.abs(), 30000);

    final after = await statements.statement(
      driverId: 'driver-1',
      from: december.$1,
      to: december.$2,
    );
    expect(after.dueMinor, 0);
    expect(after.settledMinor, 30000);
    expect(after.paymentsMinor, 30000);

    final trips = await (db.select(db.trips)).get();
    expect(trips.every((trip) => trip.settledAt != null), isTrue);
    expect(
      trips.every((trip) => trip.settlementTransactionId == payment.id),
      isTrue,
    );

    // The same period cannot be paid twice.
    await expectLater(
      statements.payDue(
        driverId: 'driver-1',
        from: december.$1,
        to: december.$2,
      ),
      throwsA(isA<NothingToPayException>()),
    );

    // A later settlement only sees the unpaid trips.
    await addTrip(
      id: 't4',
      start: DateTime.utc(2026, 12, 20),
      commissionMinor: 15000,
    );
    final next = await statements.statement(
      driverId: 'driver-1',
      from: december.$1,
      to: december.$2,
    );
    expect(next.dueMinor, 15000);
  });

  test(
    'a trip paid in an earlier period is not paid again in a wider one',
    () async {
      await addTrip(
        id: 't1',
        start: DateTime.utc(2026, 12, 3),
        commissionMinor: 20000,
      );
      await statements.payDue(
        driverId: 'driver-1',
        from: DateTime.utc(2026, 12, 1),
        to: DateTime.utc(2026, 12, 3, 23),
      );
      await addTrip(
        id: 't2',
        start: DateTime.utc(2026, 12, 10),
        commissionMinor: 10000,
      );

      final wide = await statements.statement(
        driverId: 'driver-1',
        from: DateTime.utc(2026, 11, 1),
        to: DateTime.utc(2026, 12, 31, 23),
      );
      expect(wide.commissionMinor, 30000);
      expect(wide.dueMinor, 10000);

      final payment = await statements.payDue(
        driverId: 'driver-1',
        from: DateTime.utc(2026, 11, 1),
        to: DateTime.utc(2026, 12, 31, 23),
      );
      expect(payment.amountMinor.abs(), 10000);
    },
  );
}
