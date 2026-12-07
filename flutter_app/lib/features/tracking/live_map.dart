import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../l10n/app_localizations.dart';
import '../../services/tracking/live_tracking.dart';

/// One vehicle's recent path, as plain coordinates so the widget stays free of
/// database types.
class MapRoute {
  const MapRoute({required this.label, required this.points});

  final String label;
  final List<(double, double)> points;
}

/// Where each vehicle is, on OpenStreetMap tiles.
///
/// The tiles need a network connection. Offline the map falls back to the
/// routes and markers on a plain background, so the screen still shows where
/// the vehicles are relative to each other.
class LiveMap extends StatelessWidget {
  const LiveMap({
    super.key,
    required this.positions,
    this.routes = const [],
    this.height = 280,
    this.tileProvider,
  });

  final List<LiveVehiclePosition> positions;
  final List<MapRoute> routes;
  final double height;

  /// Replaces the network tile source, so the map can be rendered in a test or
  /// on a device that has no tiles cached.
  final TileProvider? tileProvider;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final coordinates = <LatLng>[
      for (final position in positions)
        LatLng(position.latitude, position.longitude),
      for (final route in routes)
        for (final point in route.points) LatLng(point.$1, point.$2),
    ];
    if (coordinates.isEmpty) {
      return SizedBox(
        height: height,
        child: Center(child: Text(l10n.t('noData'))),
      );
    }
    final demo = positions.isNotEmpty && positions.every((p) => p.isDemo);
    return SizedBox(
      height: height,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Stack(
          children: [
            FlutterMap(
              options: MapOptions(
                initialCenter: coordinates.first,
                initialZoom: 9,
                initialCameraFit: CameraFit.coordinates(
                  coordinates: coordinates,
                  padding: const EdgeInsets.all(28),
                ),
                interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                ),
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.devsquadsolutions.fleet_system',
                  tileProvider: tileProvider,
                ),
                PolylineLayer(
                  polylines: [
                    for (final route in routes)
                      Polyline(
                        points: [
                          for (final point in route.points)
                            LatLng(point.$1, point.$2),
                        ],
                        strokeWidth: 4,
                        color: theme.colorScheme.primary.withValues(alpha: 0.8),
                      ),
                  ],
                ),
                MarkerLayer(
                  markers: [
                    for (final position in positions)
                      Marker(
                        point: LatLng(position.latitude, position.longitude),
                        width: 40,
                        height: 40,
                        child: Icon(
                          Icons.local_shipping,
                          size: 32,
                          color: position.moving
                              ? theme.colorScheme.primary
                              : theme.colorScheme.outline,
                          shadows: const [
                            Shadow(color: Colors.black45, blurRadius: 4),
                          ],
                        ),
                      ),
                  ],
                ),
                // OpenStreetMap requires the credit to be visible.
                ExpandableAttributionLayer(
                  expandedBuilder: (context) =>
                      const Text('© OpenStreetMap contributors'),
                ),
              ],
            ),
            if (demo)
              Positioned(
                top: 8,
                left: 8,
                child: Card(
                  color: theme.colorScheme.secondaryContainer,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    child: Text(
                      l10n.t('demoDataBadge'),
                      style: const TextStyle(fontSize: 11),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
