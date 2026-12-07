import 'package:flutter_test/flutter_test.dart';
import 'package:fleet_system/database/app_database.dart';
import 'package:fleet_system/domain/enums.dart';
import 'package:fleet_system/services/finance/settlement.dart';

Trip trip({
  required String id,
  required String vehicleId,
  String? driverId,
  required int priceMinor,
  required int commissionMinor,
  required DateTime start,
  TripStatus status = TripStatus.approved,
}) => Trip(
  id: id,
  tripNumber: id,
  driverId: driverId,
  vehicleId: vehicleId,
  tripSource: TripSource.driverManual,
  startTime: start.toUtc().millisecondsSinceEpoch,
  tripDate: start.toUtc().millisecondsSinceEpoch,
  distanceMeters: 0,
  tripPriceMinor: priceMinor,
  currency: 'EGP',
  commissionAmountMinor: commissionMinor,
  status: status,
  hasDetectionUncertainty: false,
  createdAt: 0,
  updatedAt: 0,
  version: 1,
);

Expense expense({
  required String id,
  String? vehicleId,
  required int amountMinor,
  required ExpenseCategory category,
  required DateTime date,
  ApprovalStatus status = ApprovalStatus.approved,
}) => Expense(
  id: id,
  vehicleId: vehicleId,
  category: category,
  amountMinor: amountMinor,
  currency: 'EGP',
  expenseDate: date.toUtc().millisecondsSinceEpoch,
  approvalStatus: status,
  createdAt: 0,
  updatedAt: 0,
  version: 1,
);

void main() {
  final from = DateTime.utc(2026, 12, 1);
  final to = DateTime.utc(2026, 12, 31, 23, 59);

  test('vehicle net, driver net and owner net follow the agreed formula', () {
    final report = buildSettlement(
      from: from,
      to: to,
      trips: [
        trip(
          id: 't1',
          vehicleId: 'v1',
          driverId: 'd1',
          priceMinor: 100000,
          commissionMinor: 20000,
          start: DateTime.utc(2026, 12, 5),
        ),
        trip(
          id: 't2',
          vehicleId: 'v1',
          driverId: 'd1',
          priceMinor: 50000,
          commissionMinor: 10000,
          start: DateTime.utc(2026, 12, 6),
        ),
      ],
      fuel: const [],
      maintenance: const [],
      expenses: [
        expense(
          id: 'e1',
          vehicleId: 'v1',
          amountMinor: 15000,
          category: ExpenseCategory.maintenance,
          date: DateTime.utc(2026, 12, 7),
        ),
      ],
    );

    final vehicle = report.vehicles.single;
    expect(vehicle.revenueMinor, 150000);
    expect(vehicle.expensesMinor, 15000);
    expect(vehicle.vehicleNetMinor, 135000);
    expect(vehicle.ownerNetMinor, 105000);
    expect(report.driversNetMinor, 30000);
    expect(report.ownerNetMinor, 105000);
  });

  test('pending and rejected expenses, and unapproved trips, are left out', () {
    final report = buildSettlement(
      from: from,
      to: to,
      trips: [
        trip(
          id: 't1',
          vehicleId: 'v1',
          driverId: 'd1',
          priceMinor: 100000,
          commissionMinor: 20000,
          start: DateTime.utc(2026, 12, 5),
        ),
        trip(
          id: 't2',
          vehicleId: 'v1',
          driverId: 'd1',
          priceMinor: 900000,
          commissionMinor: 180000,
          start: DateTime.utc(2026, 12, 6),
          status: TripStatus.pendingReview,
        ),
      ],
      fuel: const [],
      maintenance: const [],
      expenses: [
        expense(
          id: 'pending',
          vehicleId: 'v1',
          amountMinor: 40000,
          category: ExpenseCategory.fuel,
          date: DateTime.utc(2026, 12, 7),
          status: ApprovalStatus.pending,
        ),
        expense(
          id: 'rejected',
          vehicleId: 'v1',
          amountMinor: 30000,
          category: ExpenseCategory.tolls,
          date: DateTime.utc(2026, 12, 8),
          status: ApprovalStatus.rejected,
        ),
      ],
    );

    expect(report.revenueMinor, 100000);
    expect(report.expensesMinor, 0);
    expect(report.ownerNetMinor, 80000);
  });

  test('records outside the period are ignored', () {
    final report = buildSettlement(
      from: from,
      to: to,
      trips: [
        trip(
          id: 'nov',
          vehicleId: 'v1',
          driverId: 'd1',
          priceMinor: 70000,
          commissionMinor: 14000,
          start: DateTime.utc(2026, 11, 30),
        ),
        trip(
          id: 'dec',
          vehicleId: 'v1',
          driverId: 'd1',
          priceMinor: 10000,
          commissionMinor: 2000,
          start: DateTime.utc(2026, 12, 2),
        ),
      ],
      fuel: const [],
      maintenance: const [],
      expenses: const [],
    );

    expect(report.revenueMinor, 10000);
    expect(report.drivers.single.tripCount, 1);
  });
}
