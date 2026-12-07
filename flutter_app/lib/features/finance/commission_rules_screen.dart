import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../app/widgets.dart';
import '../../database/app_database.dart';
import '../../domain/enums.dart';
import '../../l10n/app_localizations.dart';

/// The percentage the driver earns on each trip.
///
/// A change applies to trips created after it; every trip keeps the snapshot it
/// was priced with.
class CommissionRulesScreen extends ConsumerWidget {
  const CommissionRulesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final rules = ref.watch(commissionRulesProvider).asData?.value;
    return ScreenScaffold(
      title: l10n.t('commissionRules'),
      role: AppRole.admin,
      currentPath: '/admin/commission',
      child: rules == null
          ? const Center(child: CircularProgressIndicator())
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: rules.length,
              separatorBuilder: (context, index) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final rule = rules[index];
                final isPercentage =
                    rule.ruleType == CommissionRuleType.percentage;
                return Card(
                  child: ListTile(
                    leading: const Icon(Icons.percent),
                    title: Text(rule.name),
                    subtitle: Text(
                      isPercentage
                          ? '${(rule.value / 100).toStringAsFixed(2)} %'
                          : '${rule.value / 100} ${rule.currency}',
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: l10n.t('edit'),
                          icon: const Icon(Icons.edit_outlined),
                          onPressed: isPercentage
                              ? () => _edit(context, ref, rule)
                              : null,
                        ),
                        Switch(
                          value: rule.isActive,
                          onChanged: (value) => ref
                              .read(commissionRuleRepositoryProvider)
                              .setActive(rule, value),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref,
    CommissionRule rule,
  ) async {
    final l10n = AppLocalizations.of(context);
    final controller = TextEditingController(
      text: (rule.value / 100).toStringAsFixed(2),
    );
    String? error;
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(l10n.t('commissionPercent')),
          content: TextField(
            controller: controller,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(suffixText: '%', errorText: error),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(l10n.t('cancel')),
            ),
            FilledButton(
              onPressed: () {
                final percent = double.tryParse(
                  controller.text.replaceAll(',', '.'),
                );
                if (percent == null || percent < 0 || percent > 100) {
                  setDialogState(() => error = l10n.t('validationAmount'));
                  return;
                }
                Navigator.pop(context, true);
              },
              child: Text(l10n.t('save')),
            ),
          ],
        ),
      ),
    );
    if (saved != true) return;
    final percent = double.tryParse(controller.text.replaceAll(',', '.'));
    if (percent == null) return;
    await ref
        .read(commissionRuleRepositoryProvider)
        .updateValue(rule, basisPoints: (percent * 100).round());
  }
}
