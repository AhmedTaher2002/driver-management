import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/widgets.dart';
import '../../core/money/money.dart';
import '../../database/app_database.dart';
import '../../domain/enums.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/enum_labels.dart';

class TripsScreen extends ConsumerWidget {
  const TripsScreen({super.key, required this.role});

  final AppRole role;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final trips = ref.watch(tripsProvider);
    final basePath = role == AppRole.admin ? '/admin' : '/driver';
    return ScreenScaffold(
      title: l10n.t('trips'),
      role: role,
      currentPath: '$basePath/trips',
      floatingActionButton: role == AppRole.admin
          ? FloatingActionButton.extended(
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                builder: (context) => Padding(
                  padding: EdgeInsets.only(
                    bottom: MediaQuery.of(context).viewInsets.bottom,
                  ),
                  child: const _TripForm(),
                ),
              ),
              icon: const Icon(Icons.add),
              label: Text(l10n.t('addTrip')),
            )
          : null,
      child: trips.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Text(l10n.t('errorGeneric'))),
        data: (rows) => rows.isEmpty
            ? EmptyState(message: l10n.t('noData'), icon: Icons.route_outlined)
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                itemCount: rows.length,
                separatorBuilder: (context, index) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final trip = rows[index];
                  final start = DateTime.fromMillisecondsSinceEpoch(
                    trip.startTime,
                    isUtc: true,
                  );
                  return Card(
                    child: ListTile(
                      title: Text(
                        '${trip.tripNumber} - ${trip.vehicleId.substring(0, 4)}',
                      ),
                      subtitle: Text(
                        '${formatDate(start)} | ${(trip.distanceMeters / 1000).toStringAsFixed(1)} km',
                      ),
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          StatusChip(label: tripStatusLabel(l10n, trip.status)),
                          const SizedBox(height: 4),
                          Text(
                            Money(
                              trip.tripPriceMinor,
                              trip.currency,
                            ).display(l10n),
                            style: const TextStyle(fontSize: 12),
                          ),
                        ],
                      ),
                      onTap: () => context.go('$basePath/trips/${trip.id}'),
                    ),
                  );
                },
              ),
      ),
    );
  }
}

class _TripForm extends ConsumerStatefulWidget {
  const _TripForm();

  @override
  ConsumerState<_TripForm> createState() => _TripFormState();
}

class _TripFormState extends ConsumerState<_TripForm> {
  final _price = TextEditingController();
  String? _vehicleId;
  String? _driverId;
  bool _saving = false;

  @override
  void dispose() {
    _price.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_vehicleId == null) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(tripRepositoryProvider)
          .createManual(
            vehicleId: _vehicleId!,
            driverId: _driverId,
            startTime: DateTime.now(),
            tripPrice: Money.parse(_price.text.isEmpty ? '0' : _price.text),
          );
      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final vehicles =
        ref.watch(vehiclesProvider).asData?.value ?? const <Vehicle>[];
    final drivers =
        ref.watch(activeDriversProvider).asData?.value ?? const <Driver>[];
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.t('addTrip'),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            initialValue: _vehicleId,
            decoration: InputDecoration(labelText: l10n.t('vehicles')),
            items: [
              for (final vehicle in vehicles)
                DropdownMenuItem(
                  value: vehicle.id,
                  child: Text(vehicle.registrationNumber),
                ),
            ],
            onChanged: (value) => setState(() => _vehicleId = value),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _driverId,
            decoration: InputDecoration(labelText: l10n.t('assignedDriver')),
            items: [
              for (final driver in drivers)
                DropdownMenuItem(
                  value: driver.id,
                  child: Text(driver.fullName),
                ),
            ],
            onChanged: (value) => setState(() => _driverId = value),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _price,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: l10n.t('tripPrice')),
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
