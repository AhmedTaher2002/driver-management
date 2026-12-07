import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../app/widgets.dart';
import '../../core/money/money.dart';
import '../../database/app_database.dart';
import '../../domain/enums.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/enum_labels.dart';

/// Everything a driver recorded that is still waiting for an admin: fuel,
/// maintenance and expenses. Nothing here counts as a cost until it is approved.
class ApprovalsScreen extends ConsumerWidget {
  const ApprovalsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final fuel = (ref.watch(fuelProvider).asData?.value ?? const <FuelRecord>[])
        .where((record) => record.approvalStatus == ApprovalStatus.pending)
        .toList();
    final maintenance =
        (ref.watch(maintenanceProvider).asData?.value ??
                const <MaintenanceRecord>[])
            .where((record) => record.approvalStatus == ApprovalStatus.pending)
            .toList();
    final expenses =
        (ref.watch(expensesProvider).asData?.value ?? const <Expense>[])
            .where(
              (expense) => expense.approvalStatus == ApprovalStatus.pending,
            )
            .toList();

    return ScreenScaffold(
      title: l10n.t('approvals'),
      role: AppRole.admin,
      currentPath: '/admin/approvals',
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SectionTitle(l10n.t('fuel')),
          if (fuel.isEmpty)
            EmptyState(message: l10n.t('noData'), icon: Icons.check_circle)
          else
            for (final record in fuel)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: const Icon(Icons.local_gas_station_outlined),
                  title: Text(
                    '${(record.quantityMilliLitres / 1000).toStringAsFixed(1)} L · '
                    '${Money(record.totalCostMinor, record.currency).display(l10n)}',
                  ),
                  subtitle: Text(
                    '${formatDay(DateTime.fromMillisecondsSinceEpoch(record.fuelDate, isUtc: true))}'
                    '${record.odometerKm == null ? '' : ' · ${record.odometerKm} km'}',
                  ),
                  trailing: _Decision(
                    onApprove: () => ref
                        .read(fuelRepositoryProvider)
                        .review(record, approve: true),
                    onReject: () => ref
                        .read(fuelRepositoryProvider)
                        .review(record, approve: false),
                  ),
                ),
              ),
          const SizedBox(height: 12),
          SectionTitle(l10n.t('maintenance')),
          if (maintenance.isEmpty)
            EmptyState(message: l10n.t('noData'), icon: Icons.check_circle)
          else
            for (final record in maintenance)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: const Icon(Icons.build_outlined),
                  title: Text(
                    '${maintenanceTypeLabel(l10n, record.type)} · '
                    '${Money(record.costMinor, record.currency).display(l10n)}',
                  ),
                  subtitle: Text(
                    '${formatDay(DateTime.fromMillisecondsSinceEpoch(record.occurredAt, isUtc: true))}'
                    '${record.description == null ? '' : ' · ${record.description}'}',
                  ),
                  trailing: _Decision(
                    onApprove: () => ref
                        .read(maintenanceRepositoryProvider)
                        .review(record, approve: true),
                    onReject: () => ref
                        .read(maintenanceRepositoryProvider)
                        .review(record, approve: false),
                  ),
                ),
              ),
          const SizedBox(height: 12),
          SectionTitle(l10n.t('expenses')),
          if (expenses.isEmpty)
            EmptyState(message: l10n.t('noData'), icon: Icons.check_circle)
          else
            for (final expense in expenses)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: const Icon(Icons.receipt_long_outlined),
                  title: Text(
                    '${expenseCategoryLabel(l10n, expense.category)} · '
                    '${Money(expense.amountMinor, expense.currency).display(l10n)}',
                  ),
                  subtitle: Text(
                    '${formatDay(DateTime.fromMillisecondsSinceEpoch(expense.expenseDate, isUtc: true))}'
                    '${expense.description == null ? '' : ' · ${expense.description}'}',
                  ),
                  trailing: _Decision(
                    onApprove: () => ref
                        .read(expenseRepositoryProvider)
                        .review(expense, approve: true),
                    onReject: () => ref
                        .read(expenseRepositoryProvider)
                        .review(expense, approve: false),
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

class _Decision extends StatelessWidget {
  const _Decision({required this.onApprove, required this.onReject});

  final Future<void> Function() onApprove;
  final Future<void> Function() onReject;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: l10n.t('reject'),
          icon: Icon(Icons.close, color: Theme.of(context).colorScheme.error),
          onPressed: onReject,
        ),
        IconButton(
          tooltip: l10n.t('approve'),
          icon: const Icon(Icons.check),
          onPressed: onApprove,
        ),
      ],
    );
  }
}
