import 'dart:math' as math;

/// WGS84 mean earth radius in metres.
const double earthRadiusMeters = 6371008.8;

class GeoPoint {
  const GeoPoint({
    required this.latitude,
    required this.longitude,
    this.timestamp,
    this.speedKph,
    this.accuracyMeters,
  });

  final double latitude;
  final double longitude;
  final DateTime? timestamp;
  final int? speedKph;
  final double? accuracyMeters;

  Map<String, Object?> toJson() => {
    'lat': latitude,
    'lon': longitude,
    if (timestamp != null) 'ts': timestamp!.toUtc().toIso8601String(),
    if (speedKph != null) 'speed': speedKph,
  };
}

bool isValidCoordinate(double latitude, double longitude) {
  if (latitude.isNaN || longitude.isNaN) return false;
  if (latitude.abs() > 90 || longitude.abs() > 180) return false;
  // (0, 0) is the classic "device has no fix yet" value.
  if (latitude == 0 && longitude == 0) return false;
  return true;
}

double _toRadians(double degrees) => degrees * math.pi / 180.0;

/// Great-circle distance in metres.
double haversineMeters(double lat1, double lon1, double lat2, double lon2) {
  final dLat = _toRadians(lat2 - lat1);
  final dLon = _toRadians(lon2 - lon1);
  final a =
      math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(_toRadians(lat1)) *
          math.cos(_toRadians(lat2)) *
          math.sin(dLon / 2) *
          math.sin(dLon / 2);
  final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  return earthRadiusMeters * c;
}

/// Total distance of a route in metres.
///
/// Segments longer than [maxSegmentMeters] are treated as GPS gaps and skipped,
/// so a device that goes offline and reappears elsewhere does not inflate the
/// trip distance.
int routeDistanceMeters(
  Iterable<GeoPoint> points, {
  double maxSegmentMeters = 5000,
}) {
  double total = 0;
  GeoPoint? previous;
  for (final point in points) {
    if (!isValidCoordinate(point.latitude, point.longitude)) continue;
    if (previous != null) {
      final segment = haversineMeters(
        previous.latitude,
        previous.longitude,
        point.latitude,
        point.longitude,
      );
      if (segment <= maxSegmentMeters) total += segment;
    }
    previous = point;
  }
  return total.round();
}
