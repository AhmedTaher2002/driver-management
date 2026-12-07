import 'dart:convert';

import 'package:drift/drift.dart';

import '../../app/permissions.dart';
import '../../core/money/money.dart';
import '../../database/app_database.dart';
import '../../domain/enums.dart';
import '../../services/ledger_service.dart';
import 'base.dart';

class FinanceRepository extends RepositoryBase {
  FinanceRepository({
    required super.db,
    required super.clock,
    super.deviceId,
    super.guard,
  });

  Stream<List<FinancialTransaction>> watchTransactions(String driverId) =>
      (db.select(db.financialTransactions)
            ..where((t) => t.driverId.equals(driverId))
            ..orderBy([
              (t) => OrderingTerm(
                expression: t.createdAt,
                mode: OrderingMode.desc,
              ),
            ]))
          .watch();

  Stream<DriverFinancialAccount?> watchAccount(String driverId) => (db.select(
    db.driverFinancialAccounts,
  )..where((t) => t.driverId.equals(driverId))).watchSingleOrNull();

  Future<FinancialTransaction?> findTransaction(String id) => (db.select(
    db.financialTransactions,
  )..where((t) => t.id.equals(id))).getSingleOrNull();

  /// Appends one ledger entry. There is deliberately no update or delete API:
  /// corrections are reversal rows that reference the original.
  Future<FinancialTransaction> append({
    required String driverId,
    required FinancialTransactionType type,
    required Money amount,
    String? relatedTripId,
    String? reversesTransactionId,
    String? description,
    DateTime? transactionDate,
    ApprovalStatus status = ApprovalStatus.approved,
  }) async {
    requireCapability(Capability.manageLedger);
    if (type == FinancialTransactionType.reversal &&
        reversesTransactionId == null) {
      throw ArgumentError(
        'a reversal must reference the transaction it reverses',
      );
    }
    final id = newId();
    final now = nowMs();
    late int signed;
    await db.transaction(() async {
      int? reversedAmount;
      if (reversesTransactionId != null) {
        final original = await findTransaction(reversesTransactionId);
        if (original == null)
          throw StateError('transaction to reverse was not found');
        if (original.reversesTransactionId != null) {
          throw StateError('a reversal entry cannot itself be reversed');
        }
        reversedAmount = original.amountMinor;
        if (original.currency != amount.currency) {
          throw ArgumentError('currency mismatch with the reversed entry');
        }
      }
      signed = LedgerService.signedAmountMinor(
        type: type,
        amountMinor: amount.minorUnits,
        reversedAmountMinor: reversedAmount,
      );
      await db
          .into(db.financialTransactions)
          .insert(
            FinancialTransactionsCompanion.insert(
              id: id,
              driverId: driverId,
              transactionType: type,
              amountMinor: signed,
              currency: Value(amount.currency),
              relatedTripId: Value(relatedTripId),
              reversesTransactionId: Value(reversesTransactionId),
              description: Value(description),
              transactionDate: (transactionDate ?? clock.nowLocal())
                  .toUtc()
                  .millisecondsSinceEpoch,
              createdByDeviceId: Value(deviceId),
              approvalStatus: status,
              createdAt: now,
            ),
          );
      await _refreshAccount(driverId, amount.currency);
      final created = await findTransaction(id);
      await audit(
        action: type == FinancialTransactionType.reversal
            ? AuditAction.reverse
            : AuditAction.create,
        entityType: 'financialTransaction',
        entityId: id,
        afterJson: jsonEncode(created?.toJson()),
      );
      await enqueueSync(
        entityType: 'financialTransaction',
        entityId: id,
        operationType: SyncOperationType.create,
        payload: created?.toJson() ?? {'id': id},
      );
    });
    return (await findTransaction(id))!;
  }

  Future<void> _refreshAccount(String driverId, String currency) async {
    final rows = await (db.select(
      db.financialTransactions,
    )..where((t) => t.driverId.equals(driverId))).get();
    var confirmed = 0;
    var pending = 0;
    for (final row in rows) {
      if (row.approvalStatus == ApprovalStatus.approved) {
        confirmed += row.amountMinor;
      } else if (row.approvalStatus == ApprovalStatus.pending) {
        pending += row.amountMinor;
      }
    }
    await db
        .into(db.driverFinancialAccounts)
        .insertOnConflictUpdate(
          DriverFinancialAccountsCompanion.insert(
            driverId: driverId,
            currency: Value(currency),
            confirmedBalanceMinor: Value(confirmed),
            pendingDeltaMinor: Value(pending),
            updatedAt: nowMs(),
          ),
        );
  }
}
