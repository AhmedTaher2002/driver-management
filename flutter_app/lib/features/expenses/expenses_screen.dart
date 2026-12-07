import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../app/widgets.dart';
import '../../core/money/money.dart';
import '../../database/app_database.dart';
import '../../domain/enums.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/enum_labels.dart';
import '../attachments/attachment_strip.dart';

class ExpensesScreen extends ConsumerWidget {
  const ExpensesScreen({super.key, required this.role});

  final AppRole role;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final expenses = ref.watch(expensesProvider);
    return ScreenScaffold(
      title: l10n.t('expenses'),
      role: role,
      currentPath: role == AppRole.admin
          ? '/admin/expenses'
          : '/driver/expenses',
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          builder: (context) => Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(context).viewInsets.bottom,
            ),
            child: const _ExpenseForm(),
          ),
        ),
        icon: const Icon(Icons.add),
        label: Text(l10n.t('addExpense')),
      ),
      child: expenses.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Text(l10n.t('errorGeneric'))),
        data: (rows) => rows.isEmpty
            ? EmptyState(
                message: l10n.t('noData'),
                icon: Icons.receipt_long_outlined,
              )
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                itemCount: rows.length,
                separatorBuilder: (context, index) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final expense = rows[index];
                  return Card(
                    child: ListTile(
                      title: Text(expenseCategoryLabel(l10n, expense.category)),
                      subtitle: Text(
                        '${formatDay(DateTime.fromMillisecondsSinceEpoch(expense.expenseDate, isUtc: true))} ${expense.description ?? ''}',
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                Money(
                                  expense.amountMinor,
                                  expense.currency,
                                ).display(l10n),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 4),
                              StatusChip(
                                label: approvalStatusLabel(
                                  l10n,
                                  expense.approvalStatus,
                                ),
                              ),
                            ],
                          ),
                          IconButton(
                            tooltip: l10n.t('attachments'),
                            icon: const Icon(Icons.photo_camera_outlined),
                            onPressed: () => showModalBottomSheet<void>(
                              context: context,
                              isScrollControlled: true,
                              builder: (context) => Padding(
                                padding: EdgeInsets.fromLTRB(
                                  16,
                                  16,
                                  16,
                                  16 + MediaQuery.of(context).viewInsets.bottom,
                                ),
                                child: AttachmentStrip(
                                  ownerType: AttachmentOwnerType.expense,
                                  ownerId: expense.id,
                                  kind: AttachmentKind.receipt,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      onTap:
                          role == AppRole.admin &&
                              expense.approvalStatus == ApprovalStatus.pending
                          ? () => _review(context, ref, expense)
                          : null,
                    ),
                  );
                },
              ),
      ),
    );
  }

  Future<void> _review(
    BuildContext context,
    WidgetRef ref,
    Expense expense,
  ) async {
    final l10n = AppLocalizations.of(context);
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.t('expenses')),
        content: Text(
          Money(expense.amountMinor, expense.currency).format(withSymbol: true),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.t('cancel')),
          ),
          TextButton(
            onPressed: () async {
              await ref
                  .read(expenseRepositoryProvider)
                  .review(expense, approve: false);
              if (context.mounted) Navigator.pop(context);
            },
            child: Text(l10n.t('reject')),
          ),
          FilledButton(
            onPressed: () async {
              await ref
                  .read(expenseRepositoryProvider)
                  .review(expense, approve: true);
              if (context.mounted) Navigator.pop(context);
            },
            child: Text(l10n.t('approve')),
          ),
        ],
      ),
    );
  }
}

class _ExpenseForm extends ConsumerStatefulWidget {
  const _ExpenseForm();

  @override
  ConsumerState<_ExpenseForm> createState() => _ExpenseFormState();
}

class _ExpenseFormState extends ConsumerState<_ExpenseForm> {
  final _amount = TextEditingController();
  final _description = TextEditingController();
  ExpenseCategory _category = ExpenseCategory.fuel;
  bool _saving = false;

  @override
  void dispose() {
    _amount.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await ref
          .read(expenseRepositoryProvider)
          .create(
            category: _category,
            amount: Money.parse(_amount.text.isEmpty ? '0' : _amount.text),
            description: _description.text.isEmpty ? null : _description.text,
          );
      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.t('addExpense'),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<ExpenseCategory>(
            initialValue: _category,
            decoration: InputDecoration(labelText: l10n.t('category')),
            items: [
              for (final category in ExpenseCategory.values)
                DropdownMenuItem(
                  value: category,
                  child: Text(expenseCategoryLabel(l10n, category)),
                ),
            ],
            onChanged: (value) =>
                setState(() => _category = value ?? _category),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: l10n.t('amount')),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _description,
            decoration: InputDecoration(labelText: l10n.t('description')),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(
                    height: 18,
                    width: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(l10n.t('save')),
          ),
        ],
      ),
    );
  }
}
