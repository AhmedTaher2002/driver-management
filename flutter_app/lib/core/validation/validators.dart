/// Input validation helpers. Each returns an error message key understood by
/// the localisation layer, or null when the value is valid.
class Validators {
  static String? requiredText(String? value, {int minLength = 1}) {
    if (value == null || value.trim().length < minLength)
      return 'validationRequired';
    return null;
  }

  static String? optionalText(String? value) => null;

  static String? phoneNumber(String? value) {
    if (value == null) return 'validationRequired';
    final digits = value.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length < 8 || digits.length > 15) return 'validationPhone';
    return null;
  }

  static String? imei(String? value) {
    if (value == null) return 'validationRequired';
    final trimmed = value.trim();
    if (!RegExp(r'^\d{15}$').hasMatch(trimmed)) return 'validationImei';
    if (!_luhn(trimmed)) return 'validationImeiChecksum';
    return null;
  }

  static bool _luhn(String digits) {
    var sum = 0;
    var doubleDigit = false;
    for (var i = digits.length - 1; i >= 0; i--) {
      var d = digits.codeUnitAt(i) - 48;
      if (doubleDigit) {
        d *= 2;
        if (d > 9) d -= 9;
      }
      sum += d;
      doubleDigit = !doubleDigit;
    }
    return sum % 10 == 0;
  }

  static String? amount(String? value) {
    if (value == null || value.trim().isEmpty) return 'validationRequired';
    try {
      final parsed = double.tryParse(value.replaceAll(',', '').trim());
      if (parsed == null) return 'validationAmount';
      if (parsed < 0) return 'validationAmountNegative';
      return null;
    } on FormatException {
      return 'validationAmount';
    }
  }

  static String? positiveInt(String? value) {
    if (value == null || value.trim().isEmpty) return 'validationRequired';
    final parsed = int.tryParse(value.trim());
    if (parsed == null || parsed <= 0) return 'validationPositiveNumber';
    return null;
  }

  static String? year(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    final parsed = int.tryParse(value.trim());
    final currentYear = DateTime.now().year;
    if (parsed == null || parsed < 1950 || parsed > currentYear + 1)
      return 'validationYear';
    return null;
  }
}
