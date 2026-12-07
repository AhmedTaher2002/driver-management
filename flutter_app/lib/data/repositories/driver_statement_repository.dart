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
    required this.transactions,
    required this.balanceMinor,
  });

  final String driverId;
  final DateTime from;
  final DateTime to;

  /// Approved trips in the period, settled or not.
  final List<Trip> trips;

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

  int _sum(FinancialTransactionType type) => transactions
      .where(
        (entry) =>
            entry.transactionType == type &&
            entry.approvalStatus != ApprovalStatus.rejected,
      )
      .fold<int>(0, (sum, entry) => sum + entry.amountMinor.abs());

  int get paymentsMinor => _sum(FinancialTransactionType.payment);
  int get advancesMinor => _sum(FinancialTransactionType.advance);
  int get deductionsMinor => _sum(FinancialTransactionType.deduction);
  int get bonusesMinor => _sum(FinancialTransactionType.bonus);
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
    String currency = 'EGP',
  }) async {
    final account = await ledger.watchAccount(driverId).first;
    return DriverStatement(
      driverId: driverId,
      from: from,
      to: to,
      trips: await _tripsIn(driverId, from, to),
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
