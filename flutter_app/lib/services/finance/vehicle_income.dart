import '../../database/app_database.dart';
import '../../domain/enums.dart';

/// الشهور الميلادية بالعربي، من يناير لديسمبر.
const List<String> arabicMonths = [
  'يناير',
  'فبراير',
  'مارس',
  'أبريل',
  'مايو',
  'يونيو',
  'يوليو',
  'أغسطس',
  'سبتمبر',
  'أكتوبر',
  'نوفمبر',
  'ديسمبر',
];

/// «ديسمبر 2026»: الشهر زي ما الواجهة العربية بتكتبه، مش `2026-12`.
String monthLabel(DateTime month) =>
    '${arabicMonths[month.month - 1]} ${month.year}';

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
    this.trips = const [],
    this.expenses = const [],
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

  /// The month's approved trips, oldest first, so the screen can list them.
  final List<Trip> trips;

  /// Every expense charged to the car in the month, approved or not, so the
  /// screen can list what is still waiting.
  final List<Expense> expenses;

  /// What the car left for its owner: revenue − expenses − commissions.
  int get netMinor => revenueMinor - expensesMinor - commissionMinor;

  /// How many expenses are still waiting for approval.
  int get pendingExpenseCount => expenses
      .where((expense) => expense.approvalStatus == ApprovalStatus.pending)
      .length;

  /// The drivers whose trips made this month's revenue.
  int get driverCount =>
      trips.map((trip) => trip.driverId).whereType<String>().toSet().length;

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
        .toList()
      ..sort((a, b) => a.startTime.compareTo(b.startTime));
    final monthExpenses = expenses
        .where(
          (expense) =>
              expense.vehicleId == vehicleId && inMonth(expense.expenseDate),
        )
        .toList()
      ..sort((a, b) => a.expenseDate.compareTo(b.expenseDate));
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
      trips: monthTrips,
      expenses: monthExpenses,
    );
  }
}
