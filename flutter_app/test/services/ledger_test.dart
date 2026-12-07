import 'package:fleet_system/core/money/money.dart';
import 'package:fleet_system/domain/enums.dart';
import 'package:fleet_system/services/commission_service.dart';
import 'package:fleet_system/services/ledger_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('LedgerService', () {
    test('credits commissions and debits payments', () {
      expect(
        LedgerService.signedAmountMinor(
          type: FinancialTransactionType.commission,
          amountMinor: 5000,
        ),
        5000,
      );
      expect(
        LedgerService.signedAmountMinor(
          type: FinancialTransactionType.payment,
          amountMinor: 5000,
        ),
        -5000,
      );
      expect(
        LedgerService.signedAmountMinor(
          type: FinancialTransactionType.advance,
          amountMinor: 1000,
        ),
        -1000,
      );
    });

    test('a reversal mirrors the original sign', () {
      expect(
        LedgerService.signedAmountMinor(
          type: FinancialTransactionType.reversal,
          amountMinor: 1,
          reversedAmountMinor: 700,
        ),
        -700,
      );
      expect(
        LedgerService.signedAmountMinor(
          type: FinancialTransactionType.reversal,
          amountMinor: 1,
          reversedAmountMinor: -700,
        ),
        700,
      );
    });

    test('rejects zero or negative entries', () {
      expect(
        () => LedgerService.signedAmountMinor(
          type: FinancialTransactionType.bonus,
          amountMinor: 0,
        ),
        throwsArgumentError,
      );
    });
  });

  group('CommissionCalculator', () {
    final rule = CommissionRuleInput(
      id: 'r1',
      name: '10%',
      type: CommissionRuleType.percentage,
      value: 1000,
      currency: 'EGP',
      effectiveFrom: DateTime.utc(2026, 1, 1),
    );

    test('computes a percentage of the trip price', () {
      final result = CommissionCalculator.compute(
        rule: rule,
        tripPrice: const Money(100000, 'EGP'),
        driverId: 'd1',
        vehicleId: 'v1',
        tripDate: DateTime.utc(2026, 2, 1),
      );
      expect(result!.amount.minorUnits, 10000);
    });

    test('prefers the most specific rule', () {
      final driverRule = CommissionRuleInput(
        id: 'r2',
        name: 'driver 15%',
        type: CommissionRuleType.percentage,
        value: 1500,
        currency: 'EGP',
        effectiveFrom: DateTime.utc(2026, 1, 1),
        driverId: 'd1',
      );
      final resolved = CommissionCalculator.resolveRule(
        rules: [rule, driverRule],
        driverId: 'd1',
        vehicleId: 'v1',
        tripDate: DateTime.utc(2026, 2, 1),
        currency: 'EGP',
      );
      expect(resolved!.id, 'r2');
    });

    test('ignores rules outside their effective window', () {
      final resolved = CommissionCalculator.resolveRule(
        rules: [rule],
        driverId: 'd1',
        vehicleId: 'v1',
        tripDate: DateTime.utc(2025, 12, 31),
        currency: 'EGP',
      );
      expect(resolved, isNull);
    });
  });
}
