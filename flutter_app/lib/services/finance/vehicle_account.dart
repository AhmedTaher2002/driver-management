import '../../domain/enums.dart';

/// The owner's account for one vehicle, in minor units.
///
/// The formula is fixed: net = transport revenue - driver commission - (fuel +
/// maintenance + toll cards + other expenses). It lives in one place so a change
/// to it cannot drift between screens.
class VehicleAccountSummary {
  const VehicleAccountSummary({
    required this.revenueMinor,
    required this.commissionMinor,
    required this.fuelMinor,
    required this.maintenanceMinor,
    required this.tollCardsMinor,
    required this.otherExpensesMinor,
  });

  final int revenueMinor;
  final int commissionMinor;
  final int fuelMinor;
  final int maintenanceMinor;
  final int tollCardsMinor;
  final int otherExpensesMinor;

  /// Everything the owner pays out, commission included.
  int get totalCostsMinor =>
      commissionMinor +
      fuelMinor +
      maintenanceMinor +
      tollCardsMinor +
      otherExpensesMinor;

  /// What is left for the owner of the vehicle.
  int get netOwnerMinor => revenueMinor - totalCostsMinor;
}

/// Only approved spending counts against the owner's account. A pending expense
/// is the driver's claim, not a settled cost, and a rejected one never was.
bool countsInOwnerAccount(ApprovalStatus status) =>
    status == ApprovalStatus.approved;
