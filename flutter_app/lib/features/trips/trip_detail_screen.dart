import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/session.dart';
import '../../app/widgets.dart';
import '../../core/geo/geo.dart';
import '../../core/money/money.dart';
import '../../database/app_database.dart';
import '../../domain/enums.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/enum_labels.dart';
import '../attachments/attachment_strip.dart';
import 'trip_route_map.dart';

class _TripBundle {
  const _TripBundle({
    required this.trip,
    required this.route,
    required this.stops,
  });

  final Trip? trip;
  final List<TripRoutePoint> route;
  final List<TripStop> stops;
}

class TripDetailScreen extends ConsumerStatefulWidget {
  const TripDetailScreen({super.key, required this.tripId});

  final String tripId;

  @override
  ConsumerState<TripDetailScreen> createState() => _TripDetailScreenState();
}

class _TripDetailScreenState extends ConsumerState<TripDetailScreen> {
  late Future<_TripBundle> _bundle;

  @override
  void initState() {
    super.initState();
    _bundle = _load();
  }

  Future<_TripBundle> _load() async {
    final repository = ref.read(tripRepositoryProvider);
    final trip = await repository.findById(widget.tripId);
    final route = await repository.routePoints(widget.tripId);
    final stops = await repository.stops(widget.tripId);
    return _TripBundle(trip: trip, route: route, stops: stops);
  }

  void _reload() => setState(() => _bundle = _load());

  Future<void> _editPrice(Trip trip) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final controller = TextEditingController(
      text: (trip.tripPriceMinor / 100).toStringAsFixed(2),
    );
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.t('editPrice')),
        content: TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: l10n.t('tripPrice'),
            suffixText: trip.currency,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.t('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text),
            child: Text(l10n.t('save')),
          ),
        ],
      ),
    );
    if (value == null) return;
    try {
      final price = Money.parse(value, currency: trip.currency);
      await ref.read(tripRepositoryProvider).updatePrice(trip, price);
      messenger.showSnackBar(SnackBar(content: Text(l10n.t('priceSaved'))));
      _reload();
    } on FormatException {
      messenger.showSnackBar(SnackBar(content: Text(l10n.t('errorGeneric'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final session = AppSessionScope.of(context);
    final role = session.role ?? AppRole.driver;
    final isAdmin = role == AppRole.admin;
    return ScreenScaffold(
      title: l10n.t('tripDetails'),
      role: role,
      currentPath: isAdmin ? '/admin/trips' : '/driver/trips',
      child: FutureBuilder<_TripBundle>(
        future: _bundle,
        builder: (context, snapshot) {
          final bundle = snapshot.data;
          if (bundle == null)
            return const Center(child: CircularProgressIndicator());
          final trip = bundle.trip;
          if (trip == null)
            return EmptyState(
              message: l10n.t('noData'),
              icon: Icons.route_outlined,
            );
          final points = [
            for (final point in bundle.route)
              GeoPoint(latitude: point.latitude, longitude: point.longitude),
          ];
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      trip.tripNumber,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  StatusChip(label: tripStatusLabel(l10n, trip.status)),
                ],
              ),
              if (trip.tripSource == TripSource.automaticGps)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    l10n.t('detectedAutomatically'),
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              TripRouteMap(points: points, emptyMessage: l10n.t('noRouteData')),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    children: [
                      InfoRow(
                        l10n.t('startTime'),
                        formatDate(
                          DateTime.fromMillisecondsSinceEpoch(
                            trip.startTime,
                            isUtc: true,
                          ),
                        ),
                      ),
                      InfoRow(
                        l10n.t('endTime'),
                        formatDate(
                          trip.endTime == null
                              ? null
                              : DateTime.fromMillisecondsSinceEpoch(
                                  trip.endTime!,
                                  isUtc: true,
                                ),
                        ),
                      ),
                      InfoRow(
                        l10n.t('distanceKm'),
                        (trip.distanceMeters / 1000).toStringAsFixed(2),
                      ),
                      InfoRow(
                        l10n.t('tripPrice'),
                        Money(
                          trip.tripPriceMinor,
                          trip.currency,
                        ).format(withSymbol: true),
                      ),
                      InfoRow(
                        l10n.t('commission'),
                        Money(
                          trip.commissionAmountMinor ?? 0,
                          trip.currency,
                        ).format(withSymbol: true),
                      ),
                      InfoRow(l10n.t('tripSource'), trip.tripSource.name),
                      InfoRow(
                        l10n.t('loadingLocation'),
                        trip.loadingLocation ?? '-',
                      ),
                      InfoRow(
                        l10n.t('unloadingLocation'),
                        trip.unloadingLocation ?? '-',
                      ),
                      if (trip.hasDetectionUncertainty)
                        InfoRow(
                          l10n.t('detectionUncertainty'),
                          trip.notes ?? l10n.t('notVerified'),
                        ),
                    ],
                  ),
                ),
              ),
              if (bundle.stops.isNotEmpty) ...[
                SectionTitle(l10n.t('stops')),
                Card(
                  child: Column(
                    children: [
                      for (final stop in bundle.stops)
                        ListTile(
                          dense: true,
                          leading: const Icon(Icons.pause_circle_outline),
                          title: Text(
                            formatDate(
                              DateTime.fromMillisecondsSinceEpoch(
                                stop.startedAt,
                                isUtc: true,
                              ),
                            ),
                          ),
                          subtitle: Text(
                            '${(stop.durationSeconds ?? 0) ~/ 60} min',
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: AttachmentStrip(
                    ownerType: AttachmentOwnerType.trip,
                    ownerId: trip.id,
                    kind: AttachmentKind.fuelMeter,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (isAdmin) ...[
                OutlinedButton.icon(
                  onPressed: () => _editPrice(trip),
                  icon: const Icon(Icons.edit_outlined),
                  label: Text(l10n.t('editPrice')),
                ),
                const SizedBox(height: 8),
              ],
              if (isAdmin && trip.status == TripStatus.pendingReview) ...[
                FilledButton(
                  onPressed: () async {
                    await ref.read(tripRepositoryProvider).approve(trip);
                    if (context.mounted) context.go('/admin/trips');
                  },
                  child: Text(l10n.t('approve')),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () async {
                    await ref.read(tripRepositoryProvider).reject(trip);
                    if (context.mounted) context.go('/admin/trips');
                  },
                  child: Text(l10n.t('reject')),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
