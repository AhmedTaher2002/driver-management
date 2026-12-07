import 'package:drift/drift.dart';

import '../../app/permissions.dart';
import '../../core/money/money.dart';
import '../../database/app_database.dart';
import '../../domain/enums.dart';
import 'base.dart';
import 'finance_repository.dart';

/// Nothing is owed for the chosen period.
class NothingToPayException implements Exception {
  const NothingToPayException();

  @override
  String toString() => 'NothingToPayException: no unsettled commission';
}

/// The trips in the period changed while the payment was being recorded, so the
/// payment would pay something twice. Nothing is written.
class AlreadySettledException implements Exception {
  const AlreadySettledException();

  @override
  String toString() => 'AlreadySettledException: trips were already settled';
}

/// A driver's statement for a period.
class DriverStatement {
  const DriverStatement({
    required this.driverId,
    required this.from,
    required this.to,
    required this.trips,
    required this.expenses,
    required this.transactions,
    required this.balanceMinor,
    this.vehicleId,
  });

  final String driverId;

  /// When set, the statement covers only this car's trips and expenses.
  final String? vehicleId;

  final DateTime from;
  final DateTime to;

  /// Approved trips in the period, settled or not.
  final List<Trip> trips;

  /// Expenses the driver recorded in the period, approved or still pending.
  final List<Expense> expenses;

  /// Ledger entries in the period.
  final List<FinancialTransaction> transactions;

  /// Cached ledger balance for the driver.
  final int balanceMinor;

  int get commissionMinor => trips.fold<int>(
    0,
    (sum, trip) => sum + (trip.commissionAmountMinor ?? 0),
  );

  /// Commission of the trips in this period that have not been paid yet.
  int get dueMinor => trips
      .where((trip) => trip.settledAt == null)
      .fold<int>(0, (sum, trip) => sum + (trip.commissionAmountMinor ?? 0));

  int get settledMinor => commissionMinor - dueMinor;

  int _sum(FinancialTransactionType type) => _sumOf(transactions, type);

  int get paymentsMinor => _sum(FinancialTransactionType.payment);
  int get advancesMinor => _sum(FinancialTransactionType.advance);
  int get deductionsMinor => _sum(FinancialTransactionType.deduction);
  int get bonusesMinor => _sum(FinancialTransactionType.bonus);

  /// What the driver paid out of his own pocket in the period and the owner
  /// approved, so the owner owes it back to him.
  int get expensesApprovedMinor => _approvedExpenses(expenses);

  /// Expenses still waiting for approval. Shown, but left out of the net.
  int get expensesPendingMinor => expenses
      .where((expense) => expense.approvalStatus == ApprovalStatus.pending)
      .fold<int>(0, (sum, expense) => sum + expense.amountMinor);

  /// Total price of the period's trips, before commission.
  int get tripsTotalMinor =>
      trips.fold<int>(0, (sum, trip) => sum + trip.tripPriceMinor);

  /// What the period leaves for the driver.
  ///
  /// Positive: the owner owes the driver. Negative: the driver owes the owner.
  ///
  /// Commission is read from the trips themselves, not from the ledger: the
  /// commission entry is dated when the trip was approved, so a trip driven in
  /// this period but approved later would fall outside it. Commission entries
  /// are therefore left out of every ledger sum here to avoid counting twice.
  int get netMinor =>
      commissionMinor +
      bonusesMinor +
      expensesApprovedMinor -
      advancesMinor -
      deductionsMinor -
      paymentsMinor;

