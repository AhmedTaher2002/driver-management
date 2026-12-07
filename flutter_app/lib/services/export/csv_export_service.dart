import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../data/repositories/driver_statement_repository.dart';
import '../finance/settlement.dart';
import '../reports/vehicle_reports.dart';

/// CSV for statements and settlements.
///
/// UTF-8 with a byte order mark, because that is what makes Excel show Arabic
/// correctly. No new dependency, and nothing needs a network: the file is
/// written on the device and handed to the share sheet.
class CsvExportService {
  const CsvExportService();

  /// Excel treats a comma-separated file without a BOM as the system code page,
  /// which mangles Arabic.
  static const List<int> utf8Bom = [0xEF, 0xBB, 0xBF];

  static String escape(String value) {
    final needsQuotes =
        value.contains(',') ||
        value.contains('"') ||
        value.contains('\n') ||
        value.contains('\r');
    if (!needsQuotes) return value;
    return '"${value.replaceAll('"', '""')}"';
  }

  static String _row(List<Object?> cells) =>
      cells.map((cell) => escape(cell?.toString() ?? '')).join(',');

  static String _money(int minor) => (minor / 100).toStringAsFixed(2);

  static String _day(DateTime at) =>
      at.toUtc().toIso8601String().substring(0, 10);

  /// One driver's statement: every trip, then the period totals.
  static String buildStatementCsv({
    required String driverName,
    required DriverStatement statement,
  }) {
    final rows = <String>[
      _row(['كشف حساب السواق', driverName]),
      _row(['من', _day(statement.from), 'إلى', _day(statement.to)]),
      '',
      _row(['الرحلات']),
      _row(['رقم الرحلة', 'التاريخ', 'العمولة', 'الحالة']),
      for (final trip in statement.trips)
        _row([
          trip.tripNumber,
          _day(
            DateTime.fromMillisecondsSinceEpoch(trip.startTime, isUtc: true),
          ),
          _money(trip.commissionAmountMinor ?? 0),
          trip.settledAt == null ? 'غير مدفوعة' : 'مدفوعة',
        ]),
      '',
      _row(['الإجماليات']),
      _row(['إجمالي العمولة', _money(statement.commissionMinor)]),
      _row(['المدفوع من الفترة', _money(statement.settledMinor)]),
      _row(['المستحق', _money(statement.dueMinor)]),
      _row(['الدفعات', _money(statement.paymentsMinor)]),
      _row(['السلف', _money(statement.advancesMinor)]),
      _row(['الخصومات', _money(statement.deductionsMinor)]),
      _row(['المكافآت', _money(statement.bonusesMinor)]),
      _row(['الرصيد', _money(statement.balanceMinor)]),
    ];
    return rows.join('\n');
  }

  /// The settlement: one line per vehicle, then the totals, then the drivers.
  static String buildSettlementCsv({
    required SettlementReport report,
    required Map<String, String> vehicleNames,
    required Map<String, String> driverNames,
  }) {
    final rows = <String>[
      _row(['تصفية', _day(report.from), 'إلى', _day(report.to)]),
      '',
      _row([
        'العربية',
        'إيراد النقل',
        'الجاز',
        'الصيانة',
        'كروت البوابات',
        'باقي المصاريف',
        'صافي دخل العربية',
        'العمولة',
        'صافي صاحب العربية',
      ]),
      for (final vehicle in report.vehicles)
        _row([
          vehicleNames[vehicle.vehicleId] ?? vehicle.vehicleId,
          _money(vehicle.revenueMinor),
          _money(vehicle.fuelMinor),
          _money(vehicle.maintenanceMinor),
          _money(vehicle.tollCardsMinor),
          _money(vehicle.otherExpensesMinor),
          _money(vehicle.vehicleNetMinor),
          _money(vehicle.commissionMinor),
          _money(vehicle.ownerNetMinor),
        ]),
      _row([
        'الإجمالي',
        _money(report.revenueMinor),
        _money(report.vehicles.fold<int>(0, (sum, v) => sum + v.fuelMinor)),
        _money(
          report.vehicles.fold<int>(0, (sum, v) => sum + v.maintenanceMinor),
        ),
        _money(
          report.vehicles.fold<int>(0, (sum, v) => sum + v.tollCardsMinor),
        ),
        _money(
          report.vehicles.fold<int>(0, (sum, v) => sum + v.otherExpensesMinor),
        ),
        _money(report.vehicleNetMinor),
        _money(report.commissionMinor),
        _money(report.ownerNetMinor),
      ]),
      '',
      _row(['السواقين']),
      _row(['السواق', 'عدد الرحلات', 'صافي دخل السواق']),
      for (final driver in report.drivers)
        _row([
          driverNames[driver.driverId] ?? driver.driverId,
          driver.tripCount,
          _money(driver.commissionMinor),
        ]),
      _row(['الإجمالي', '', _money(report.driversNetMinor)]),
    ];
    return rows.join('\n');
  }

