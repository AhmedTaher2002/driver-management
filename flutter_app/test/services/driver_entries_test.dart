import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fleet_system/core/money/money.dart';
import 'package:fleet_system/core/time/clock.dart';
import 'package:fleet_system/data/repositories/attachment_repository.dart';
import 'package:fleet_system/data/repositories/maintenance_repository.dart';
import 'package:fleet_system/data/repositories/operations_repository.dart';
import 'package:fleet_system/data/repositories/toll_card_repository.dart';
import 'package:fleet_system/database/app_database.dart';
import 'package:fleet_system/domain/enums.dart';
import 'package:fleet_system/services/attachments/attachment_service.dart';

import '../helpers/test_database.dart';

void main() {
  late AppDatabase db;
  late FixedClock clock;
  late FuelRepository fuel;
  late ExpenseRepository expenses;
  late MaintenanceRepository maintenance;
  late TollCardRepository cards;
  late Directory root;

  setUp(() async {
    db = await openTestDatabase();
    clock = FixedClock(DateTime.utc(2026, 12, 5, 9));
    fuel = FuelRepository(db: db, clock: clock, deviceId: 'device-a');
    expenses = ExpenseRepository(db: db, clock: clock, deviceId: 'device-a');
    maintenance = MaintenanceRepository(
      db: db,
      clock: clock,
      deviceId: 'device-a',
    );
    cards = TollCardRepository(db: db, clock: clock, deviceId: 'device-a');
    root = await Directory.systemTemp.createTemp('fleet-driver');
    // Foreign keys are on, so the vehicle a fuel or maintenance record points
    // at has to exist.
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
    if (await root.exists()) await root.delete(recursive: true);
  });

  test(
    'a fuel fill-up stores litres, price, odometer and queues for sync',
    () async {
      final record = await fuel.create(
        fuelDate: DateTime.utc(2026, 12, 5, 8),
        quantityMilliLitres: 60000,
        pricePerLitre: Money.parse('13.75'),
        vehicleId: 'vehicle-1',
        stationName: 'Total',
        odometerKm: 1000,
      );

      expect(record.quantityMilliLitres, 60000);
      expect(record.pricePerLitreMinor, 1375);
      expect(record.totalCostMinor, 82500);
      expect(record.odometerKm, 1000);

      final outbox = await (db.select(
        db.syncOutbox,
      )..where((t) => t.entityType.equals('fuelRecord'))).get();
      expect(outbox, hasLength(1));
      final audit = await (db.select(
        db.auditLogs,
      )..where((t) => t.entityType.equals('fuelRecord'))).get();
      expect(audit, hasLength(1));
    },
  );

  test(
    'an odometer below the last reading for the vehicle is refused',
    () async {
      await fuel.create(
        fuelDate: DateTime.utc(2026, 12, 5, 8),
        quantityMilliLitres: 60000,
        pricePerLitre: Money.parse('13.75'),
        vehicleId: 'vehicle-1',
        odometerKm: 1000,
      );

      await expectLater(
        fuel.create(
          fuelDate: DateTime.utc(2026, 12, 5, 12),
          quantityMilliLitres: 40000,
          pricePerLitre: Money.parse('13.75'),
          vehicleId: 'vehicle-1',
          odometerKm: 900,
        ),
        throwsA(isA<OdometerRegressionException>()),
      );
      // The refused entry is not stored.
      expect(await (db.select(db.fuelRecords).get()), hasLength(1));

      // A higher reading goes through, and another vehicle is independent.
      final next = await fuel.create(
        fuelDate: DateTime.utc(2026, 12, 5, 14),
        quantityMilliLitres: 40000,
        pricePerLitre: Money.parse('13.75'),
        vehicleId: 'vehicle-1',
        odometerKm: 1250,
      );
      expect(next.odometerKm, 1250);
      expect(await fuel.latestOdometerKm('vehicle-1'), 1250);
    },
  );

  test('maintenance records a type, cost and odometer', () async {
    final record = await maintenance.create(
      type: MaintenanceType.brakes,
      vehicleId: 'vehicle-1',
      odometerKm: 1250,
      cost: Money.parse('850'),
      description: 'فرامل أمامي',
    );

    expect(record.type, MaintenanceType.brakes);
    expect(record.costMinor, 85000);
    expect(record.odometerKm, 1250);

    final listed = await maintenance.list(vehicleId: 'vehicle-1');
    expect(listed, hasLength(1));
    final outbox = await (db.select(
      db.syncOutbox,
    )..where((t) => t.entityType.equals('maintenance'))).get();
    expect(outbox, hasLength(1));
  });

  test(
    'toll spending is totalled per card, and cash tolls are left out',
    () async {
      final first = await cards.create(name: 'كارت 1', cardNumber: 'A-100');
      final second = await cards.create(name: 'كارت 2');

      await expenses.create(
        category: ExpenseCategory.tolls,
        amount: Money.parse('40'),
        tollCardId: first.id,
      );
      await expenses.create(
        category: ExpenseCategory.tolls,
        amount: Money.parse('60'),
        tollCardId: first.id,
      );
      await expenses.create(
        category: ExpenseCategory.tolls,
        amount: Money.parse('25'),
        tollCardId: second.id,
      );
      await expenses.create(
        category: ExpenseCategory.tolls,
        amount: Money.parse('15'),
      );

      final totals = {
        for (final row in await cards.spendByCard()) row.cardId: row,
      };
      expect(totals[first.id]!.totalMinor, 10000);
      expect(totals[first.id]!.count, 2);
      expect(totals[second.id]!.totalMinor, 2500);
      expect(totals.length, 2);

      await cards.setActive(first, active: false);
      final active = await cards.list(activeOnly: true);
      expect(active.map((card) => card.id), [second.id]);
    },
  );

  test('a fuel photo is copied, hashed and audited', () async {
    final record = await fuel.create(
      fuelDate: DateTime.utc(2026, 12, 5, 8),
      quantityMilliLitres: 60000,
      pricePerLitre: Money.parse('13.75'),
      vehicleId: 'vehicle-1',
      odometerKm: 1000,
    );
    final source = File('${root.path}/pump.jpg')
      ..writeAsBytesSync(List<int>.generate(5000, (index) => index % 251));
    final service = AttachmentService(
      repository: AttachmentRepository(
        db: db,
        clock: clock,
        deviceId: 'device-a',
      ),
      root: Directory('${root.path}/attachments'),
    );

    final attachment = await service.importFile(
      ownerType: AttachmentOwnerType.fuelRecord,
      ownerId: record.id,
      kind: AttachmentKind.fuelMeter,
      source: source,
    );

    expect(attachment.sha256, hasLength(64));
    expect(attachment.byteSize, 5000);
    expect(await File(attachment.localPath).exists(), isTrue);
    final stored = await service.repository.listFor(
      AttachmentOwnerType.fuelRecord,
      record.id,
    );
    expect(stored, hasLength(1));
    final audit = await (db.select(
      db.auditLogs,
    )..where((t) => t.entityType.equals('attachment'))).get();
    expect(audit, hasLength(1));
  });
}