  /// The period grouped by local calendar day, oldest day first.
  List<StatementDay> get days {
    final byDay = <DateTime, StatementDay>{};
    StatementDay dayOf(DateTime value) {
      final local = value.toLocal();
      final key = DateTime(local.year, local.month, local.day);
      return byDay.putIfAbsent(key, () => StatementDay(date: key));
    }

    for (final trip in trips) {
      dayOf(
        DateTime.fromMillisecondsSinceEpoch(trip.startTime, isUtc: true),
      ).trips.add(trip);
    }
    for (final expense in expenses) {
      dayOf(
        DateTime.fromMillisecondsSinceEpoch(expense.expenseDate, isUtc: true),
      ).expenses.add(expense);
    }
    for (final entry in transactions) {
      if (entry.transactionType == FinancialTransactionType.commission) {
        continue;
      }
      dayOf(
        DateTime.fromMillisecondsSinceEpoch(
          entry.transactionDate,
          isUtc: true,
        ),
      ).entries.add(entry);
    }
    final list = byDay.values.toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    return list;
  }
}

int _sumOf(Iterable<FinancialTransaction> rows, FinancialTransactionType type) =>
    rows
        .where(
          (entry) =>
              entry.transactionType == type &&
              entry.approvalStatus != ApprovalStatus.rejected,
        )
        .fold<int>(0, (sum, entry) => sum + entry.amountMinor.abs());

int _approvedExpenses(Iterable<Expense> rows) => rows
    .where((expense) => expense.approvalStatus == ApprovalStatus.approved)
    .fold<int>(0, (sum, expense) => sum + expense.amountMinor);

/// One day of a driver's statement.
class StatementDay {
  StatementDay({required this.date});

  /// Local midnight of the day.
  final DateTime date;
  final List<Trip> trips = [];
  final List<Expense> expenses = [];

  /// Ledger entries of the day, commission rows excluded (see [DriverStatement.netMinor]).
  final List<FinancialTransaction> entries = [];

  int get tripsTotalMinor =>
      trips.fold<int>(0, (sum, trip) => sum + trip.tripPriceMinor);

  int get commissionMinor => trips.fold<int>(
    0,
    (sum, trip) => sum + (trip.commissionAmountMinor ?? 0),
  );

  int get expensesApprovedMinor => _approvedExpenses(expenses);

  int get expensesPendingMinor => expenses
      .where((expense) => expense.approvalStatus == ApprovalStatus.pending)
      .fold<int>(0, (sum, expense) => sum + expense.amountMinor);

  int get paymentsMinor => _sumOf(entries, FinancialTransactionType.payment);
  int get advancesMinor => _sumOf(entries, FinancialTransactionType.advance);
  int get deductionsMinor =>
      _sumOf(entries, FinancialTransactionType.deduction);
  int get bonusesMinor => _sumOf(entries, FinancialTransactionType.bonus);

  /// Positive: the owner owes the driver for this day.
  int get netMinor =>
      commissionMinor +
      bonusesMinor +
      expensesApprovedMinor -
      advancesMinor -
      deductionsMinor -
      paymentsMinor;
}

/// Statements and payouts for one driver.
///
/// Paying settles every unpaid approved trip in the period and links each trip
/// to the payment, so the next settlement cannot pay the same trip again.
class DriverStatementRepository extends RepositoryBase {
  DriverStatementRepository({
    required super.db,
    required super.clock,
    super.deviceId,
    super.guard,
  }) : ledger = FinanceRepository(
         db: db,
         clock: clock,
         deviceId: deviceId,
         guard: guard,
       );

  final FinanceRepository ledger;

  Future<List<Trip>> _tripsIn(
    String driverId,
    DateTime from,
    DateTime to, {
    bool onlyUnsettled = false,
    String? vehicleId,
  }) {
    final query = db.select(db.trips)
      ..where(
        (t) =>
            t.driverId.equals(driverId) &
            t.status.equalsValue(TripStatus.approved) &
            t.startTime.isBiggerOrEqualValue(
              from.toUtc().millisecondsSinceEpoch,
            ) &
            t.startTime.isSmallerOrEqualValue(
              to.toUtc().millisecondsSinceEpoch,
            ),
      )
      ..orderBy([(t) => OrderingTerm(expression: t.startTime)]);
    if (onlyUnsettled) {
      query.where((t) => t.settledAt.isNull());
    }
    if (vehicleId != null) {
      query.where((t) => t.vehicleId.equals(vehicleId));
    }
    return query.get();
  }

