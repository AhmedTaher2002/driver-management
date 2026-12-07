import '../domain/enums.dart';

/// Things that belong to the fleet owner.
///
/// A driver device may record what happened on the road: trips, fill-ups,
/// expenses, tolls. It may not price, approve, settle or pay. The rule is
/// enforced where the money is written, not only by hiding screens.
enum Capability {
  manageOwners,
  manageDrivers,
  manageVehicles,
  approveTrips,
  approveExpenses,
  manageLedger,
  payDriver,
  setCommission,
  viewFinancialReports,
  manageBackup,
  changeRole,
  recordRoadEntries,
}

/// The permission set of each role. Menus, routes and the service layer all
/// read this map, so a page cannot exist for a role that lacks its capability.
const Map<AppRole, Set<Capability>> roleCapabilities = {
  AppRole.superAdmin: {
    Capability.manageOwners,
    Capability.manageDrivers,
    Capability.manageVehicles,
    Capability.approveTrips,
    Capability.approveExpenses,
    Capability.manageLedger,
    Capability.payDriver,
    Capability.setCommission,
    Capability.viewFinancialReports,
    Capability.manageBackup,
    Capability.changeRole,
    Capability.recordRoadEntries,
  },
  AppRole.admin: {
    Capability.manageDrivers,
    Capability.manageVehicles,
    Capability.approveTrips,
    Capability.approveExpenses,
    Capability.manageLedger,
    Capability.payDriver,
    Capability.setCommission,
    Capability.viewFinancialReports,
    Capability.manageBackup,
  },
  AppRole.driver: {Capability.recordRoadEntries},
};

class PermissionDeniedException implements Exception {
  const PermissionDeniedException(this.capability, this.role);

  final Capability capability;
  final AppRole role;

  String get message => '${role.name} may not ${capability.name}';

  @override
  String toString() => 'PermissionDeniedException: $message';
}

/// Who is using this device and what that allows.
///
/// The role is read through a callback so a device that switches role in the
/// setup screen is enforced immediately, without rebuilding the services.
class RoleGuard {
  RoleGuard(this._role);

  factory RoleGuard.fixed(AppRole role) => RoleGuard(() => role);

  final AppRole Function() _role;

  AppRole get role => _role();

  bool get isAdmin => role == AppRole.admin || role == AppRole.superAdmin;

  bool get isSuperAdmin => role == AppRole.superAdmin;

  /// Every capability is checked against the role's permission set.
  bool can(Capability capability) =>
      roleCapabilities[role]?.contains(capability) ?? false;

  void require(Capability capability) {
    if (!can(capability)) {
      throw PermissionDeniedException(capability, role);
    }
  }
}
