import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../core/money/money.dart';
import '../finance/vehicle_income.dart';

/// Builds the printable monthly income report for one car.
///
/// The page is the same arithmetic the screen shows, so a printed report and
/// the screen cannot disagree: both read [VehicleIncomeReport].
class VehicleIncomePdfService {
  const VehicleIncomePdfService();

  Future<pw.Document> build({
    required VehicleIncomeReport report,
    required String vehicleName,
  }) async {
    final regular = pw.Font.ttf(
      await rootBundle.load('assets/fonts/Cairo-Regular.ttf'),
    );
    final bold = pw.Font.ttf(
      await rootBundle.load('assets/fonts/Cairo-Bold.ttf'),
    );
    final theme = pw.ThemeData.withFont(base: regular, bold: bold);
    String money(int minor) =>
        Money(minor, report.currency).format(withSymbol: true);
    final month = monthLabel(report.month);

    final doc = pw.Document(
      title: 'صافي دخل العربية - $vehicleName - $month',
      theme: theme,
    );

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        textDirection: pw.TextDirection.rtl,
        margin: const pw.EdgeInsets.all(28),
        build: (context) => [
          pw.Text(
            'صافي دخل العربية',
            style: pw.TextStyle(font: bold, fontSize: 16),
          ),
          pw.SizedBox(height: 6),
          pw.Text(
            vehicleName,
            style: const pw.TextStyle(fontSize: 11),
          ),
          pw.Directionality(
            textDirection: pw.TextDirection.ltr,
            child: pw.Text(
              month,
              style: const pw.TextStyle(fontSize: 11),
            ),
          ),
          pw.SizedBox(height: 16),
          _row(
            'إيراد الرحلات المعتمدة (${report.tripCount})',
            money(report.revenueMinor),
            bold,
          ),
          _row(
            'المصاريف المعتمدة (${report.expenseCount})',
            '- ${money(report.expensesMinor)}',
            bold,
          ),
          _row(
            'عمولات السواق',
            '- ${money(report.commissionMinor)}',
            bold,
          ),
          pw.Divider(),
          _row('صافي دخل العربية', money(report.netMinor), bold),
          pw.SizedBox(height: 10),
          pw.Text(
            'الحساب:',
            style: const pw.TextStyle(fontSize: 10),
          ),
          pw.Directionality(
            textDirection: pw.TextDirection.ltr,
            child: pw.Text(
              '${money(report.revenueMinor)} − '
              '${money(report.expensesMinor)} − '
              '${money(report.commissionMinor)} = ${money(report.netMinor)}',
              style: const pw.TextStyle(fontSize: 10),
            ),
          ),
          if (report.pendingExpensesMinor > 0) ...[
            pw.SizedBox(height: 6),
            pw.Text(
              'مصاريف بانتظار الموافقة (مش داخلة في الصافي): '
              '${money(report.pendingExpensesMinor)}',
              style: const pw.TextStyle(fontSize: 9),
            ),
          ],
        ],
      ),
    );
    return doc;
  }

  pw.Widget _row(String label, String value, pw.Font bold) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 4),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(label, style: pw.TextStyle(font: bold, fontSize: 11)),
          pw.Text(value, style: pw.TextStyle(font: bold, fontSize: 11)),
        ],
      ),
    );
  }

  Future<void> print({
    required VehicleIncomeReport report,
    required String vehicleName,
  }) async {
    final doc = await build(report: report, vehicleName: vehicleName);
    final bytes = await doc.save();
    await Printing.layoutPdf(
      onLayout: (_) async => bytes,
      name: 'vehicle-income-$vehicleName-${monthLabel(report.month)}.pdf',
    );
  }

  Future<File> write({
    required VehicleIncomeReport report,
    required String vehicleName,
    required String path,
  }) async {
    final doc = await build(report: report, vehicleName: vehicleName);
    final file = File(path);
    await file.writeAsBytes(await doc.save());
    return file;
  }
}

/// `2026-12`, the month a report covers.
String monthLabel(DateTime month) =>
    '${month.year}-${month.month.toString().padLeft(2, '0')}';
