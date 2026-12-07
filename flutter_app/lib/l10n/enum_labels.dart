import '../core/money/money.dart';
import '../domain/enums.dart';
import 'app_localizations.dart';

/// Enum values as words a user reads, in the app language.
///
/// The label keys follow `expenseCategory_fuel`, `maintenanceType_tires` and so
/// on, so adding an enum value without a label shows up as a raw key instead of
/// silently printing the Dart name.

String expenseCategoryLabel(AppLocalizations l10n, ExpenseCategory value) =>
    l10n.t('expenseCategory_${value.name}');

String maintenanceTypeLabel(AppLocalizations l10n, MaintenanceType value) =>
    l10n.t('maintenanceType_${value.name}');

String tripStatusLabel(AppLocalizations l10n, TripStatus value) =>
    l10n.t('tripStatus_${value.name}');

String approvalStatusLabel(AppLocalizations l10n, ApprovalStatus value) =>
    l10n.t('approvalStatus_${value.name}');

String transactionTypeLabel(
  AppLocalizations l10n,
  FinancialTransactionType value,
) => l10n.t('transactionType_${value.name}');

extension MoneyDisplay on Money {
  /// The amount as the app shows it: thousands separators, two decimals and the
  /// currency symbol of the current language.
  String display(AppLocalizations l10n) =>
      format(locale: l10n.locale.languageCode, withSymbol: true);
}
