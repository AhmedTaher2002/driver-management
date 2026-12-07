import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../core/money/money.dart';
import '../../data/repositories/driver_statement_repository.dart';
import '../../domain/enums.dart';

/// Builds the printable driver statement as a PDF.
///
/// The page is the same arithmetic the screen shows, so a printed statement and
/// the screen cannot disagree: both read [DriverStatement] and nothing else.
class StatementPdfService {
  const StatementPdfService();

  Future<pw.Document> build({
    required DriverStatement statement,
    required String driverName,
    String? vehicleName,
    Map<String, List<File>> photos = const {},
  }) async {
    final regular = pw.Font.ttf(
      await rootBundle.load('assets/fonts/Cairo-Regular.ttf'),
    );
    final bold = pw.Font.ttf(
      await rootBundle.load('assets/fonts/Cairo-Bold.ttf'),
    );
    final theme = pw.ThemeData.withFont(base: regular, bold: bold);
    final currency = statement.trips.isNotEmpty
        ? statement.trips.first.currency
        : 'EGP';
    String money(int minor) => Money(minor, currency).format(withSymbol: true);

    // Photos are read once, before the pages are laid out.
    final images = <String, pw.MemoryImage>{};
    for (final entry in photos.entries) {
      final files = entry.value;
      if (files.isEmpty) continue;
      try {
        final bytes = await files.first.readAsBytes();
        if (bytes.isNotEmpty) images[entry.key] = pw.MemoryImage(bytes);
      } on FileSystemException {
        // A missing file just leaves the row without a photo.
      }
    }

    final doc = pw.Document(
      title: 'كشف حساب السواق - $driverName',
      theme: theme,
    );

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        textDirection: pw.TextDirection.rtl,
        margin: const pw.EdgeInsets.all(28),
        header: (context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              'كشف حساب السواق',
              style: pw.TextStyle(font: bold, fontSize: 18),
            ),
            pw.SizedBox(height: 4),
            pw.Text(
              'السواق: $driverName',
              style: const pw.TextStyle(fontSize: 11),
            ),
            if (vehicleName != null)
              pw.Text(
                'العربية: $vehicleName',
                style: const pw.TextStyle(fontSize: 11),
              ),
            pw.Text(
              'من ${periodDay(statement.from)} إلى ${periodDay(statement.to)}',
              style: const pw.TextStyle(fontSize: 11),
            ),
            pw.Divider(),
          ],
        ),
        footer: (context) => pw.Align(
          alignment: pw.Alignment.centerLeft,
          child: pw.Text(
            'صفحة ${context.pageNumber} من ${context.pagesCount}',
            style: const pw.TextStyle(fontSize: 9),
          ),
        ),
        build: (context) => [
          for (final day in statement.days) ...[
            pw.Container(
              margin: const pw.EdgeInsets.only(top: 10, bottom: 4),
              padding: const pw.EdgeInsets.symmetric(
                vertical: 3,
                horizontal: 6,
              ),
              color: PdfColors.grey300,
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    localDay(day.date),
                    style: pw.TextStyle(font: bold, fontSize: 11),
                  ),
                  pw.Text(
                    'صافي اليوم: ${money(day.netMinor)}',
                    style: pw.TextStyle(font: bold, fontSize: 11),
                  ),
                ],
              ),
            ),
            if (day.trips.isNotEmpty)
              _table(
                headers: const ['الرحلة', 'الوقت', 'سعر الرحلة', 'العمولة'],
                rows: [
                  for (final trip in day.trips)
                    [
                      trip.tripNumber,
                      _time(trip.startTime),
                      money(trip.tripPriceMinor),
                      money(trip.commissionAmountMinor ?? 0),
                    ],
                ],
                bold: bold,
              ),
            if (day.expenses.isNotEmpty)
              _expenseTable(
                day: day,
                images: images,
                money: money,
                bold: bold,
              ),
            if (day.entries.isNotEmpty)
              _table(
                headers: const ['الحركة', 'المبلغ'],
                rows: [
                  for (final entry in day.entries)
                    [
                      _entryLabel(entry.transactionType),
                      money(entry.amountMinor.abs()),
                    ],
                ],
                bold: bold,
              ),
          ],
          pw.SizedBox(height: 12),
          pw.Container(
            padding: const pw.EdgeInsets.all(8),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey500),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'إجمالي الفترة',
                  style: pw.TextStyle(font: bold, fontSize: 12),
                ),
                pw.SizedBox(height: 4),
                _line('عدد الرحلات', '${statement.trips.length}', bold),
                _line(
                  'إجمالي سعر الرحلات',
                  money(statement.tripsTotalMinor),
                  bold,
                ),
                _line(
                  'عمولات الرحلات المعتمدة',
                  money(statement.commissionMinor),
                  bold,
                ),
                _line('مكافآت', money(statement.bonusesMinor), bold),
                _line(
                  'مصاريف دفعها السواق (معتمدة)',
                  money(statement.expensesApprovedMinor),
                  bold,
                ),
                if (statement.expensesPendingMinor > 0)
                  _line(
                    'مصاريف بانتظار الموافقة (غير محسوبة)',
                    money(statement.expensesPendingMinor),
                    bold,
                  ),
                _line('سلف', '− ${money(statement.advancesMinor)}', bold),
                _line('خصومات', '− ${money(statement.deductionsMinor)}', bold),
                _line(
                  'مدفوعات استلمها',
                  '− ${money(statement.paymentsMinor)}',
                  bold,
                ),
                pw.Divider(),
                _line('صافي الفترة', money(statement.netMinor), bold),
                pw.SizedBox(height: 4),
                pw.Text(
                  statement.netMinor >= 0
                      ? 'المالك مدين للسواق بهذا المبلغ'
                      : 'السواق مدين للمالك بهذا المبلغ',
                  style: pw.TextStyle(font: bold, fontSize: 11),
                ),
                pw.SizedBox(height: 4),
                pw.Text(
                  'الرصيد الدفتري الحالي: ${money(statement.balanceMinor)} — '
                  'المصاريف مش مسجلة في الدفتر لحد ما يتم الاتفاق على طريقة تسجيلها.',
                  style: const pw.TextStyle(fontSize: 9),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    return doc;
  }

  /// Opens the platform print/share sheet for the statement.
  Future<void> print({
    required DriverStatement statement,
    required String driverName,
    String? vehicleName,
    Map<String, List<File>> photos = const {},
  }) async {
    final doc = await build(
      statement: statement,
      driverName: driverName,
      vehicleName: vehicleName,
      photos: photos,
    );
    final bytes = await doc.save();
    await Printing.layoutPdf(
      onLayout: (_) async => bytes,
      name: 'statement-$driverName.pdf',
    );
  }

  /// Saves the PDF to [path] and returns the file.
  Future<File> write({
    required DriverStatement statement,
    required String driverName,
    String? vehicleName,
    Map<String, List<File>> photos = const {},
    required String path,
  }) async {
    final doc = await build(
      statement: statement,
      driverName: driverName,
      vehicleName: vehicleName,
      photos: photos,
    );
    final file = File(path);
    await file.writeAsBytes(await doc.save());
    return file;
  }

  pw.Widget _table({
    required List<String> headers,
    required List<List<String>> rows,
    required pw.Font bold,
  }) {
    return pw.TableHelper.fromTextArray(
      headers: headers,
      data: rows,
      headerStyle: pw.TextStyle(font: bold, fontSize: 9),
      cellStyle: const pw.TextStyle(fontSize: 9),
      headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
      cellAlignment: pw.Alignment.centerRight,
      headerAlignment: pw.Alignment.centerRight,
      border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.4),
    );
  }

  /// The expense rows, each with the photo the driver attached.
  pw.Widget _expenseTable({
    required StatementDay day,
    required Map<String, pw.MemoryImage> images,
    required String Function(int) money,
    required pw.Font bold,
  }) {
    pw.Widget cell(pw.Widget child, {bool header = false}) => pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 3, horizontal: 4),
      child: pw.Align(alignment: pw.Alignment.centerRight, child: child),
    );

    return pw.Table(
      border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.4),
      columnWidths: {
        0: const pw.FlexColumnWidth(3.2),
        1: const pw.FlexColumnWidth(2),
        2: const pw.FlexColumnWidth(2.2),
        3: const pw.FlexColumnWidth(1.6),
      },
      children: [
        pw.TableRow(
          decoration: const pw.BoxDecoration(color: PdfColors.grey200),
          children: [
            for (final header in const ['المصروف', 'المبلغ', 'الحالة', 'الصورة'])
              cell(
                pw.Text(header, style: pw.TextStyle(font: bold, fontSize: 9)),
                header: true,
              ),
          ],
        ),
        for (final expense in day.expenses)
          pw.TableRow(
            children: [
              cell(
                pw.Text(
                  expense.description?.trim().isNotEmpty == true
                      ? expense.description!.trim()
                      : _category(expense.category),
                  style: const pw.TextStyle(fontSize: 9),
                ),
              ),
              cell(
                pw.Text(
                  money(expense.amountMinor),
                  style: const pw.TextStyle(fontSize: 9),
                ),
              ),
              cell(
                pw.Text(
                  expense.approvalStatus == ApprovalStatus.approved
                      ? 'معتمد'
                      : 'بانتظار الموافقة',
                  style: const pw.TextStyle(fontSize: 9),
                ),
              ),
              cell(
                images[expense.id] == null
                    ? pw.Text(
                        'من غير صورة',
                        style: const pw.TextStyle(fontSize: 8),
                      )
                    : pw.Image(
                        images[expense.id]!,
                        width: 42,
                        height: 42,
                        fit: pw.BoxFit.cover,
                      ),
              ),
            ],
          ),
      ],
    );
  }

  pw.Widget _line(String label, String value, pw.Font bold) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
    child: pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Text(label, style: const pw.TextStyle(fontSize: 10)),
        pw.Text(value, style: pw.TextStyle(font: bold, fontSize: 10)),
      ],
    ),
  );

  /// A calendar day as stored, for the statement's own day groups.
  static String localDay(DateTime value) {
    final local = value.toLocal();
    final month = local.month.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    return '${local.year}-$month-$day';
  }

  /// A period boundary. The boundaries are stored in UTC, so they are shown in
  /// UTC: shifting them into local time would print the day after the last day
  /// of the period.
  static String periodDay(DateTime value) {
    final utc = value.toUtc();
    final month = utc.month.toString().padLeft(2, '0');
    final day = utc.day.toString().padLeft(2, '0');
    return '${utc.year}-$month-$day';
  }

  static String _time(int millis) {
    final local = DateTime.fromMillisecondsSinceEpoch(
      millis,
      isUtc: true,
    ).toLocal();
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }

  static String _category(ExpenseCategory category) => switch (category) {
    ExpenseCategory.fuel => 'وقود',
    ExpenseCategory.roadCard => 'كارت طريق',
    ExpenseCategory.tolls => 'طرق',
    ExpenseCategory.maintenance => 'صيانة',
    ExpenseCategory.food => 'أكل',
    ExpenseCategory.accommodation => 'إقامة',
    ExpenseCategory.other => 'أخرى',
  };

  static String _entryLabel(FinancialTransactionType type) => switch (type) {
    FinancialTransactionType.commission => 'عمولة',
    FinancialTransactionType.payment => 'سداد',
    FinancialTransactionType.advance => 'سلفة',
    FinancialTransactionType.deduction => 'خصم',
    FinancialTransactionType.bonus => 'مكافأة',
    FinancialTransactionType.adjustment => 'تسوية',
    FinancialTransactionType.reversal => 'عكس قيد',
  };
}

/// Unused-import guard: keeps [Uint8List] visible for future image handling.
typedef StatementPdfBytes = Uint8List;
