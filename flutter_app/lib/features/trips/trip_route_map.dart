import 'package:flutter/material.dart';

import '../../core/geo/geo.dart';
import '../../core/geo/route_bounds.dart';

/// Schematic route view for a trip: the GPS polyline, its start and end, and a
/// grid backdrop. No tiles and no network, so it works offline and shows what
/// was recorded rather than what a map provider thinks the roads look like.
class TripRouteMap extends StatelessWidget {
  const TripRouteMap({
    super.key,
    required this.points,
    this.height = 220,
    this.emptyMessage = '',
  });

  final List<GeoPoint> points;
  final double height;
  final String emptyMessage;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (points.length < 2) {
      return Container(
        height: height,
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(16),
        ),
        alignment: Alignment.center,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            emptyMessage,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
          ),
        ),
      );
    }
    final bounds = RouteBounds.fromCoordinates(
      points.map((point) => (point.latitude, point.longitude)),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: CustomPaint(
          painter: _RoutePainter(
            points: points,
            bounds: bounds,
            routeColor: scheme.primary,
            background: scheme.surfaceContainerHighest.withValues(alpha: 0.45),
            gridColor: scheme.outlineVariant.withValues(alpha: 0.5),
            startColor: scheme.primary,
            endColor: scheme.error,
          ),
        ),
      ),
    );
  }
}

class _RoutePainter extends CustomPainter {
  _RoutePainter({
    required this.points,
    required this.bounds,
    required this.routeColor,
    required this.background,
    required this.gridColor,
    required this.startColor,
    required this.endColor,
  });

  final List<GeoPoint> points;
  final RouteBounds bounds;
  final Color routeColor;
  final Color background;
  final Color gridColor;
  final Color startColor;
  final Color endColor;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = background);

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (var i = 1; i < 4; i++) {
      final dy = size.height * i / 4;
      final dx = size.width * i / 4;
      canvas.drawLine(Offset(0, dy), Offset(size.width, dy), gridPaint);
      canvas.drawLine(Offset(dx, 0), Offset(dx, size.height), gridPaint);
    }

    final path = Path();
    Offset? first;
    Offset? last;
    for (var i = 0; i < points.length; i++) {
      final point = points[i];
      final projected = bounds.project(point.latitude, point.longitude, size);
      if (i == 0) {
        path.moveTo(projected.dx, projected.dy);
        first = projected;
      } else {
        path.lineTo(projected.dx, projected.dy);
      }
      last = projected;
    }

    canvas.drawPath(
      path,
      Paint()
        ..color = routeColor.withValues(alpha: 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = routeColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    if (first != null) {
      canvas.drawCircle(first, 7, Paint()..color = Colors.white);
      canvas.drawCircle(first, 5, Paint()..color = startColor);
    }
    if (last != null) {
      canvas.drawCircle(last, 7, Paint()..color = Colors.white);
      canvas.drawCircle(last, 5, Paint()..color = endColor);
    }
  }

  @override
  bool shouldRepaint(covariant _RoutePainter oldDelegate) =>
      oldDelegate.points.length != points.length ||
      oldDelegate.routeColor != routeColor ||
      oldDelegate.bounds.minLatitude != bounds.minLatitude ||
      oldDelegate.bounds.maxLatitude != bounds.maxLatitude;
}
