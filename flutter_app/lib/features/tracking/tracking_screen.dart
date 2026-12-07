import 'package:drift/drift.dart' hide Column;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../app/widgets.dart';
import '../../database/app_database.dart';
import '../../domain/enums.dart';
import '../../l10n/app_localizations.dart';
import '../../services/tracking/live_tracking.dart';
import '../../services/tracking/mileage_report.dart';
import 'live_map.dart';

class TrackingScreen extends ConsumerStatefulWidget {
  const TrackingScreen({super.key});

  @override
  ConsumerState<TrackingScreen> createState() => _TrackingScreenState();
}

class _TrackingScreenState extends ConsumerState<TrackingScreen> {
  bool _pulling = false;
  bool _seeding = false;
  LiveTrackingSnapshot? _snapshot;
  List<MapRoute> _routes = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final snapshot = await ref.read(liveTrackingServiceProvider).snapshot();
    final db = ref.read(databaseProvider);
    final since = DateTime.now().toUtc().subtract(const Duration(hours: 8));
    final routes = <MapRoute>[];
    for (final position in snapshot.positions) {
      final vehicleId = position.vehicleId;
      if (vehicleId == null) continue;
      final points =
          await (db.select(db.trackingPoints)
                ..where((t) => t.vehicleId.equals(vehicleId))
                ..where(
                  (t) => t.gpsTime.isBiggerOrEqualValue(
                    since.millisecondsSinceEpoch,
                  ),
                )
                ..orderBy([
                  (t) => OrderingTerm(
                    expression: t.gpsTime,
                    mode: OrderingMode.asc,
                  ),
                ]))
              .get();
      if (points.isEmpty) continue;
      final step = points.length > 400 ? (points.length / 400).ceil() : 1;
      routes.add(
        MapRoute(
          label: position.label,
          points: [
            for (var i = 0; i < points.length; i += step)
              (points[i].latitude, points[i].longitude),
          ],
        ),
      );
    }
    if (!mounted) return;
    setState(() {
      _snapshot = snapshot;
      _routes = routes;
    });
  }

  Future<void> _pullGps() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _pulling = true);
    try {
      final repository = ref.read(trackingRepositoryProvider);
      final devices = await repository.listDevices();
      final now = DateTime.now().toUtc();
      final result = await ref
          .read(tripIngestionServiceProvider)
          .ingestLinkedDevices(
            devices: devices,
            from: now.subtract(const Duration(hours: 10)),
            to: now,
          );
      final summary =
          '${result.pointsStored} ${l10n.t('gpsPoints')} · '
          '${result.tripsStarted} ${l10n.t('tripsStartedLabel')} · '
          '${result.tripsCompleted} ${l10n.t('tripsCompletedLabel')}';
      messenger.showSnackBar(SnackBar(content: Text(summary)));
      await _load();
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.t('errorGeneric'))));
    } finally {
      if (mounted) setState(() => _pulling = false);
    }
  }

  Future<void> _seedDemo() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final vehicles =
        ref.read(vehiclesProvider).asData?.value ?? const <Vehicle>[];
    if (vehicles.isEmpty) {
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.t('needVehicleFirst'))),
      );
      return;
    }
    setState(() => _seeding = true);
    try {
      await ref
          .read(demoTrackingSeederProvider)
          .seed(vehicleId: vehicles.first.id);
      await _load();
      messenger.showSnackBar(SnackBar(content: Text(l10n.t('demoSeedDone'))));
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.t('errorGeneric'))));
    } finally {
      if (mounted) setState(() => _seeding = false);
    }
  }

  String _alarmText(AppLocalizations l10n, TrackingAlarm alarm) {
    String fill(String key) => l10n
        .t(key)
        .replaceAll('{subject}', alarm.subject)
        .replaceAll('{minutes}', '${alarm.minutes}')
        .replaceAll('{speed}', '${alarm.speedKph}')
        .replaceAll('{count}', '${alarm.minutes}');
    return switch (alarm.kind) {
      TrackingAlarmKind.noSignal => fill('alarmNoSignal'),
      TrackingAlarmKind.overspeed => fill('alarmOverspeed'),
      TrackingAlarmKind.longStop => fill('alarmLongStop'),
      TrackingAlarmKind.unlinkedDevice => fill('alarmUnlinked'),
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final devices = ref.watch(trackingDevicesProvider);
    final vehicles =
        ref.watch(vehiclesProvider).asData?.value ?? const <Vehicle>[];
    final trips = ref.watch(tripsProvider).asData?.value ?? const <Trip>[];
    final snapshot = _snapshot;
    final now = DateTime.now();
    final mileage = MileageReport.build(
      trips: trips,
      vehicleLabels: {
        for (final vehicle in vehicles) vehicle.id: vehicle.registrationNumber,
      },
      from: now.subtract(const Duration(days: 7)),
      to: now,
    );

    return ScreenScaffold(
      title: l10n.t('tracking'),
      role: AppRole.admin,
      currentPath: '/admin/tracking',
      actions: [
        IconButton(
          icon: const Icon(Icons.refresh),
          tooltip: l10n.t('refresh'),
          onPressed: _load,
        ),
      ],
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            color: theme.colorScheme.errorContainer.withValues(alpha: 0.4),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  const Icon(Icons.info_outline),
                  const SizedBox(width: 10),
                  Expanded(child: Text(l10n.t('etrackNotConfigured'))),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          SectionTitle(l10n.t('liveMap')),
          LiveMap(positions: snapshot?.positions ?? const [], routes: _routes),
          if (snapshot != null && snapshot.positions.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                l10n.t('noPositions'),
                style: TextStyle(
                  fontSize: 12,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          const SizedBox(height: 12),
          SectionTitle(l10n.t('livePositions')),
          if (snapshot == null || snapshot.positions.isEmpty)
            EmptyState(message: l10n.t('noData'), icon: Icons.gps_off)
          else
            Card(
              child: Column(
                children: [
                  for (final position in snapshot.positions)
                    ListTile(
                      dense: true,
                      leading: Icon(
                        Icons.local_shipping,
                        color: position.moving
                            ? theme.colorScheme.primary
                            : theme.colorScheme.outline,
                      ),
                      title: Text(position.label),
                      subtitle: Text(
                        '${position.moving ? l10n.t('movingNow') : l10n.t('standingNow')} · '
                        '${position.speedKph} ${l10n.t('speedKphShort')} · '
                        '${l10n.t('lastFix')} '
                        '${position.age.inMinutes} ${l10n.t('minutesShort')}',
                      ),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          SectionTitle(l10n.t('alarms')),
          if (snapshot == null || snapshot.alarms.isEmpty)
            Card(
              child: ListTile(
                leading: const Icon(Icons.check_circle_outline),
                title: Text(l10n.t('noAlarms')),
              ),
            )
          else
            Card(
              child: Column(
                children: [
                  for (final alarm in snapshot.alarms)
                    ListTile(
                      dense: true,
                      leading: Icon(
                        alarm.kind == TrackingAlarmKind.overspeed
                            ? Icons.speed
                            : Icons.warning_amber_outlined,
                        color: theme.colorScheme.error,
                      ),
                      title: Text(_alarmText(l10n, alarm)),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          SectionTitle(l10n.t('mileageReport')),
          if (mileage.isEmpty)
            EmptyState(message: l10n.t('noData'), icon: Icons.route_outlined)
          else
            Card(
              child: Column(
                children: [
                  for (final vehicle in mileage.vehicles)
                    ExpansionTile(
                      title: Text(vehicle.label),
                      subtitle: Text(
                        l10n
                            .t('mileageTotal')
                            .replaceAll(
                              '{km}',
                              (vehicle.totalMeters / 1000).toStringAsFixed(1),
                            )
                            .replaceAll('{trips}', '${vehicle.tripCount}'),
                        style: const TextStyle(fontSize: 12),
                      ),
                      children: [
                        for (final day in vehicle.days)
                          ListTile(
                            dense: true,
                            title: Text(formatDate(day.day)),
                            trailing: Text(
                              '${(day.meters / 1000).toStringAsFixed(1)} '
                              '${l10n.t('kmShort')} · ${day.trips}',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          SectionTitle(l10n.t('pullGpsData')),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.t('gpsDemoNote'),
                    style: TextStyle(
                      fontSize: 12,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    l10n.t('demoSeedHelp'),
                    style: TextStyle(
                      fontSize: 12,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: _pulling ? null : _pullGps,
                        icon: _pulling
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.sync),
                        label: Text(l10n.t('pullGpsData')),
                      ),
                      OutlinedButton.icon(
                        onPressed: _seeding ? null : _seedDemo,
                        icon: _seeding
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.science_outlined),
                        label: Text(l10n.t('seedDemoData')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          SectionTitle(l10n.t('deviceList')),
          devices.when(
            loading: () => const LinearProgressIndicator(),
            error: (error, _) => Text(l10n.t('errorGeneric')),
            data: (rows) => rows.isEmpty
                ? EmptyState(message: l10n.t('noData'), icon: Icons.gps_off)
                : Column(
                    children: [
                      for (final device in rows)
                        Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListTile(
                            title: Text(device.deviceName ?? device.imei),
                            subtitle: Text(device.imei),
                            trailing: DropdownButton<String>(
                              hint: Text(l10n.t('linkDevice')),
                              value: device.vehicleId,
                              items: [
                                for (final vehicle in vehicles)
                                  DropdownMenuItem(
                                    value: vehicle.id,
                                    child: Text(vehicle.registrationNumber),
                                  ),
                              ],
                              onChanged: (value) async {
                                if (value == null) return;
                                await ref
                                    .read(trackingRepositoryProvider)
                                    .linkToVehicle(
                                      imei: device.imei,
                                      vehicleId: value,
                                    );
                                await _load();
                              },
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
