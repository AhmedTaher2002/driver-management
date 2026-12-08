import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'package:fleet_system/app/providers.dart';
import 'package:fleet_system/core/time/clock.dart';
import 'package:fleet_system/data/repositories/attachment_repository.dart';
import 'package:fleet_system/database/app_database.dart';
import 'package:fleet_system/features/finance/expense_receipt_photo.dart';
import 'package:fleet_system/l10n/app_localizations.dart';

import '../../helpers/test_database.dart';

/// The receipt cell in the statement: a photo on this phone if there is one,
/// otherwise the thumbnail that came with the expense row from the driver's
/// phone. The second case is what makes a deployment without a photo bucket
/// still show the owner the receipt.
void main() {
  late AppDatabase db;

  setUp(() async {
    db = await openTestDatabase();
  });

  tearDown(() async {
    await db.close();
  });

  /// A real, decodable JPEG, base64 encoded the way the row stores it.
  String jpegBase64() {
    final image = img.Image(width: 8, height: 6);
    img.fill(image, color: img.ColorRgb8(200, 60, 40));
    return base64Encode(Uint8List.fromList(img.encodeJpg(image, quality: 70)));
  }

  Widget wrap({String? thumbnail}) => ProviderScope(
    overrides: [
      attachmentRepositoryProvider.overrideWithValue(
        AttachmentRepository(
          db: db,
          clock: FixedClock(DateTime.utc(2026, 12, 8, 6)),
          deviceId: 'dev-1',
        ),
      ),
    ],
    child: MaterialApp(
      locale: const Locale('ar'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      home: Scaffold(
        body: Center(
          child: ExpenseReceiptPhoto(expenseId: 'exp-1', thumbnail: thumbnail),
        ),
      ),
    ),
  );

  testWidgets('shows the thumbnail that travelled with the expense row', (
    tester,
  ) async {
    await tester.pumpWidget(wrap(thumbnail: jpegBase64()));
    await tester.pumpAndSettle();
    expect(find.byType(Image), findsOneWidget);
    expect(find.text('من غير صورة'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('opens the receipt full size when tapped', (tester) async {
    await tester.pumpWidget(wrap(thumbnail: jpegBase64()));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(InkWell).first);
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    // The row's own thumbnail stays behind the dialog, and the dialog shows the
    // same receipt full size.
    expect(
      find.descendant(of: find.byType(Dialog), matching: find.byType(Image)),
      findsOneWidget,
    );
  });

  testWidgets('says there is no photo when the row carries none', (
    tester,
  ) async {
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();
    expect(find.text('من غير صورة'), findsOneWidget);
    expect(find.byType(Image), findsNothing);
  });

  testWidgets('a damaged thumbnail shows no picture instead of throwing', (
    tester,
  ) async {
    await tester.pumpWidget(wrap(thumbnail: 'not base64 at all'));
    await tester.pumpAndSettle();
    expect(find.text('من غير صورة'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
