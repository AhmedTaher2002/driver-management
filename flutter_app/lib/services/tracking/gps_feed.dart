import '../../core/geo/geo.dart';
import '../etrack/etrack_client.dart';
import '../etrack/models.dart';

/// A source of GPS samples for one device over a time window.
///
/// The ingestion pipeline only depends on this interface, so the same code
/// path works with real eTrack playback and with the deterministic demo feed.
abstract class GpsFeed {
  Future<List<NormalizedTrackPoint>> fetch({
    required String imei,
    required DateTime from,
    required DateTime to,
  });

  /// Human readable name shown in the UI, so a demo run is never mistaken for
  /// real provider data.
  String get label;
}

/// Real eTrack playback feed.
///
/// Unverified: no eTrack account exists yet, so this has never run against the
/// live API. The request shape comes from the documented Open API only.
class EtrackGpsFeed implements GpsFeed {
  EtrackGpsFeed({required this.client, required this.credentials});

  final ETrackClient client;
  final ETrackCredentials credentials;

  @override
  String get label => 'eTrack playback';

  @override
  Future<List<NormalizedTrackPoint>> fetch({
    required String imei,
    required DateTime from,
    required DateTime to,
  }) => client.playback(credentials, imei: imei, begin: from, end: to);
}

/// Deterministic synthetic feed used to exercise the whole pipeline without an
/// eTrack account: Cairo to Alexandria at a constant 60 km/h with one short
/// stop in the middle and a long stop at the destination.
class DemoGpsFeed implements GpsFeed {
  DemoGpsFeed({
    this.sampleInterval = const Duration(seconds: 30),
    this.cruiseSpeedKph = 60,
    this.midStop = const Duration(minutes: 3),
    this.finalStop = const Duration(minutes: 10),
  });

  final Duration sampleInterval;
  final int cruiseSpeedKph;
  final Duration midStop;
  final Duration finalStop;

  /// Cairo, Banha, Tanta, Damanhour, Alexandria.
  static const List<GeoPoint> route = [
    GeoPoint(latitude: 30.0444, longitude: 31.2357),
    GeoPoint(latitude: 30.4667, longitude: 31.1833),
    GeoPoint(latitude: 30.7833, longitude: 31.0000),
    GeoPoint(latitude: 31.0333, longitude: 30.4667),
    GeoPoint(latitude: 31.2001, longitude: 29.9187),
  ];

  @override
  String get label => 'demo';

  @override
  Future<List<NormalizedTrackPoint>> fetch({
    required String imei,
    required DateTime from,
    required DateTime to,
  }) async {
    final points = <NormalizedTrackPoint>[];
    final stepMeters = cruiseSpeedKph * 1000 / 3600 * sampleInterval.inSeconds;
    var clock = from.toUtc();

    void add(double lat, double lon, {required bool moving}) {
      if (clock.isAfter(to.toUtc())) return;
      points.add(
        NormalizedTrackPoint(
          imei: imei,
          latitude: lat,
          longitude: lon,
          gpsTime: clock,
          speedKph: moving ? cruiseSpeedKph : 0,
          course: 0,
          accStatus: moving ? 1 : 0,
          source: TrackPointSource.playback,
        ),
      );
    }

    final total = _pathLength(route);
    var travelled = 0.0;
    var stopped = false;

    while (travelled <= total) {
      final position = _pointAt(route, travelled);
      add(position.latitude, position.longitude, moving: true);
      travelled += stepMeters;
      clock = clock.add(sampleInterval);

      if (!stopped && travelled >= total / 2) {
        stopped = true;
        var held = Duration.zero;
        while (held < midStop) {
          add(position.latitude, position.longitude, moving: false);
          clock = clock.add(sampleInterval);
          held += sampleInterval;
        }
      }
    }

    final destination = route.last;
    var resting = Duration.zero;
    while (resting < finalStop) {
      add(destination.latitude, destination.longitude, moving: false);
      clock = clock.add(sampleInterval);
      resting += sampleInterval;
    }

    return points;
  }

  static double _pathLength(List<GeoPoint> path) {
    var total = 0.0;
    for (var i = 1; i < path.length; i++) {
      total += haversineMeters(
        path[i - 1].latitude,
        path[i - 1].longitude,
        path[i].latitude,
        path[i].longitude,
      );
    }
    return total;
  }

  /// Position at [distance] metres along the polyline.
  static GeoPoint _pointAt(List<GeoPoint> path, double distance) {
    var remaining = distance;
    for (var i = 1; i < path.length; i++) {
      final a = path[i - 1];
      final b = path[i];
      final segment = haversineMeters(
        a.latitude,
        a.longitude,
        b.latitude,
        b.longitude,
      );
      if (remaining <= segment && segment > 0) {
        final t = remaining / segment;
        return GeoPoint(
          latitude: a.latitude + (b.latitude - a.latitude) * t,
          longitude: a.longitude + (b.longitude - a.longitude) * t,
        );
      }
      remaining -= segment;
    }
    return path.last;
  }
}
