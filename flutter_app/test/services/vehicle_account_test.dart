import 'package:flutter_test/flutter_test.dart';
import 'package:fleet_system/domain/enums.dart';
import 'package:fleet_system/services/finance/vehicle_account.dart';

void main() {
  test('net = revenue - commission - fuel - maintenance - tolls - other', () {
    const summary = VehicleAccountSummary(
      revenueMinor: 1000000,
      commissionMinor: 200000,
      fuelMinor: 150000,
      maintenanceMinor: 50000,
      tollCardsMinor: 25000,
      otherExpensesMinor: 15000,
    );

    expect(summary.totalCostsMinor, 440000);
    expect(summary.netOwnerMinor, 560000);
  });

  test('a loss comes out negative instead of being clamped', () {
    const summary = VehicleAccountSummary(
      revenueMinor: 100000,
      commissionMinor: 20000,
      fuelMinor: 90000,
      maintenanceMinor: 0,
      tollCardsMinor: 0,
      otherExpensesMinor: 5000,
    );

    expect(summary.netOwnerMinor, -15000);
  });

  test('only approved spending counts against the owner', () {
    expect(countsInOwnerAccount(ApprovalStatus.approved), isTrue);
    expect(countsInOwnerAccount(ApprovalStatus.pending), isFalse);
    expect(countsInOwnerAccount(ApprovalStatus.rejected), isFalse);
  });
}
