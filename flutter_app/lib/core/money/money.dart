import 'package:intl/intl.dart';

/// A monetary amount stored as an integer number of minor units (piastres,
/// cents). No binary floating point is used for storage, arithmetic or parsing.
class Money implements Comparable<Money> {
  const Money(this.minorUnits, this.currency);

  final int minorUnits;
  final String currency;

  static const int minorUnitsPerMajor = 100;

  factory Money.zero([String currency = 'EGP']) => Money(0, currency);

  factory Money.fromMajor(int major, {String currency = 'EGP', int minor = 0}) {
    if (minor < 0 || minor >= minorUnitsPerMajor) {
      throw ArgumentError('minor must be between 0 and 99');
    }
    final units = major * minorUnitsPerMajor + minor;
    return Money(major < 0 ? -units : units, currency);
  }

  /// Parses a user-typed amount such as `1250`, `1250.5`, `1,250.50` or
  /// `-40.00`. Accepts the Arabic decimal separator. Never goes through double.
  factory Money.parse(String input, {String currency = 'EGP'}) {
    var text = input
        .trim()
        .replaceAll(',', '')
        .replaceAll('\u066B', '.')
        .replaceAll(' ', '');
    if (text.isEmpty) throw const FormatException('empty amount');
    final negative = text.startsWith('-');
    if (negative) text = text.substring(1);
    final parts = text.split('.');
    if (parts.length > 2) throw const FormatException('invalid amount');
    final whole = parts.first.isEmpty ? '0' : parts.first;
    var fraction = parts.length == 2 ? parts[1] : '';
    if (fraction.length > 2) throw const FormatException('too many decimals');
    fraction = fraction.padRight(2, '0');
    if (!RegExp(r'^\d+$').hasMatch(whole) ||
        !RegExp(r'^\d{2}$').hasMatch(fraction)) {
      throw const FormatException('invalid amount');
    }
    final units = int.parse(whole) * minorUnitsPerMajor + int.parse(fraction);
    return Money(negative ? -units : units, currency);
  }

  bool get isZero => minorUnits == 0;
  bool get isNegative => minorUnits < 0;

  void _checkSameCurrency(Money other) {
    if (other.currency != currency) {
      throw ArgumentError('currency mismatch: $currency vs ${other.currency}');
    }
  }

  Money operator +(Money other) {
    _checkSameCurrency(other);
    return Money(minorUnits + other.minorUnits, currency);
  }

  Money operator -(Money other) {
    _checkSameCurrency(other);
    return Money(minorUnits - other.minorUnits, currency);
  }

  Money operator -() => Money(-minorUnits, currency);

  Money multiply(int factor) => Money(minorUnits * factor, currency);

  /// Applies a rate expressed in basis points (1% == 100 bp), rounding half up
  /// away from zero, using integer arithmetic only.
  Money applyBasisPoints(int basisPoints) {
    final product = minorUnits * basisPoints;
    final rounded = _divideRoundHalfAwayFromZero(product, 10000);
    return Money(rounded, currency);
  }

  static int _divideRoundHalfAwayFromZero(int numerator, int denominator) {
    final sign = numerator < 0 ? -1 : 1;
    final abs = numerator.abs();
    final quotient = abs ~/ denominator;
    final remainder = abs % denominator;
    final rounded = remainder * 2 >= denominator ? quotient + 1 : quotient;
    return sign * rounded;
  }

  /// Currency symbols as Arabic readers expect them. Latin digits are kept in
  /// both languages on purpose: they are what receipts and drivers use, and
  /// they cannot be misread.
  static const Map<String, String> arabicSymbols = {
    'EGP': 'ج.م',
    'USD': r'$',
    'EUR': '€',
    'SAR': 'ر.س',
    'AED': 'د.إ',
    'KWD': 'د.ك',
  };

  /// Display string with two decimals and thousands separators. Uses integer
  /// arithmetic for the value; grouping and the currency symbol only affect
  /// presentation.
  String format({String locale = 'en', bool withSymbol = false}) {
    final negative = minorUnits < 0;
    final abs = minorUnits.abs();
    final major = abs ~/ minorUnitsPerMajor;
    final minor = abs % minorUnitsPerMajor;
    // Latin digits and separators in every language, so an amount reads the
    // same on a driver's phone and on the owner's.
    final grouped = NumberFormat.decimalPattern('en').format(major);
    final text = '$grouped.${minor.toString().padLeft(2, '0')}';
    final signed = negative ? '-$text' : text;
    if (!withSymbol) return signed;
    final arabic = locale.toLowerCase().startsWith('ar');
    final symbol = arabic ? (arabicSymbols[currency] ?? currency) : currency;
    return '$signed $symbol';
  }

  String toStorageString() => '$minorUnits';

  static Money fromStorageString(String value, {String currency = 'EGP'}) =>
      Money(int.parse(value), currency);

  Map<String, Object?> toJson() => {
    'amountMinor': minorUnits,
    'currency': currency,
  };

  static Money fromJson(Map<String, Object?> json) =>
      Money(json['amountMinor']! as int, json['currency']! as String);

  @override
  int compareTo(Money other) {
    _checkSameCurrency(other);
    return minorUnits.compareTo(other.minorUnits);
  }

  @override
  bool operator ==(Object other) =>
      other is Money &&
      other.minorUnits == minorUnits &&
      other.currency == currency;

  @override
  int get hashCode => Object.hash(minorUnits, currency);

  @override
  String toString() => '${format()} $currency';
}
