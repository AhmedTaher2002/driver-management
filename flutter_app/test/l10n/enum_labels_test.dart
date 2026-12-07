import 'package:fleet_system/domain/enums.dart';
import 'package:fleet_system/l10n/app_localizations.dart';
import 'package:fleet_system/l10n/enum_labels.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const english = AppLocalizations(Locale('en'));
  const arabic = AppLocalizations(Locale('ar'));

  /// A missing label falls back to the key itself, so a label that still looks
  /// like a key is a label nobody wrote.
  void expectLabeled(String label, String key) {
    expect(label, isNotEmpty);
    expect(label, isNot(key));
  }

  test('every expense category has a label in both languages', () {
    for (final value in ExpenseCategory.values) {
      final key = 'expenseCategory_${value.name}';
      expectLabeled(expenseCategoryLabel(english, value), key);
      expectLabeled(expenseCategoryLabel(arabic, value), key);
    }
  });

  test('every maintenance type has a label in both languages', () {
    for (final value in MaintenanceType.values) {
      final key = 'maintenanceType_${value.name}';
      expectLabeled(maintenanceTypeLabel(english, value), key);
      expectLabeled(maintenanceTypeLabel(arabic, value), key);
    }
  });

  test('every trip status has a label in both languages', () {
    for (final value in TripStatus.values) {
      final key = 'tripStatus_${value.name}';
      expectLabeled(tripStatusLabel(english, value), key);
      expectLabeled(tripStatusLabel(arabic, value), key);
    }
  });

  test('every approval status has a label in both languages', () {
    for (final value in ApprovalStatus.values) {
      final key = 'approvalStatus_${value.name}';
      expectLabeled(approvalStatusLabel(english, value), key);
      expectLabeled(approvalStatusLabel(arabic, value), key);
    }
  });

  test('every transaction type has a label in both languages', () {
    for (final value in FinancialTransactionType.values) {
      final key = 'transactionType_${value.name}';
      expectLabeled(transactionTypeLabel(english, value), key);
      expectLabeled(transactionTypeLabel(arabic, value), key);
    }
  });

  test('the Arabic labels are actually Arabic', () {
    expect(expenseCategoryLabel(arabic, ExpenseCategory.fuel), 'بنزين');
    expect(
      maintenanceTypeLabel(arabic, MaintenanceType.oilChange),
      'تغيير زيت',
    );
    expect(tripStatusLabel(arabic, TripStatus.pendingReview), 'مستنية مراجعة');
  });
}
