import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/widgets.dart';
import '../../core/money/money.dart';
import '../../domain/enums.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/enum_labels.dart';
import '../settings/server_sync_status_line.dart';

class AdminDashboardScreen extends ConsumerWidget {
  const AdminDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final trips = ref.watch(tripsProvider);
    final vehicles = ref.watch(vehiclesProvider);
    final drivers = ref.watch(driversProvider);
    final devices = ref.watch(trackingDevicesProvider);

    return ScreenScaffold(
      title: l10n.t('adminDashboard'),
      role: AppRole.admin,
      currentPath: '/admin',
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          ServerSyncStatusLine(
            controller: ref.watch(serverSyncControllerProvider),
          ),
          const SizedBox(height: 8),
          trips.when(
            loading: () => const LinearProgressIndicator(),
            error: (error, _) => Text(l10n.t('errorGeneric')),
            data: (rows) {
              final active = rows
                  .where((trip) => trip.status == TripStatus.pendingReview)
                  .length;
              final revenue = rows
                  .where((trip) => trip.status == TripStatus.approved)
                  .fold<int>(0, (sum, trip) => sum + trip.tripPriceMinor);
              final commissions = rows
                  .where((trip) => trip.status == TripStatus.approved)
                  .fold<int>(
                    0,
                    (sum, trip) => sum + (trip.commissionAmountMinor ?? 0),
                  );
              final distance = rows.fold<int>(
                0,
                (sum, trip) => sum + trip.distanceMeters,
              );
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: StatTile(
                          label: l10n.t('totalTrips'),
                          value: '${rows.length}',
                          icon: Icons.route,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: StatTile(
                          label: l10n.t('pendingReview'),
                          value: '$active',
                          icon: Icons.pending_actions,
                          tone: Colors.orange,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: StatTile(
                          label: l10n.t('totalRevenue'),
                          value: Money(revenue, 'EGP').display(l10n),
                          icon: Icons.payments_outlined,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: StatTile(
                          label: l10n.t('totalCommissions'),
                          value: Money(commissions, 'EGP').display(l10n),
                          icon: Icons.percent,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: StatTile(
                          label: l10n.t('totalDistance'),
                          value: '${(distance / 1000).toStringAsFixed(1)} km',
                          icon: Icons.straighten,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: vehicles.when(
                          loading: () =>
                              const StatTile(label: '', value: '...'),
                          error: (error, _) =>
                              const StatTile(label: '', value: '-'),
                          data: (rows) => StatTile(
                            label: l10n.t('totalVehicles'),
                            value: '${rows.where((v) => v.isActive).length}',
                            icon: Icons.local_shipping,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
          SectionTitle(l10n.t('drivers')),
          drivers.when(
            loading: () => const SizedBox.shrink(),
            error: (error, _) => Text(l10n.t('errorGeneric')),
            data: (rows) => Text(
              '${rows.where((d) => d.isActive).length} ${l10n.t('activeDrivers')}',
            ),
          ),
          SectionTitle(l10n.t('gpsHealth')),
          devices.when(
            loading: () => const SizedBox.shrink(),
            error: (error, _) => Text(l10n.t('errorGeneric')),
            data: (rows) => rows.isEmpty
                ? ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.gps_off),
                    title: Text(l10n.t('etrackNotConfigured')),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.go('/admin/tracking'),
                  )
                : ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.gps_fixed),
                    title: Text('${rows.length} ${l10n.t('deviceList')}'),
                    onTap: () => context.go('/admin/tracking'),
                  ),
          ),
          SectionTitle(l10n.t('reports')),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.receipt_long_outlined),
                  title: Text(l10n.t('expenses')),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.go('/admin/expenses'),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.account_balance_wallet_outlined),
                  title: Text(l10n.t('financialAccount')),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.go('/admin/accounts'),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.bar_chart_outlined),
                  title: Text(l10n.t('reports')),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.go('/admin/reports'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
