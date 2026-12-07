import 'package:flutter_test/flutter_test.dart';
import 'package:fleet_system/core/money/money.dart';
import 'package:fleet_system/core/time/clock.dart';
import 'package:fleet_system/data/repositories/maintenance_repository.dart';
import 'package:fleet_system/data/repositories/operations_repository.dart';
import 'package:fleet_system/database/app_database.dart';
import 'package:fleet_system/domain/enums.dart';
import 'package:fleet_system/services/finance/settlement.dart';

import '../helpers/test_database.dart';

void main() {
  late AppDatabase db;
  late FixedClock clock;
  late FuelRepository fuel;
  late MaintenanceRepository maintenance;

  final from = DateTime.utc(2026, 12, 1);
  final to = DateTime.utc(2026, 12, 31, 23, 59);

  setUp(() async {
    db = await openTestDatabase();
    clock = FixedClock(DateTime.utc(2026, 12, 5, 9));
    fuel = FuelRepository(db: db, clock: clock, deviceId: 'device-a');
    maintenance = MaintenanceRepository(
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
  });

  tearDown(() async {
    await db.close();
  });

  Future<SettlementReport> settlement() async => buildSettlement(
    from: from,
    to: to,
    trips: const [],
    fuel: await (db.select(db.fuelRecords).get()),
    maintenance: await (db.select(db.maintenanceRecords).get()),
    expenses: const [],
  );

  test('a fill-up waits for approval and only then becomes a cost', () async {
    final record = await fuel.create(
      fuelDate: DateTime.utc(2026, 12, 5, 8),
      quantityMilliLitres: 60000,
      pricePerLitre: Money.parse('13.75'),
      vehicleId: 'vehicle-1',
      odometerKm: 1000,
    );
    expect(record.approvalStatus, ApprovalStatus.pending);
    expect((await settlement()).expensesMinor, 0);

    await fuel.review(record, approve: true);
    final approved = await (db.select(
      db.fuelRecords,
    )..where((t) => t.id.equals(record.id))).getSingle();
    expect(approved.approvalStatus, ApprovalStatus.approved);
    expect((await settlement()).expensesMinor, 82500);

    final audit = await (db.select(
      db.auditLogs,
    )..where((t) => t.action.equalsValue(AuditAction.approve))).get();
    expect(audit, hasLength(1));
    final outbox =
        await (db.select(db.syncOutbox)..where(
              (t) =>
                  t.operationType.equalsValue(SyncOperationType.statusChange),
            ))
            .get();
    expect(outbox, hasLength(1));
  });

  test('a rejected fill-up never becomes a cost', () async {
    final record = await fuel.create(
      fuelDate: DateTime.utc(2026, 12, 5, 8),
      quantityMilliLitres: 60000,
      pricePerLitre: Money.parse('13.75'),
      vehicleId: 'vehicle-1',
      odometerKm: 1000,
    );
    await fuel.review(record, approve: false, reason: 'wrong vehicle');

    expect((await settlement()).expensesMinor, 0);
    final pending = await fuel.pending();
    expect(pending, isEmpty);
  });

  test('maintenance follows the same rule', () async {
    final record = await maintenance.create(
      type: MaintenanceType.tires,
      vehicleId: 'vehicle-1',
      cost: Money.parse('400'),
      description: 'إطارات خلفية',
    );
    expect(record.approvalStatus, ApprovalStatus.pending);
    expect((await settlement()).expensesMinor, 0);

    await maintenance.review(record, approve: true);
    expect((await settlement()).expensesMinor, 40000);
  });
}
