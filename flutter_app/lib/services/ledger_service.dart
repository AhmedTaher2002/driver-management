import '../core/money/money.dart';
import '../domain/enums.dart';

/// Pure rules for the append-only driver ledger.
class LedgerService {
  const LedgerService._();

  static bool isCredit(FinancialTransactionType type) {
    switch (type) {
      case FinancialTransactionType.commission:
      case FinancialTransactionType.bonus:
      case FinancialTransactionType.adjustment:
      case FinancialTransactionType.reversal:
        return true;
      case FinancialTransactionType.payment:
      case FinancialTransactionType.advance:
      case FinancialTransactionType.deduction:
        return false;
    }
  }

  /// Signed minor units for a new entry. Debits are stored negative so a
  /// balance is a plain sum over the ledger.
  static int signedAmountMinor({
    required FinancialTransactionType type,
    required int amountMinor,
    int? reversedAmountMinor,
  }) {
    if (amountMinor <= 0) {
      throw ArgumentError.value(amountMinor, 'amountMinor', 'must be positive');
    }
    if (type == FinancialTransactionType.reversal) {
      if (reversedAmountMinor == null) {
        throw ArgumentError('a reversal needs the original amount');
      }
      return -reversedAmountMinor;
    }
    return isCredit(type) ? amountMinor : -amountMinor;
  }

  static Money balanceOf(
    Iterable<
      ({FinancialTransactionType type, int amountMinor, ApprovalStatus status})
    >
    entries, {
    required String currency,
  }) {
    var total = 0;
    for (final entry in entries) {
      if (entry.status != ApprovalStatus.approved) continue;
      total += entry.amountMinor;
    }
    return Money(total, currency);
  }

  static Money pendingDeltaOf(
    Iterable<
      ({FinancialTransactionType type, int amountMinor, ApprovalStatus status})
    >
    entries, {
    required String currency,
  }) {
    var total = 0;
    for (final entry in entries) {
      if (entry.status != ApprovalStatus.pending) continue;
      total += entry.amountMinor;
    }
    return Money(total, currency);
  }
}
