import 'dart:io';
import 'dart:ui' as ui;

import 'package:fleet_system/app/providers.dart';
import 'package:fleet_system/app/theme.dart';
import 'package:fleet_system/database/app_database.dart';
import 'package:fleet_system/domain/enums.dart';
import 'package:fleet_system/features/finance/vehicle_income_screen.dart';
import 'package:fleet_system/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter_test/flutter_test.dart';

/// The monthly car income screen as a driver-owner sees it: the four numbers,
/// the arithmetic, and the month's trips and expenses listed underneath.
void main() {
  final now = DateTime.now();
  int stamp(int day, int hour) =>
      DateTime(now.year, now.month, day, hour).toUtc().millisecondsSinceEpoch;

  final vehicle = Vehicle(
    id: 'veh-1',
    ownerId: 'own-1',
    registrationNumber: 'أ ب ج 1234',
    vehicleName: 'نقل 128',
    brand: 'مرسيدس',
    model: 'أكتروس',
    isActive: true,
    createdAt: 0,
    updatedAt: 0,
    version: 1,
  );

  Trip trip(String id, String number, int day, int price, int commission) =>
      Trip(
        id: id,
        tripNumber: number,
        driverId: 'drv-1',
        vehicleId: 'veh-1',
        tripSource: TripSource.automaticGps,
        loadingLocation: 'القاهرة',
        unloadingLocation: 'الإسكندرية',
        startTime: stamp(day, 7),
        tripDate: stamp(day, 7),
        distanceMeters: 214500,
        tripPriceMinor: price,
        currency: 'EGP',
        commissionAmountMinor: commission,
        status: TripStatus.approved,
        hasDetectionUncertainty: false,
        createdAt: 0,
        updatedAt: 0,
        version: 1,
      );

  Expense expense(
    String id,
    ExpenseCategory category,
    int amount,
    int day,
    ApprovalStatus status,
    String note,
  ) => Expense(
    id: id,
    tripId: 'trp-1',
    driverId: 'drv-1',
    vehicleId: 'veh-1',
    category: category,
    amountMinor: amount,
    currency: 'EGP',
    description: note,
    expenseDate: stamp(day, 8),
    approvalStatus: status,
    createdAt: 0,
    updatedAt: 0,
    version: 1,
  );

  testWidgets('the car income screen shows the four numbers and the month rows', (
    tester,
  ) async {
    // الخط الحقيقي، عشان الصورة تبان زي التطبيق مش مربعات.
    for (final family in ['Cairo']) {
      final loader = FontLoader(family)
        ..addFont(rootBundle.load('assets/fonts/Cairo-Regular.ttf'))
        ..addFont(rootBundle.load('assets/fonts/Cairo-SemiBold.ttf'))
        ..addFont(rootBundle.load('assets/fonts/Cairo-Bold.ttf'));
      await loader.load();
    }

    tester.view.physicalSize = const Size(430, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          vehiclesProvider.overrideWith((ref) => Stream.value([vehicle])),
          tripsProvider.overrideWith(
            (ref) => Stream.value([
              trip('trp-1', 'TRP-20261201-0001', 1, 185000, 18500),
              trip('trp-2', 'TRP-20261202-0001', 2, 240000, 24000),
            ]),
          ),
          expensesProvider.overrideWith(
            (ref) => Stream.value([
              expense(
                'exp-1',
                ExpenseCategory.fuel,
                450000,
                1,
                ApprovalStatus.approved,
                'تموين كامل',
              ),
              expense(
                'exp-2',
                ExpenseCategory.tolls,
                3500,
                1,
                ApprovalStatus.approved,
                'كارت الطريق',
              ),
              expense(
                'exp-3',
                ExpenseCategory.maintenance,
                120000,
                2,
                ApprovalStatus.pending,
                'تغيير زيت',
              ),
            ]),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          locale: const Locale('ar'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: const RepaintBoundary(child: VehicleIncomeScreen()),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    // إيراد 4,250 − مصاريف 4,535 − عمولات 425 = ‎-710
    expect(find.text('4,250.00 ج.م'), findsWidgets);
    expect(find.text('4,535.00 ج.م'), findsWidgets);
    expect(find.text('425.00 ج.م'), findsWidgets);
    expect(find.textContaining('-710.00'), findsWidgets);
    expect(find.text('TRP-20261201-0001'), findsOneWidget);
    expect(find.text('رحلات الشهر'), findsOneWidget);
    expect(find.text('مصاريف الشهر'), findsOneWidget);

    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byType(RepaintBoundary).first,
    );
    await tester.runAsync(() async {
      final image = await boundary.toImage();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await File(
        '/tmp/vehicle_income_flutter.png',
      ).writeAsBytes(bytes!.buffer.asUint8List());
    });
  });
}
