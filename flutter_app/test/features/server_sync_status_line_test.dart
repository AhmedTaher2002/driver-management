import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';

import 'package:fleet_system/core/time/clock.dart';
import 'package:fleet_system/features/settings/server_sync_status_line.dart';
import 'package:fleet_system/l10n/app_localizations.dart';
import 'package:fleet_system/services/server_sync/server_sync_api.dart';
import 'package:fleet_system/services/server_sync/server_sync_controller.dart';
import 'package:fleet_system/services/server_sync/server_sync_service.dart';

import '../helpers/test_database.dart';

void main() {
  Future<ServerSyncController> controller() async {
    final db = await openTestDatabase();
    final service = ServerSyncService(
      db: db,
      api: ServerSyncApi(
        baseUrl: 'https://api.test',
        token: 'token',
        client: MockClient((_) async => throw Exception('not used')),
      ),
      clock: FixedClock(DateTime.utc(2026, 12, 8, 6)),
      deviceId: 'dev-1',
    );
    return ServerSyncController(
      service: service,
      baseInterval: const Duration(hours: 1),
    );
  }

  Widget wrap(Widget child) => MaterialApp(
    locale: const Locale('ar'),
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
    ],
    home: Scaffold(body: child),
  );

  testWidgets('says the replica is off when no server is set', (tester) async {
    await tester.pumpWidget(
      wrap(const ServerSyncStatusLine(controller: null)),
    );
    await tester.pump();
    expect(find.text('المزامنة مع السيرفر متوقفة'), findsOneWidget);
  });

  testWidgets('shows what is waiting to upload', (tester) async {
    final sync = await controller();
    sync.pending = 2;
    await tester.pumpWidget(wrap(ServerSyncStatusLine(controller: sync)));
    await tester.pump();
    expect(find.text('في انتظار الرفع'), findsOneWidget);
    expect(find.text('2 عنصر'), findsOneWidget);
    sync.dispose();
  });

  testWidgets('shows a failed connection without hiding the queue', (
    tester,
  ) async {
    final sync = await controller();
    sync.error = 'no route to host';
    sync.pending = 1;
    await tester.pumpWidget(wrap(ServerSyncStatusLine(controller: sync)));
    await tester.pump();
    expect(find.text('تعذر الوصول للسيرفر'), findsOneWidget);
    expect(find.text('1 عنصر'), findsOneWidget);
    sync.dispose();
  });

  testWidgets('says up to date when nothing is waiting', (tester) async {
    final sync = await controller();
    await tester.pumpWidget(wrap(ServerSyncStatusLine(controller: sync)));
    await tester.pump();
    expect(find.text('كله متزامن'), findsOneWidget);
    expect(find.text('لسه ما اتزامنش'), findsOneWidget);
    sync.dispose();
  });
}