  static String _km(int meters) => (meters / 1000).toStringAsFixed(1);

  /// أداء كل عربية: مسافة، رحلات، إيراد، مصاريف، صافي، متوسط سعر الرحلة.
  static String buildVehiclePerformanceCsv(VehiclePerformanceReport report) {
    final rows = <String>[
      _row(['أداء العربيات', _day(report.from), 'إلى', _day(report.to)]),
      '',
      _row([
        'العربية',
        'المسافة (كم)',
        'عدد الرحلات',
        'الإيراد',
        'الجاز',
        'الصيانة',
        'باقي المصاريف',
        'إجمالي المصاريف',
        'الصافي',
        'متوسط سعر الرحلة',
      ]),
      for (final vehicle in report.vehicles)
        _row([
          vehicle.label,
          _km(vehicle.distanceMeters),
          vehicle.trips,
          _money(vehicle.revenueMinor),
          _money(vehicle.fuelMinor),
          _money(vehicle.maintenanceMinor),
          _money(vehicle.otherExpensesMinor),
          _money(vehicle.expensesMinor),
          _money(vehicle.netMinor),
          _money(vehicle.averageTripPriceMinor),
        ]),
      '',
      _row([
        'الإجمالي',
        _km(report.distanceMeters),
        report.trips,
        _money(report.revenueMinor),
        '',
        '',
        '',
        _money(report.expensesMinor),
        _money(report.netMinor),
        '',
      ]),
    ];
    return rows.join('\n');
  }

  /// استهلاك الجاز: لترات، تكلفة، كم لكل لتر، تكلفة الكيلومتر.
  static String buildFuelUsageCsv(FuelUsageReport report) {
    final rows = <String>[
      _row(['استهلاك الجاز', _day(report.from), 'إلى', _day(report.to)]),
      '',
      _row([
        'العربية',
        'اللترات',
        'تكلفة الجاز',
        'المسافة (كم)',
        'كم/لتر',
        'سعر اللتر',
        'تكلفة الكيلومتر',
      ]),
      for (final vehicle in report.vehicles)
        _row([
          vehicle.label,
          vehicle.litres.toStringAsFixed(1),
          _money(vehicle.costMinor),
          _km(vehicle.distanceMeters),
          vehicle.kmPerLitre?.toStringAsFixed(2) ?? '-',
          vehicle.pricePerLitreMinor == null
              ? '-'
              : _money(vehicle.pricePerLitreMinor!),
          vehicle.costPerKmMinor == null
              ? '-'
              : _money(vehicle.costPerKmMinor!),
        ]),
      '',
      _row([
        'الإجمالي',
        (report.litresMilli / 1000).toStringAsFixed(1),
        _money(report.costMinor),
        _km(report.distanceMeters),
        report.kmPerLitre?.toStringAsFixed(2) ?? '-',
        '',
        report.costPerKmMinor == null ? '-' : _money(report.costPerKmMinor!),
      ]),
    ];
    return rows.join('\n');
  }

  /// الفترة الحالية مقابل الفترة اللي قبلها.
  static String buildPeriodComparisonCsv(PeriodComparison comparison) {
    String percent(int? value) => value == null ? '-' : '$value%';
    final rows = <String>[
      _row([
        'مقارنة فترة بفترة',
        _day(comparison.current.from),
        'إلى',
        _day(comparison.current.to),
        'مقابل',
        _day(comparison.previous.from),
        'إلى',
        _day(comparison.previous.to),
      ]),
      '',
      _row([
        'العربية',
        'المسافة الحالية',
        'المسافة السابقة',
        'فرق المسافة',
        '%',
        'الإيراد الحالي',
        'الإيراد السابق',
        'فرق الإيراد',
        '%',
        'الصافي الحالي',
        'الصافي السابق',
        'فرق الصافي',
        '%',
      ]),
      for (final change in comparison.changes)
        _row([
          change.label,
          _km(change.current.distanceMeters),
          _km(change.previous.distanceMeters),
          _km(change.distanceDelta),
          percent(change.distancePercent),
          _money(change.current.revenueMinor),
          _money(change.previous.revenueMinor),
          _money(change.revenueDelta),
          percent(change.revenuePercent),
          _money(change.current.netMinor),
          _money(change.previous.netMinor),
          _money(change.netDelta),
          percent(change.netPercent),
        ]),
    ];
    return rows.join('\n');
  }

  /// Writes the CSV with the BOM. Returns the file so it can be shared.
  Future<File> write({
    required String csv,
    required String fileName,
    Directory? directory,
  }) async {
    final target = directory ?? await getTemporaryDirectory();
    if (!await target.exists()) {
      await target.create(recursive: true);
    }
    final file = File(p.join(target.path, fileName));
    await file.writeAsBytes([...utf8Bom, ...utf8.encode(csv)], flush: true);
    return file;
  }

  Future<void> share(File file, {String? subject}) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'text/csv')],
        subject: subject,
      ),
    );
  }
}
