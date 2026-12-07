import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/widgets.dart';
import '../../core/money/money.dart';
import '../../domain/enums.dart';
import '../../l10n/app_localizations.dart';
import '../../services/finance/vehicle_account.dart';

/// What one vehicle earned and what it cost its owner.
///
/// Every line is shown on its own, in the order the owner thinks about it, so a
/// wrong number can be traced to one source instead of a single opaque total.
class VehicleAccountScreen extends ConsumerWidget {
  const VehicleAccountScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final vehicles = ref.watch(vehiclesProvider).asData?.value ?? const [];
    final trips = ref.watch(tripsProvider).asData?.value ?? const [];
    final fuel = ref.watch(fuelProvider).asData?.value ?? const [];
    final maintenance =
        ref.watch(maintenanceProvider).asData?.value ?? const [];
    final expenses = ref.watch(expensesProvider).asData?.value ?? const [];

    int revenueOf(String vehicleId) => trips
        .where(
          (trip) =>
              trip.vehicleId == vehicleId && trip.status == TripStatus.approved,
        )
        .fold<int>(0, (sum, trip) => sum + trip.tripPriceMinor);

    int commissionOf(String vehicleId) => trips
        .where(
          (trip) =>
              trip.vehicleId == vehicleId && trip.status == TripStatus.approved,
        )
        .fold<int>(0, (sum, trip) => sum + (trip.commissionAmountMinor ?? 0));

    int expensesOf(String vehicleId, {required bool tolls}) => expenses
        .where(
          (expense) =>
              expense.vehicleId == vehicleId &&
              (expense.category == ExpenseCategory.tolls) == tolls &&
              countsInOwnerAccount(expense.approvalStatus),
        )
        .fold<int>(0, (sum, expense) => sum + expense.amountMinor);

    return ScreenScaffold(
      title: l10n.t('vehicleAccount'),
      role: AppRole.admin,
      currentPath: '/admin/vehicle-account',
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          for (final vehicle in vehicles)
            _VehicleCard(
              name: '${vehicle.vehicleName} · ${vehicle.registrationNumber}',
              onReport: () => context.go('/admin/vehicle-income'),
              summary: VehicleAccountSummary(
                revenueMinor: revenueOf(vehicle.id),
                commissionMinor: commissionOf(vehicle.id),
                fuelMinor: fuel
                    .where(
                      (record) =>
                          record.vehicleId == vehicle.id &&
                          countsInOwnerAccount(record.approvalStatus),
                    )
                    .fold<int>(0, (sum, record) => sum + record.totalCostMinor),
                maintenanceMinor: maintenance
                    .where(
                      (record) =>
                          record.vehicleId == vehicle.id &&
                          countsInOwnerAccount(record.approvalStatus),
                    )
                    .fold<int>(0, (sum, record) => sum + record.costMinor),
                tollCardsMinor: expensesOf(vehicle.id, tolls: true),
                otherExpensesMinor: expensesOf(vehicle.id, tolls: false),
              ),
            ),
        ],
      ),
    );
  }
}

class _VehicleCard extends StatelessWidget {
  const _VehicleCard({
    required this.name,
    required this.summary,
    required this.onReport,
  });

  final String name;
  final VehicleAccountSummary summary;
  final VoidCallback onReport;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final net = summary.netOwnerMinor;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(name, style: theme.textTheme.titleMedium),
            const Divider(height: 20),
            _Line(label: l10n.t('totalRevenue'), amount: summary.revenueMinor),
            _Line(
              label: l10n.t('totalCommissions'),
              amount: -summary.commissionMinor,
            ),
            _Line(label: l10n.t('fuel'), amount: -summary.fuelMinor),
            _Line(
              label: l10n.t('maintenance'),
              amount: -summary.maintenanceMinor,
            ),
            _Line(label: l10n.t('tollCards'), amount: -summary.tollCardsMinor),
            _Line(
              label: l10n.t('otherExpenses'),
              amount: -summary.otherExpensesMinor,
            ),
            const Divider(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  l10n.t('netOwner'),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                Text(
                  Money(net, 'EGP').format(withSymbol: true),
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: net < 0 ? theme.colorScheme.error : null,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton.icon(
                onPressed: onReport,
                icon: const Icon(Icons.insights, size: 18),
                label: Text(l10n.t('vehicleIncome')),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.label, required this.amount});

  final String label;
  final int amount;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 13)),
          Text(
            Money(amount, 'EGP').format(withSymbol: true),
            style: const TextStyle(fontSize: 13),
          ),
        ],
      ),
    );
  }
}
