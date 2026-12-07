import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../app/widgets.dart';
import '../../core/money/money.dart';
import '../../database/app_database.dart';
import '../../domain/enums.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/enum_labels.dart';

class AccountsScreen extends ConsumerWidget {
  const AccountsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final drivers = ref.watch(driversProvider);
    return ScreenScaffold(
      title: l10n.t('financialAccount'),
      role: AppRole.admin,
      currentPath: '/admin/accounts',
      child: drivers.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Text(l10n.t('errorGeneric'))),
        data: (rows) => rows.isEmpty
            ? EmptyState(
                message: l10n.t('noData'),
                icon: Icons.account_balance_wallet_outlined,
              )
            : ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: rows.length,
                separatorBuilder: (context, index) => const SizedBox(height: 8),
                itemBuilder: (context, index) => Card(
                  child: ListTile(
                    title: Text(rows[index].fullName),
                    subtitle: Text(l10n.t('lastConfirmedBalance')),
                    trailing: _Balance(driverId: rows[index].id),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (context) =>
                            DriverLedgerScreen(driver: rows[index]),
                      ),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

class _Balance extends ConsumerWidget {
  const _Balance({required this.driverId});

  final String driverId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final account = ref.watch(financeRepositoryProvider).watchAccount(driverId);
    return StreamBuilder<DriverFinancialAccount?>(
      stream: account,
      builder: (context, snapshot) {
        final value = snapshot.data;
        return Text(
          Money(
            value?.confirmedBalanceMinor ?? 0,
            value?.currency ?? 'EGP',
          ).display(l10n),
          style: const TextStyle(fontWeight: FontWeight.w600),
        );
      },
    );
  }
}

class DriverLedgerScreen extends ConsumerWidget {
  const DriverLedgerScreen({super.key, required this.driver});

  final Driver driver;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final repo = ref.watch(financeRepositoryProvider);
    return Scaffold(
      appBar: AppBar(title: Text(driver.fullName)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addTransaction(context, ref),
        icon: const Icon(Icons.add),
        label: Text(l10n.t('addTransaction')),
      ),
      body: StreamBuilder<List<FinancialTransaction>>(
        stream: repo.watchTransactions(driver.id),
        builder: (context, snapshot) {
          final rows = snapshot.data ?? const <FinancialTransaction>[];
          return Column(
            children: [
              StreamBuilder<DriverFinancialAccount?>(
                stream: repo.watchAccount(driver.id),
                builder: (context, accountSnapshot) {
                  final account = accountSnapshot.data;
                  return Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Expanded(
                          child: StatTile(
                            label: l10n.t('confirmed'),
                            value: Money(
                              account?.confirmedBalanceMinor ?? 0,
                              'EGP',
                            ).format(),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: StatTile(
                            label: l10n.t('pending'),
                            value: Money(
                              account?.pendingDeltaMinor ?? 0,
                              'EGP',
                            ).display(l10n),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
              Expanded(
                child: rows.isEmpty
                    ? EmptyState(
                        message: l10n.t('noData'),
                        icon: Icons.receipt_long_outlined,
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
                        itemCount: rows.length,
                        separatorBuilder: (context, index) =>
                            const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final entry = rows[index];
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              transactionTypeLabel(l10n, entry.transactionType),
                            ),
                            subtitle: Text(
                              entry.description ??
                                  formatDate(
                                    DateTime.fromMillisecondsSinceEpoch(
                                      entry.createdAt,
                                      isUtc: true,
                                    ),
                                  ),
                            ),
                            trailing: Text(
                              Money(
                                entry.amountMinor,
                                entry.currency,
                              ).format(withSymbol: true),
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: entry.amountMinor < 0
                                    ? Colors.red
                                    : Colors.green,
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _addTransaction(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final amount = TextEditingController();
    final description = TextEditingController();
    var type = FinancialTransactionType.payment;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: StatefulBuilder(
          builder: (context, setState) => Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  l10n.t('addTransaction'),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<FinancialTransactionType>(
                  initialValue: type,
                  decoration: InputDecoration(
                    labelText: l10n.t('transactions'),
                  ),
                  items: [
                    for (final value in [
                      FinancialTransactionType.payment,
                      FinancialTransactionType.advance,
                      FinancialTransactionType.deduction,
                      FinancialTransactionType.bonus,
                      FinancialTransactionType.adjustment,
                    ])
                      DropdownMenuItem(
                        value: value,
                        child: Text(transactionTypeLabel(l10n, value)),
                      ),
                  ],
                  onChanged: (value) => setState(() => type = value ?? type),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: amount,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(labelText: l10n.t('amount')),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: description,
                  decoration: InputDecoration(labelText: l10n.t('description')),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () async {
                    await ref
                        .read(financeRepositoryProvider)
                        .append(
                          driverId: driver.id,
                          type: type,
                          amount: Money.parse(
                            amount.text.isEmpty ? '0' : amount.text,
                          ),
                          description: description.text.isEmpty
                              ? null
                              : description.text,
                        );
                    if (context.mounted) Navigator.pop(context);
                  },
                  child: Text(l10n.t('save')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
