import 'package:flutter_test/flutter_test.dart';
import 'package:fleet_system/app/permissions.dart';
import 'package:fleet_system/core/time/clock.dart';
import 'package:fleet_system/data/repositories/master_data_repository.dart';
import 'package:fleet_system/database/app_database.dart';
import 'package:fleet_system/domain/enums.dart';

import '../helpers/test_database.dart';

/// The three-level model: a super admin owns the owner accounts, an owner admin
/// only ever reads his own vehicles and drivers, and a driver reads his own
/// road records.
void main() {
  late AppDatabase db;
  late FixedClock clock;
  late OwnerRepository owners;
  late DriverRepository drivers;
  late VehicleRepository vehicles;

  setUp(() async {
    db = await openTestDatabase();
    clock = FixedClock(DateTime.utc(2026, 12, 7, 12));
    owners = OwnerRepository(db: db, clock: clock, deviceId: 'device-a');
    drivers = DriverRepository(db: db, clock: clock, deviceId: 'device-a');
    vehicles = VehicleRepository(db: db, clock: clock, deviceId: 'device-a');
  });

  tearDown(() async => db.close());

  test('a driver and a vehicle belong to the owner that created them', () async {
    final nile = await owners.create(
      companyName: 'شركة النيل للنقل',
      ownerName: 'أحمد صابر',
      phoneNumber: '0100 111 2233',
    );
    final delta = await owners.create(
      companyName: 'مؤسسة الدلتا للتوزيع',
      ownerName: 'منى عبد الله',
      phoneNumber: '0122 555 8899',
    );

    await drivers.create(
      fullName: 'محمود',
      phoneNumber: '0100 123 4567',
      ownerId: nile.id,
    );
    await drivers.create(
      fullName: 'سيد',
      phoneNumber: '0110 987 6543',
      ownerId: delta.id,
    );
    await vehicles.create(
      registrationNumber: 'أ ب ج 1234',
      vehicleName: 'نقل 128',
      ownerId: nile.id,
    );

    final nileDrivers = await drivers.listAll(ownerId: nile.id);
    final deltaDrivers = await drivers.listAll(ownerId: delta.id);
    expect(nileDrivers.map((driver) => driver.fullName), ['محمود']);
    expect(deltaDrivers.map((driver) => driver.fullName), ['سيد']);

    final nileVehicles = await vehicles.listAll(ownerId: nile.id);
    final deltaVehicles = await vehicles.listAll(ownerId: delta.id);
    expect(nileVehicles.map((vehicle) => vehicle.vehicleName), ['نقل 128']);
    expect(deltaVehicles, isEmpty);

    // The super admin reads everything: no owner scope at all.
    expect((await drivers.listAll()).length, 2);
    expect((await owners.listAll()).length, 2);
  });

  test('permission sets: only the super admin manages owners', () {
    final superAdmin = RoleGuard.fixed(AppRole.superAdmin);
    final ownerAdmin = RoleGuard.fixed(AppRole.admin);
    final driver = RoleGuard.fixed(AppRole.driver);

    expect(superAdmin.can(Capability.manageOwners), isTrue);
    expect(ownerAdmin.can(Capability.manageOwners), isFalse);
    expect(driver.can(Capability.manageOwners), isFalse);

    // An owner admin runs his own cars and drivers.
    expect(ownerAdmin.can(Capability.manageDrivers), isTrue);
    expect(ownerAdmin.can(Capability.manageVehicles), isTrue);
    expect(driver.can(Capability.manageDrivers), isFalse);
    expect(driver.can(Capability.manageVehicles), isFalse);

    // Money stays with the admins, never the driver device.
    expect(ownerAdmin.can(Capability.approveTrips), isTrue);
    expect(driver.can(Capability.approveTrips), isFalse);
    expect(driver.can(Capability.payDriver), isFalse);
    expect(superAdmin.can(Capability.changeRole), isTrue);
    expect(ownerAdmin.can(Capability.changeRole), isFalse);
  });
}
