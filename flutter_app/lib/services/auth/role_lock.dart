import '../../data/repositories/settings_repository.dart';
import '../../domain/enums.dart';
import 'pin_service.dart';

class RoleAlreadyLockedException implements Exception {
  const RoleAlreadyLockedException();

  @override
  String toString() =>
      'RoleAlreadyLockedException: this device already has its role set';
}

/// The fleet admin has not set a PIN yet, so there is nothing to check a role
/// change against.
class AdminPinMissingException implements Exception {
  const AdminPinMissingException();

  @override
  String toString() => 'AdminPinMissingException: no admin PIN on this fleet';
}

class WrongAdminPinException implements Exception {
  const WrongAdminPinException();

  @override
  String toString() => 'WrongAdminPinException: the admin PIN did not match';
}

/// The role is chosen once, on the first run, and then locked to the device.
///
/// Changing it afterwards needs the fleet admin's PIN. Only the hash of that
/// PIN is kept, in the fleet settings, so it travels with the data and an
/// admin can unlock a device that was set up the wrong way round.
class RoleLockService {
  RoleLockService({required this.settings});

  static const String lockedKey = 'app.roleLocked';

  final SettingsRepository settings;

  Future<AppRole?> role() async {
    final stored = await settings.get(SettingsKeys.role);
    if (stored == null || stored.isEmpty) return null;
    for (final role in AppRole.values) {
      if (role.name == stored) return role;
    }
    return null;
  }

  Future<bool> isLocked() async => await settings.get(lockedKey) == 'true';

  /// Locks this device to [role]. Only the first run can do this.
  Future<void> lockTo(AppRole role) async {
    if (await isLocked()) throw const RoleAlreadyLockedException();
    await settings.set(SettingsKeys.role, role.name);
    await settings.set(lockedKey, 'true');
  }

  /// Locks a role that was chosen before the lock existed, so an app update
  /// does not leave the device switchable.
  Future<void> lockExisting(AppRole role) async {
    if (await isLocked()) return;
    await settings.set(SettingsKeys.role, role.name);
    await settings.set(lockedKey, 'true');
  }

  Future<bool> hasAdminPin() async {
    final stored = await settings.get(SettingsKeys.adminPinHash);
    return stored != null && stored.isNotEmpty;
  }

  /// Records the admin PIN as a hash. Called when the admin device sets its
  /// app PIN.
  Future<void> recordAdminPin(String pin) async {
    await settings.set(SettingsKeys.adminPinHash, await PinHash.create(pin));
  }

  Future<bool> verifyAdminPin(String pin) async {
    final stored = await settings.get(SettingsKeys.adminPinHash);
    if (stored == null || stored.isEmpty) {
      throw const AdminPinMissingException();
    }
    return PinHash.verify(pin, stored);
  }

  /// Switches the device role. Needs the admin PIN; throws otherwise.
  Future<void> changeRole({
    required AppRole to,
    required String adminPin,
  }) async {
    if (!await verifyAdminPin(adminPin)) {
      throw const WrongAdminPinException();
    }
    await settings.set(SettingsKeys.role, to.name);
    await settings.set(lockedKey, 'true');
  }
}
