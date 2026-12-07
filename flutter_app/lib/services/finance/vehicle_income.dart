import '../../database/app_database.dart';
import '../../domain/enums.dart';

/// One car's month: what its approved trips earned, what the car cost, and what
/// the drivers' commission takes out of it.
///
/// Pure arithmetic over rows the caller already loaded, so the screen, the PDF
/// and any future export read the same numbers.
class VehicleIncomeReport {
  const VehicleIncomeReport({
    required this.vehicleId,
    required this.month,
    required this.tripCount,
    required this.revenueMinor,
    required this.commissionMinor,
    required this.expenseCount,
    required this.expensesMinor,
    required this.pendingExpensesMinor,
    required this.currency,
  });

  final String vehicleId;

  /// First day of the month this report covers, in local time.
  final DateTime month;
  final int tripCount;

  /// Total price of the month's approved trips.
  final int revenueMinor;

  /// Commission the month's approved trips earned their drivers.
  final int commissionMinor;
  final int expenseCount;

  /// Approved expenses charged to the car in the month.
  final int expensesMinor;

  /// Expenses still waiting for approval. Shown, but left out of the net.
  final int pendingExpensesMinor;
  final String currency;

  /// What the car left for its owner: revenue − expenses − commissions.
  int get netMinor => revenueMinor - expensesMinor - commissionMinor;

  static VehicleIncomeReport build({
    required String vehicleId,
    required DateTime month,
    required List<Trip> trips,
    required List<Expense> expenses,
    String currency = 'EGP',
  }) {
    final start = DateTime(month.year, month.month);
    final end = DateTime(month.year, month.month + 1);
    bool inMonth(int millis) {
      final local = DateTime.fromMillisecondsSinceEpoch(
        millis,
        isUtc: true,
      ).toLocal();
      return !local.isBefore(start) && local.isBefore(end);
    }

    final monthTrips = trips
        .where(
          (trip) =>
              trip.vehicleId == vehicleId &&
              trip.status == TripStatus.approved &&
              inMonth(trip.startTime),
        )
        .toList();
    final monthExpenses = expenses
        .where(
          (expense) =>
              expense.vehicleId == vehicleId && inMonth(expense.expenseDate),
        )
        .toList();
    final approved = monthExpenses.where(
      (expense) => expense.approvalStatus == ApprovalStatus.approved,
    );
    final pending = monthExpenses.where(
      (expense) => expense.approvalStatus == ApprovalStatus.pending,
    );

    return VehicleIncomeReport(
      vehicleId: vehicleId,
      month: start,
      tripCount: monthTrips.length,
      revenueMinor: monthTrips.fold<int>(
        0,
        (sum, trip) => sum + trip.tripPriceMinor,
      ),
      commissionMinor: monthTrips.fold<int>(
        0,
        (sum, trip) => sum + (trip.commissionAmountMinor ?? 0),
      ),
      expenseCount: approved.length,
      expensesMinor: approved.fold<int>(
        0,
        (sum, expense) => sum + expense.amountMinor,
      ),
      pendingExpensesMinor: pending.fold<int>(
        0,
        (sum, expense) => sum + expense.amountMinor,
      ),
      currency: currency,
    );
  }
}
