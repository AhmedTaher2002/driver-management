import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:fleet_system/core/geo/route_bounds.dart';

void main() {
  test('projects a route inside the canvas without distortion', () {
    final bounds = RouteBounds.fromCoordinates(const [
      (30.0444, 31.2357), // Cairo
      (31.2001, 29.9187), // Alexandria
    ]);
    const size = Size(300, 200);
    final start = bounds.project(30.0444, 31.2357, size);
    final end = bounds.project(31.2001, 29.9187, size);

    expect(start.dx, inInclusiveRange(0, 300));
    expect(start.dy, inInclusiveRange(0, 200));
    expect(end.dx, inInclusiveRange(0, 300));
    expect(end.dy, inInclusiveRange(0, 200));
    // Cairo is south of Alexandria, so it must be drawn lower on the canvas.
    expect(start.dy, greaterThan(end.dy));
    // The route runs south-east to north-west, so Cairo sits to the right.
    expect(start.dx, greaterThan(end.dx));
  });

  test('keeps a single point centred and reports empty bounds', () {
    final single = RouteBounds.fromCoordinates(const [(30.0, 31.0)]);
    final point = single.project(30.0, 31.0, const Size(200, 120));
    expect(point.dx, closeTo(100, 0.5));
    expect(point.dy, closeTo(60, 0.5));

    final empty = RouteBounds.fromCoordinates(const []);
    expect(empty.isEmpty, isTrue);
  });
}