  Future<List<Expense>> _expensesIn(
    String driverId,
    DateTime from,
    DateTime to, {
    String? vehicleId,
  }) {
    final query = db.select(db.expenses)
      ..where(
        (t) =>
            t.driverId.equals(driverId) &
            t.expenseDate.isBiggerOrEqualValue(
              from.toUtc().millisecondsSinceEpoch,
            ) &
            t.expenseDate.isSmallerOrEqualValue(
              to.toUtc().millisecondsSinceEpoch,
            ),
      )
      ..orderBy([(t) => OrderingTerm(expression: t.expenseDate)]);
    if (vehicleId != null) {
      query.where((t) => t.vehicleId.equals(vehicleId));
    }
    return query.get();
  }

  Future<List<FinancialTransaction>> _entriesIn(
    String driverId,
    DateTime from,
    DateTime to,
  ) =>
      (db.select(db.financialTransactions)
            ..where(
              (t) =>
                  t.driverId.equals(driverId) &
                  t.transactionDate.isBiggerOrEqualValue(
                    from.toUtc().millisecondsSinceEpoch,
                  ) &
                  t.transactionDate.isSmallerOrEqualValue(
                    to.toUtc().millisecondsSinceEpoch,
                  ),
            )
            ..orderBy([(t) => OrderingTerm(expression: t.transactionDate)]))
          .get();

  Future<DriverStatement> statement({
    required String driverId,
    required DateTime from,
    required DateTime to,
    String? vehicleId,
    String currency = 'EGP',
  }) async {
    final account = await ledger.watchAccount(driverId).first;
    return DriverStatement(
      driverId: driverId,
      vehicleId: vehicleId,
      from: from,
      to: to,
      trips: await _tripsIn(driverId, from, to, vehicleId: vehicleId),
      expenses: await _expensesIn(driverId, from, to, vehicleId: vehicleId),
      transactions: await _entriesIn(driverId, from, to),
      balanceMinor: account?.confirmedBalanceMinor ?? 0,
    );
  }

  /// Pays the unpaid commission of the period in one ledger payment.
  ///
  /// The trips are re-read inside the transaction, so a trip that was paid by
  /// another settlement in the meantime stops the payment instead of being paid
  /// twice.
  Future<FinancialTransaction> payDue({
    required String driverId,
    required DateTime from,
    required DateTime to,
    String currency = 'EGP',
  }) async {
    requireCapability(Capability.payDriver);
    late FinancialTransaction payment;
    await db.transaction(() async {
      final trips = await _tripsIn(driverId, from, to, onlyUnsettled: true);
      final due = trips.fold<int>(
        0,
        (sum, trip) => sum + (trip.commissionAmountMinor ?? 0),
      );
      if (due <= 0 || trips.isEmpty) throw const NothingToPayException();
      if (trips.any((trip) => trip.settledAt != null)) {
        throw const AlreadySettledException();
      }
      payment = await ledger.append(
        driverId: driverId,
        type: FinancialTransactionType.payment,
        amount: Money(due, currency),
        description:
            'Driver settlement ${from.toIso8601String().substring(0, 10)}'
            '..${to.toIso8601String().substring(0, 10)}',
        transactionDate: to,
      );
      final now = nowMs();
      for (final trip in trips) {
        final updated = trip.copyWith(
          settledAt: Value(now),
          settlementTransactionId: Value(payment.id),
          updatedAt: now,
          version: trip.version + 1,
        );
        await db.update(db.trips).replace(updated);
        await audit(
          action: AuditAction.update,
          entityType: 'trip',
          entityId: trip.id,
          afterJson: '{"settledBy":"${payment.id}"}',
        );
        await enqueueSync(
          entityType: 'trip',
          entityId: trip.id,
          operationType: SyncOperationType.statusChange,
          payload: updated.toJson(),
        );
      }
    });
    return payment;
  }
}
