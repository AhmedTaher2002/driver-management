import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../app/widgets.dart';
import '../../core/money/money.dart';
import '../../domain/enums.dart';
import '../../data/repositories/toll_card_repository.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/enum_labels.dart';

/// The fleet's toll cards and what has been spent on each one.
///
/// Admins add cards and switch them on or off. Drivers see the same list so
/// they can pick the card a toll was paid with. There is no balance here: a card
/// is an identity that groups spending, nothing more.
class TollCardsScreen extends ConsumerWidget {
  const TollCardsScreen({super.key, required this.role});

  final AppRole role;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final isAdmin = role == AppRole.admin;
    final cards = ref.watch(tollCardsProvider).asData?.value;
    return ScreenScaffold(
      title: l10n.t('tollCards'),
      role: role,
      currentPath: isAdmin ? '/admin/toll-cards' : '/driver/toll-cards',
      floatingActionButton: isAdmin
          ? FloatingActionButton.extended(
              onPressed: () => _addCard(context, ref),
              icon: const Icon(Icons.add),
              label: Text(l10n.t('addTollCard')),
            )
          : null,
      child: cards == null
          ? const Center(child: CircularProgressIndicator())
          : cards.isEmpty
          ? EmptyState(message: l10n.t('noData'), icon: Icons.credit_card)
          : FutureBuilder<List<TollCardSpend>>(
              future: ref.read(tollCardRepositoryProvider).spendByCard(),
              builder: (context, snapshot) {
                final spend = {
                  for (final row in snapshot.data ?? const <TollCardSpend>[])
                    row.cardId: row,
                };
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                  itemCount: cards.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final card = cards[index];
                    final row = spend[card.id];
                    return Card(
                      child: ListTile(
                        leading: Icon(
                          card.isActive
                              ? Icons.credit_card
                              : Icons.credit_card_off,
                          color: card.isActive
                              ? null
                              : Theme.of(context).colorScheme.outline,
                        ),
                        title: Text(
                          card.cardNumber == null
                              ? card.name
                              : '${card.name} · ${card.cardNumber}',
                        ),
                        subtitle: Text(
                          '${l10n.t('totalSpent')}: '
                          '${Money(row?.totalMinor ?? 0, 'EGP').display(l10n)}'
                          '${row == null ? '' : ' · ${row.count} ${l10n.t('expenses')}'}',
                        ),
                        trailing: isAdmin
                            ? Switch(
                                value: card.isActive,
                                onChanged: (value) => ref
                                    .read(tollCardRepositoryProvider)
                                    .setActive(card, active: value),
                              )
                            : StatusChip(
                                label: card.isActive
                                    ? l10n.t('active')
                                    : l10n.t('inactiveLabel'),
                              ),
                      ),
                    );
                  },
                );
              },
            ),
    );
  }

  Future<void> _addCard(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final name = TextEditingController();
    final number = TextEditingController();
    final notes = TextEditingController();
    final created = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.t('addTollCard')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              decoration: InputDecoration(labelText: l10n.t('cardName')),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: number,
              decoration: InputDecoration(labelText: l10n.t('cardNumber')),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: notes,
              decoration: InputDecoration(labelText: l10n.t('notes')),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.t('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.t('save')),
          ),
        ],
      ),
    );
    if (created != true || name.text.trim().isEmpty) return;
    await ref
        .read(tollCardRepositoryProvider)
        .create(
          name: name.text,
          cardNumber: number.text.trim().isEmpty ? null : number.text.trim(),
          notes: notes.text.trim().isEmpty ? null : notes.text.trim(),
        );
  }
}
