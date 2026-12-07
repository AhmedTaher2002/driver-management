import 'dart:math' as math;
import 'dart:ui' show Offset, Size;

/// Bounding box of a set of coordinates, with the projection used to draw a
/// route on a plain canvas.
///
/// The projection is deliberately simple: latitude and longitude are mapped
/// linearly into a box, with the longitude span corrected by cos(latitude) so a
/// route does not look stretched. It is a schematic route view, not a survey
/// grade map, and it needs no network or tile server.
class RouteBounds {
  RouteBounds({
    required this.minLatitude,
    required this.maxLatitude,
    required this.minLongitude,
    required this.maxLongitude,
  });

  factory RouteBounds.fromCoordinates(Iterable<(double, double)> coordinates) {
    var minLat = double.infinity;
    var maxLat = -double.infinity;
    var minLon = double.infinity;
    var maxLon = -double.infinity;
    var seen = false;
    for (final (lat, lon) in coordinates) {
      if (lat.isNaN || lon.isNaN) continue;
      seen = true;
      minLat = math.min(minLat, lat);
      maxLat = math.max(maxLat, lat);
      minLon = math.min(minLon, lon);
      maxLon = math.max(maxLon, lon);
    }
    if (!seen) {
      return RouteBounds(
        minLatitude: 0,
        maxLatitude: 0,
        minLongitude: 0,
        maxLongitude: 0,
      );
    }
    return RouteBounds(
      minLatitude: minLat,
      maxLatitude: maxLat,
      minLongitude: minLon,
      maxLongitude: maxLon,
    );
  }

  final double minLatitude;
  final double maxLatitude;
  final double minLongitude;
  final double maxLongitude;

  bool get isEmpty =>
      minLatitude == 0 &&
      maxLatitude == 0 &&
      minLongitude == 0 &&
      maxLongitude == 0;

  double get centerLatitude => (minLatitude + maxLatitude) / 2;
  double get centerLongitude => (minLongitude + maxLongitude) / 2;

  /// Projects a coordinate into [size], keeping the aspect ratio and leaving
  /// [padding] pixels free on every side.
  Offset project(
    double latitude,
    double longitude,
    Size size, {
    double padding = 18,
  }) {
    if (maxLatitude - minLatitude < 1e-9 &&
        maxLongitude - minLongitude < 1e-9) {
      // A single coordinate has no shape to fit; put it in the middle.
      return Offset(size.width / 2, size.height / 2);
    }
    final width = math.max(size.width - padding * 2, 1.0);
    final height = math.max(size.height - padding * 2, 1.0);
    final latitudeSpan = math.max(maxLatitude - minLatitude, 1e-6);
    final longitudeScale = math
        .cos(centerLatitude * math.pi / 180)
        .abs()
        .clamp(0.1, 1.0);
    final longitudeSpan = math.max(
      (maxLongitude - minLongitude) * longitudeScale,
      1e-6,
    );

    // Fit the route inside the box without distorting it.
    final scale = math.min(width / longitudeSpan, height / latitudeSpan);
    final drawnWidth = longitudeSpan * scale;
    final drawnHeight = latitudeSpan * scale;
    final offsetX = padding + (width - drawnWidth) / 2;
    final offsetY = padding + (height - drawnHeight) / 2;

    final x = offsetX + (longitude - minLongitude) * longitudeScale * scale;
    final y = offsetY + (maxLatitude - latitude) * scale;
    return Offset(x, y);
  }
}
