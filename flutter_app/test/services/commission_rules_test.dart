import 'package:flutter_test/flutter_test.dart';
import 'package:fleet_system/core/money/money.dart';
import 'package:fleet_system/core/time/clock.dart';
import 'package:fleet_system/data/repositories/master_data_repository.dart';
import 'package:fleet_system/data/repositories/operations_repository.dart';
import 'package:fleet_system/database/app_database.dart';
import 'package:fleet_system/domain/enums.dart';

import '../helpers/test_database.dart';

void main() {
  late AppDatabase db;
  late FixedClock clock;
  late CommissionRuleRepository rules;
  late TripRepository trips;

  setUp(() async {
    db = await openTestDatabase();
    clock = FixedClock(DateTime.utc(2026, 12, 5, 10));
    rules = CommissionRuleRepository(
      db: db,
      clock: clock,
      deviceId: 'device-a',
    );
    trips = TripRepository(db: db, clock: clock, deviceId: 'device-a');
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

  test('with no rule configured, the default is 20% of the trip', () async {
    final active = await rules.activeRules();
    expect(active, hasLength(1));
    expect(active.single.type, CommissionRuleType.percentage);
    expect(active.single.value, 2000);

    final trip = await trips.createManual(
      vehicleId: 'vehicle-1',
      driverId: 'driver-1',
      startTime: DateTime.utc(2026, 12, 5, 8),
      tripPrice: Money.parse('1000'),
    );

    expect(trip.commissionAmountMinor, 20000);
    expect(trip.commissionSnapshotJson, isNotNull);
    expect(trip.commissionSnapshotJson, contains('"ruleValue":2000'));
  });

  test('the admin changes the percentage and only new trips use it', () async {
    final before = await trips.createManual(
      vehicleId: 'vehicle-1',
      driverId: 'driver-1',
      startTime: DateTime.utc(2026, 12, 5, 8),
      tripPrice: Money.parse('1000'),
    );

    final rule = (await rules.activeRules()).single;
    final row = await (db.select(
      db.commissionRules,
    )..where((t) => t.id.equals(rule.id))).getSingle();
    await rules.updateValue(row, basisPoints: 2500);

    final after = await trips.createManual(
      vehicleId: 'vehicle-1',
      driverId: 'driver-1',
      startTime: DateTime.utc(2026, 12, 5, 12),
      tripPrice: Money.parse('1000'),
    );

    expect(after.commissionAmountMinor, 25000);
    // The earlier trip keeps the snapshot it was priced with.
    expect(before.commissionAmountMinor, 20000);
    final reloaded = await (db.select(
      db.trips,
    )..where((t) => t.id.equals(before.id))).getSingle();
    expect(reloaded.commissionAmountMinor, 20000);

    // Calling again does not stack a second default rule.
    expect(await rules.activeRules(), hasLength(1));
  });
}
