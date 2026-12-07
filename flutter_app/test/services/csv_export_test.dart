import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fleet_system/data/repositories/driver_statement_repository.dart';
import 'package:fleet_system/database/app_database.dart';
import 'package:fleet_system/domain/enums.dart';
import 'package:fleet_system/services/export/csv_export_service.dart';
import 'package:fleet_system/services/finance/settlement.dart';

Trip trip({
  required String id,
  required int commissionMinor,
  required DateTime start,
  int? settledAt,
}) => Trip(
  id: id,
  tripNumber: 'TRP-$id',
  driverId: 'driver-1',
  vehicleId: 'vehicle-1',
  tripSource: TripSource.driverManual,
  startTime: start.toUtc().millisecondsSinceEpoch,
  tripDate: start.toUtc().millisecondsSinceEpoch,
  distanceMeters: 0,
  tripPriceMinor: 100000,
  currency: 'EGP',
  commissionAmountMinor: commissionMinor,
  status: TripStatus.approved,
  settledAt: settledAt,
  hasDetectionUncertainty: false,
  createdAt: 0,
  updatedAt: 0,
  version: 1,
);

void main() {
  test('fields with commas, quotes and newlines are quoted', () {
    expect(CsvExportService.escape('plain'), 'plain');
    expect(CsvExportService.escape('a,b'), '"a,b"');
    expect(CsvExportService.escape('he said "hi"'), '"he said ""hi"""');
    expect(CsvExportService.escape('line\nbreak'), '"line\nbreak"');
  });

  test('a statement exports every trip and the totals', () {
    final statement = DriverStatement(
      driverId: 'driver-1',
      from: DateTime.utc(2026, 12, 1),
      to: DateTime.utc(2026, 12, 31),
      trips: [
        trip(id: '1', commissionMinor: 20000, start: DateTime.utc(2026, 12, 3)),
        trip(
          id: '2',
          commissionMinor: 10000,
          start: DateTime.utc(2026, 12, 4),
          settledAt: 1,
        ),
      ],
      transactions: const [],
      expenses: const [],
      balanceMinor: -30000,
    );

    final csv = CsvExportService.buildStatementCsv(
      driverName: 'أحمد, السواق',
      statement: statement,
    );

    expect(csv, contains('"أحمد, السواق"'));
    expect(csv, contains('TRP-1'));
    expect(csv, contains('غير مدفوعة'));
    expect(csv, contains('مدفوعة'));
    expect(csv, contains('إجمالي العمولة,300.00'));
    expect(csv, contains('المستحق,200.00'));
    expect(csv, contains('الرصيد,-300.00'));
  });

  test(
    'the file is written with a UTF-8 BOM so Arabic opens in Excel',
    () async {
      final dir = await Directory.systemTemp.createTemp('fleet-csv');
      addTearDown(() => dir.delete(recursive: true));
      const exporter = CsvExportService();

      final file = await exporter.write(
        csv: 'عمود,قيمة\nأ,1',
        fileName: 'test.csv',
        directory: dir,
      );

      final bytes = await file.readAsBytes();
      expect(bytes.sublist(0, 3), CsvExportService.utf8Bom);
      final text = utf8.decode(bytes.sublist(3));
      expect(text, startsWith('عمود,قيمة'));
    },
  );

  test('the settlement exports vehicles, totals and drivers', () {
    final report = SettlementReport(
      from: DateTime.utc(2026, 12, 1),
      to: DateTime.utc(2026, 12, 31),
      vehicles: const [
        VehicleSettlement(
          vehicleId: 'vehicle-1',
          revenueMinor: 100000,
          fuelMinor: 20000,
          maintenanceMinor: 0,
          tollCardsMinor: 5000,
          otherExpensesMinor: 0,
          commissionMinor: 20000,
        ),
      ],
      drivers: const [
        DriverSettlement(
          driverId: 'driver-1',
          commissionMinor: 20000,
          tripCount: 2,
        ),
      ],
    );

    final csv = CsvExportService.buildSettlementCsv(
      report: report,
      vehicleNames: {'vehicle-1': 'Truck ABC-123'},
      driverNames: {'driver-1': 'Driver One'},
    );

    expect(
      csv,
      contains(
        'Truck ABC-123,1000.00,200.00,0.00,50.00,0.00,750.00,200.00,550.00',
      ),
    );
    expect(
      csv,
      contains('الإجمالي,1000.00,200.00,0.00,50.00,0.00,750.00,200.00,550.00'),
    );
    expect(csv, contains('Driver One,2,200.00'));
  });
}
