import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/widgets.dart';
import '../../database/app_database.dart';
import '../../domain/enums.dart';
import '../../l10n/app_localizations.dart';
import '../settings/server_sync_status_line.dart';

class DriverDashboardScreen extends ConsumerStatefulWidget {
  const DriverDashboardScreen({super.key});

  @override
  ConsumerState<DriverDashboardScreen> createState() =>
      _DriverDashboardScreenState();
}

class _DriverDashboardScreenState extends ConsumerState<DriverDashboardScreen> {
  String? _driverId;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final drivers = ref.watch(driversProvider);
    final trips = ref.watch(tripsProvider);
    return ScreenScaffold(
      title: l10n.t('driverDashboard'),
      role: AppRole.driver,
      currentPath: '/driver',
      child: drivers.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Text(l10n.t('errorGeneric'))),
        data: (rows) {
          if (rows.isEmpty) {
            return EmptyState(
              message: l10n.t('noData'),
              icon: Icons.people_outline,
            );
          }
          _driverId ??= rows.first.id;
          final driverId = _driverId!;
          final allTrips = trips.asData?.value ?? const <Trip>[];
          final mine = allTrips
              .where((trip) => trip.driverId == driverId)
              .toList();
          final open = mine
              .where(
                (trip) =>
                    trip.status == TripStatus.pendingReview ||
                    trip.status == TripStatus.draft,
              )
              .length;
          final completed = mine
              .where((trip) => trip.status == TripStatus.approved)
              .length;
          final distance = mine.fold<int>(
            0,
            (sum, trip) => sum + trip.distanceMeters,
          );
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              ServerSyncStatusLine(
                controller: ref.watch(serverSyncControllerProvider),
              ),
              const SizedBox(height: 8),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: DropdownButtonFormField<String>(
                    initialValue: driverId,
                    decoration: InputDecoration(
                      labelText: l10n.t('drivers'),
                      border: InputBorder.none,
                    ),
                    items: [
                      for (final row in rows)
                        DropdownMenuItem(
                          value: row.id,
                          child: Text(row.fullName),
                        ),
                    ],
                    onChanged: (value) async {
                      if (value == null) return;
                      setState(() => _driverId = value);
                      await ref
                          .read(settingsRepositoryProvider)
                          .set('driver.profileId', value);
                    },
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: StatTile(
                      label: l10n.t('activeTrips'),
                      value: '$open',
                      icon: Icons.route,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: StatTile(
                      label: l10n.t('trips'),
                      value: '$completed',
                      icon: Icons.check_circle_outline,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              StatTile(
                label: l10n.t('totalDistance'),
                value: '${(distance / 1000).toStringAsFixed(1)} km',
                icon: Icons.straighten,
              ),
              SectionTitle(l10n.t('todaysTrips')),
              if (mine.isEmpty)
                EmptyState(
                  message: l10n.t('noData'),
                  icon: Icons.route_outlined,
                )
              else
                ...mine
                    .take(5)
                    .map(
                      (trip) => Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          title: Text(trip.tripNumber),
                          subtitle: Text(
                            formatDate(
                              DateTime.fromMillisecondsSinceEpoch(
                                trip.startTime,
                                isUtc: true,
                              ),
                            ),
                          ),
                          trailing: StatusChip(label: trip.status.name),
                          onTap: () => context.go('/driver/trips/${trip.id}'),
                        ),
                      ),
                    ),
            ],
          );
        },
      ),
    );
  }
}
