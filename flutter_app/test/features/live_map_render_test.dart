import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:fleet_system/features/tracking/live_map.dart';
import 'package:fleet_system/l10n/app_localizations.dart';
import 'package:fleet_system/services/tracking/live_tracking.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';

/// A solid grey tile, so the map renders the same way in a test as it does on
/// a phone with no network.
class _GreyTileProvider extends TileProvider {
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      MemoryImage(base64Decode(_greyTile));
}

const String _greyTile =
    'iVBORw0KGgoAAAANSUhEUgAAAQAAAAEACAIAAADTED8xAAACAElEQVR42u3TMQ0AAAgEsfevlIEBCcxooEkVXHKpHngrEmAAMAAYAAwABgADgAHAAGAAMAAYAAwABgADgAHAAGAAMAAYAAwABgADgAHAAGAAMAAYAAwABgADgAHAAGAAMAAYAAwABgADgAHAAGAAMAAYAAwABgADgAHAAGAAMAAYAAOogAHAAGAAMAAYAAwABgADgAHAAGAAMAAYAAwABgADgAHAAGAAMAAYAAwABgADgAHAAGAAMAAYAAwABgADgAHAAGAAMAAYAAwABgADgAHAAGAAMAAYAAwABgADgAHAAGAADAAGAAOAAcAAYAAwABgADAAGAAOAAcAAYAAwABgADAAGAAOAAcAAYAAwABgADAAGAAOAAcAAYAAwABgADAAGAAOAAcAAYAAwABgADAAGAAOAAcAAYAAwABgADAAGAANgABUwABgADAAGAAOAAcAAYAAwABgADAAGAAOAAcAAYAAwABgADAAGAAOAAcAAYAAwABgADAAGAAOAAcAAYAAwABgADAAGAAOAAcAAYAAwABgADAAGAAOAAcAAYAAwABgADIABwABgADAAGAAMAAYAA4ABwABgADAAGAAMAAYAA4ABwABgADAAGAAMAAYAA4ABwABgADAAGAAMAAYAA4ABwABgADAAGAAMAAYAA4ABwABgADAAGAAMAAYAA8C1ZYMpfb+YBQQAAAAASUVORK5CYII=';

void main() {
  testWidgets('the live map draws the route, the markers and the demo badge', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 620);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 800,
              child: RepaintBoundary(
                child: LiveMap(
                  height: 460,
                  tileProvider: _GreyTileProvider(),
                  positions: [
                    LiveVehiclePosition(
                      label: 'ABC-123',
                      vehicleId: 'v1',
                      latitude: 30.6,
                      longitude: 31.1,
                      fixTime: DateTime.utc(2026, 12, 5, 12),
                      speedKph: 62,
                      moving: true,
                      age: const Duration(minutes: 2),
                      isDemo: true,
                    ),
                    LiveVehiclePosition(
                      label: 'XYZ-999',
                      vehicleId: 'v2',
                      latitude: 31.05,
                      longitude: 30.4,
                      fixTime: DateTime.utc(2026, 12, 5, 11),
                      speedKph: 0,
                      moving: false,
                      age: const Duration(minutes: 40),
                      isDemo: true,
                    ),
                  ],
                  routes: [
                    MapRoute(
                      label: 'ABC-123',
                      points: const [
                        (30.0444, 31.2357),
                        (30.4667, 31.1833),
                        (30.7833, 31.0),
                        (30.6, 31.1),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byIcon(Icons.local_shipping), findsNWidgets(2));
    expect(find.text('بيانات تجريبية'), findsOneWidget);

    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byType(RepaintBoundary).first,
    );
    await tester.runAsync(() async {
      final image = await boundary.toImage();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await File('/tmp/live_map.png').writeAsBytes(bytes!.buffer.asUint8List());
    });
  });
}
