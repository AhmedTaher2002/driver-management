import 'package:fleet_system/app/permissions.dart';
import 'package:fleet_system/core/money/money.dart';
import 'package:fleet_system/core/time/clock.dart';
import 'package:fleet_system/data/repositories/driver_statement_repository.dart';
import 'package:fleet_system/data/repositories/finance_repository.dart';
import 'package:fleet_system/data/repositories/maintenance_repository.dart';
import 'package:fleet_system/data/repositories/master_data_repository.dart';
import 'package:fleet_system/data/repositories/operations_repository.dart';
import 'package:fleet_system/data/repositories/settings_repository.dart';
import 'package:fleet_system/database/app_database.dart';
import 'package:fleet_system/domain/enums.dart';
import 'package:fleet_system/services/auth/role_lock.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_database.dart';

void main() {
  late AppDatabase db;
  late FixedClock clock;
  final driver = RoleGuard.fixed(AppRole.driver);
  final admin = RoleGuard.fixed(AppRole.admin);

  setUp(() async {
    db = await openTestDatabase();
    clock = FixedClock(DateTime.utc(2026, 12, 5, 9));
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

  TripRepository trips(RoleGuard guard) =>
      TripRepository(db: db, clock: clock, deviceId: 'device-a', guard: guard);
  ExpenseRepository expenses(RoleGuard guard) => ExpenseRepository(
    db: db,
    clock: clock,
    deviceId: 'device-a',
    guard: guard,
  );
  FuelRepository fuel(RoleGuard guard) =>
      FuelRepository(db: db, clock: clock, deviceId: 'device-a', guard: guard);
  MaintenanceRepository maintenance(RoleGuard guard) => MaintenanceRepository(
    db: db,
    clock: clock,
    deviceId: 'device-a',
    guard: guard,
  );
  FinanceRepository ledger(RoleGuard guard) => FinanceRepository(
    db: db,
    clock: clock,
    deviceId: 'device-a',
    guard: guard,
  );
  DriverStatementRepository statement(RoleGuard guard) =>
      DriverStatementRepository(
        db: db,
        clock: clock,
        deviceId: 'device-a',
        guard: guard,
      );
  CommissionRuleRepository rules(RoleGuard guard) => CommissionRuleRepository(
    db: db,
    clock: clock,
    deviceId: 'device-a',
    guard: guard,
  );

  group('the guard', () {
    test('gives an owner admin every fleet capability, not the owners', () {
      for (final capability in Capability.values) {
        final ownedBySuperAdminOnly =
            capability == Capability.manageOwners ||
            capability == Capability.changeRole ||
            capability == Capability.recordRoadEntries;
        if (ownedBySuperAdminOnly) {
          expect(admin.can(capability), isFalse);
          expect(
            () => admin.require(capability),
            throwsA(isA<PermissionDeniedException>()),
          );
          continue;
        }
        expect(admin.can(capability), isTrue);
        admin.require(capability);
      }
    });

    test('the super admin holds every capability', () {
      final superAdmin = RoleGuard.fixed(AppRole.superAdmin);
      for (final capability in Capability.values) {
        expect(superAdmin.can(capability), isTrue);
        superAdmin.require(capability);
      }
    });

    test('a driver device gets road entries and nothing else', () {
      for (final capability in Capability.values) {
        if (capability == Capability.recordRoadEntries) {
          expect(driver.can(capability), isTrue);
          continue;
        }
        expect(driver.can(capability), isFalse);
        expect(
          () => driver.require(capability),
          throwsA(isA<PermissionDeniedException>()),
        );
      }
    });

    test('reads the live role, so a role change takes effect at once', () {
      var current = AppRole.driver;
      final guard = RoleGuard(() => current);
      expect(guard.can(Capability.payDriver), isFalse);
      current = AppRole.admin;
      expect(guard.can(Capability.payDriver), isTrue);
    });
  });

  group('a driver device is blocked in the service layer', () {
    test('it cannot approve a trip, the admin can', () async {
      final trip = await trips(admin).createManual(
        vehicleId: 'vehicle-1',
        startTime: DateTime.utc(2026, 12, 5, 8),
        tripPrice: Money.parse('500'),
      );

      await expectLater(
        trips(driver).approve(trip),
        throwsA(isA<PermissionDeniedException>()),
      );
      var stored = await trips(admin).findById(trip.id);
      expect(stored!.status, TripStatus.pendingReview);

      await trips(admin).approve(trip);
      stored = await trips(admin).findById(trip.id);
      expect(stored!.status, TripStatus.approved);
    });

    test('it cannot approve a fill-up', () async {
      final record = await fuel(driver).create(
        fuelDate: DateTime.utc(2026, 12, 5, 8),
        quantityMilliLitres: 60000,
        pricePerLitre: Money.parse('13.75'),
        vehicleId: 'vehicle-1',
        odometerKm: 1000,
      );

      await expectLater(
        fuel(driver).review(record, approve: true),
        throwsA(isA<PermissionDeniedException>()),
      );
      await fuel(admin).review(record, approve: true);
      final stored = await (db.select(
        db.fuelRecords,
      )..where((t) => t.id.equals(record.id))).getSingle();
      expect(stored.approvalStatus, ApprovalStatus.approved);
    });

    test('it cannot approve an expense or a maintenance record', () async {
      final expense = await expenses(driver).create(
        category: ExpenseCategory.food,
        amount: Money.parse('120'),
        vehicleId: 'vehicle-1',
      );
      final record = await maintenance(driver).create(
        type: MaintenanceType.tires,
        vehicleId: 'vehicle-1',
        cost: Money.parse('400'),
        description: 'إطارات خلفية',
      );

      await expectLater(
        expenses(driver).review(expense, approve: true),
        throwsA(isA<PermissionDeniedException>()),
      );
      await expectLater(
        maintenance(driver).review(record, approve: true),
        throwsA(isA<PermissionDeniedException>()),
      );
    });

    test('it cannot write to the ledger or pay a driver', () async {
      await expectLater(
        ledger(driver).append(
          driverId: 'driver-1',
          type: FinancialTransactionType.bonus,
          amount: Money.parse('100'),
        ),
        throwsA(isA<PermissionDeniedException>()),
      );
      await expectLater(
        statement(driver).payDue(
          driverId: 'driver-1',
          from: DateTime.utc(2026, 12, 1),
          to: DateTime.utc(2026, 12, 31),
        ),
        throwsA(isA<PermissionDeniedException>()),
      );
    });

    test('it cannot change the commission percentage', () async {
      final rule = await rules(driver).create(
        name: 'Default',
        type: CommissionRuleType.percentage,
        value: 2000,
        effectiveFrom: DateTime.utc(2020),
      );

      await expectLater(
        rules(driver).updateValue(rule, basisPoints: 3000),
        throwsA(isA<PermissionDeniedException>()),
      );
      final updated = await rules(admin).updateValue(rule, basisPoints: 3000);
      expect(updated.value, 3000);
    });
  });

  group('the device role', () {
    late RoleLockService lock;

    setUp(() {
      lock = RoleLockService(
        settings: SettingsRepository(
          db: db,
          clock: clock,
          deviceId: 'device-a',
        ),
      );
    });

    test('is chosen once and then locked', () async {
      expect(await lock.isLocked(), isFalse);
      await lock.lockTo(AppRole.driver);

      expect(await lock.isLocked(), isTrue);
      expect(await lock.role(), AppRole.driver);
      await expectLater(
        lock.lockTo(AppRole.admin),
        throwsA(isA<RoleAlreadyLockedException>()),
      );
      expect(await lock.role(), AppRole.driver);
    });

    test('cannot be changed without the admin PIN', () async {
      await lock.lockTo(AppRole.driver);

      await expectLater(
        lock.changeRole(to: AppRole.admin, adminPin: '1234'),
        throwsA(isA<AdminPinMissingException>()),
      );
      await lock.recordAdminPin('1234');
      await expectLater(
        lock.changeRole(to: AppRole.admin, adminPin: '9999'),
        throwsA(isA<WrongAdminPinException>()),
      );
      expect(await lock.role(), AppRole.driver);

      await lock.changeRole(to: AppRole.admin, adminPin: '1234');
      expect(await lock.role(), AppRole.admin);
    });

    test('only a hash of the admin PIN is stored', () async {
      await lock.recordAdminPin('1234');
      final settings = SettingsRepository(
        db: db,
        clock: clock,
        deviceId: 'device-a',
      );
      final stored = await settings.get(SettingsKeys.adminPinHash);

      expect(stored, isNotNull);
      expect(stored, startsWith('v1\$'));
      expect(stored, isNot(contains('1234')));
      expect(await lock.verifyAdminPin('1234'), isTrue);
    });

    test('a role chosen before the lock existed is locked on start', () async {
      final settings = SettingsRepository(
        db: db,
        clock: clock,
        deviceId: 'device-a',
      );
      await settings.set(SettingsKeys.role, 'admin');

      await lock.lockExisting(AppRole.admin);

      expect(await lock.isLocked(), isTrue);
      expect(await lock.role(), AppRole.admin);
    });
  });
}
