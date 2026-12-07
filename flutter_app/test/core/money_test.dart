import 'package:fleet_system/core/money/money.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Money', () {
    test('parses major units without floating point', () {
      expect(Money.parse('1250.50').minorUnits, 125050);
      expect(Money.parse('1,250.5').minorUnits, 125050);
      expect(Money.parse('0.07').minorUnits, 7);
      expect(Money.parse('-40').minorUnits, -4000);
    });

    test('rejects more than two decimals', () {
      expect(() => Money.parse('10.001'), throwsFormatException);
    });

    test('adds and subtracts in minor units', () {
      final a = Money.parse('100.10');
      final b = Money.parse('0.20');
      expect((a + b).minorUnits, 10030);
      expect((a - b).minorUnits, 9990);
    });

    test('applies basis points with half-up rounding', () {
      final price = Money(1005, 'EGP');
      expect(price.applyBasisPoints(1000).minorUnits, 101);
      final price2 = Money(1004, 'EGP');
      expect(price2.applyBasisPoints(1000).minorUnits, 100);
    });

    test('formats with grouping and two decimals', () {
      expect(Money(123456789, 'EGP').format(), '1,234,567.89');
      expect(Money(-5, 'EGP').format(), '-0.05');
    });

    test('formats for Arabic with an Arabic currency symbol', () {
      expect(
        Money(125050, 'EGP').format(locale: 'ar', withSymbol: true),
        '1,250.50 ج.م',
      );
      expect(
        Money(125050, 'USD').format(locale: 'ar', withSymbol: true),
        r'1,250.50 $',
      );
    });

    test('keeps latin digits and the currency code in English', () {
      expect(
        Money(123456789, 'EGP').format(locale: 'en', withSymbol: true),
        '1,234,567.89 EGP',
      );
      expect(Money(5, 'EGP').format(locale: 'ar'), '0.05');
    });

    test('refuses mixed currencies', () {
      expect(() => Money(1, 'EGP') + Money(1, 'USD'), throwsArgumentError);
    });
  });
}
