import 'package:fleet_system/database/app_database.dart';
import 'package:fleet_system/domain/enums.dart';
import 'package:fleet_system/services/export/csv_export_service.dart';
import 'package:fleet_system/services/reports/vehicle_reports.dart';
import 'package:flutter_test/flutter_test.dart';

Trip trip({
  required String id,
  required String vehicleId,
  required int priceMinor,
  required int meters,
  required DateTime start,
  TripStatus status = TripStatus.approved,
}) => Trip(
  id: id,
  tripNumber: id,
  vehicleId: vehicleId,
  tripSource: TripSource.driverManual,
  startTime: start.toUtc().millisecondsSinceEpoch,
  tripDate: start.toUtc().millisecondsSinceEpoch,
  distanceMeters: meters,
  tripPriceMinor: priceMinor,
  currency: 'EGP',
  status: status,
  hasDetectionUncertainty: false,
  createdAt: 0,
  updatedAt: 0,
  version: 1,
);

FuelRecord fuel({
  required String id,
  required String vehicleId,
  required int litresMilli,
  required int costMinor,
  required DateTime date,
  ApprovalStatus status = ApprovalStatus.approved,
}) => FuelRecord(
  id: id,
  vehicleId: vehicleId,
  fuelDate: date.toUtc().millisecondsSinceEpoch,
  quantityMilliLitres: litresMilli,
  pricePerLitreMinor: litresMilli == 0
      ? 0
      : (costMinor * 1000 / litresMilli).round(),
  totalCostMinor: costMinor,
  currency: 'EGP',
  approvalStatus: status,
  createdAt: 0,
  updatedAt: 0,
);

MaintenanceRecord maintenance({
  required String id,
  required String vehicleId,
  required int costMinor,
  required DateTime at,
  ApprovalStatus status = ApprovalStatus.approved,
}) => MaintenanceRecord(
  id: id,
  vehicleId: vehicleId,
  type: MaintenanceType.oilChange,
  occurredAt: at.toUtc().millisecondsSinceEpoch,
  costMinor: costMinor,
  currency: 'EGP',
  approvalStatus: status,
  createdAt: 0,
  updatedAt: 0,
  version: 1,
);

Expense expense({
  required String id,
  required String vehicleId,
  required int amountMinor,
  required DateTime date,
  ApprovalStatus status = ApprovalStatus.approved,
}) => Expense(
  id: id,
  vehicleId: vehicleId,
  category: ExpenseCategory.food,
  amountMinor: amountMinor,
  currency: 'EGP',
  expenseDate: date.toUtc().millisecondsSinceEpoch,
  approvalStatus: status,
  createdAt: 0,
  updatedAt: 0,
  version: 1,
);

void main() {
  final from = DateTime.utc(2026, 11, 5);
  final to = DateTime.utc(2026, 12, 5, 23, 59);
  final inside = DateTime.utc(2026, 11, 20, 9);
  final outside = DateTime.utc(2026, 10, 20, 9);
  const labels = {'v1': 'ABC-123', 'v2': 'XYZ-999'};

  group('vehicle performance', () {
    test('counts approved trips only', () {
      final report = VehiclePerformanceReport.build(
        from: from,
        to: to,
        trips: [
          trip(
            id: 't1',
            vehicleId: 'v1',
            priceMinor: 50000,
            meters: 100000,
            start: inside,
          ),
          trip(
            id: 't2',
            vehicleId: 'v1',
            priceMinor: 30000,
            meters: 60000,
            start: inside,
            status: TripStatus.pendingReview,
          ),
          trip(
            id: 't3',
            vehicleId: 'v1',
            priceMinor: 20000,
            meters: 40000,
            start: inside,
            status: TripStatus.rejected,
          ),
          trip(
            id: 't4',
            vehicleId: 'v1',
            priceMinor: 90000,
            meters: 50000,
            start: outside,
          ),
        ],
        fuel: const [],
        maintenance: const [],
        expenses: const [],
        vehicleLabels: labels,
      );

      final vehicle = report.vehicles.single;
      expect(vehicle.label, 'ABC-123');
      expect(vehicle.trips, 1);
      expect(vehicle.revenueMinor, 50000);
      expect(vehicle.distanceMeters, 100000);
      expect(vehicle.averageTripPriceMinor, 50000);
    });

    test('counts approved fuel, maintenance and expenses only', () {
      final report = VehiclePerformanceReport.build(
        from: from,
        to: to,
        trips: [
          trip(
            id: 't1',
            vehicleId: 'v1',
            priceMinor: 100000,
            meters: 200000,
            start: inside,
          ),
        ],
        fuel: [
          fuel(
            id: 'f1',
            vehicleId: 'v1',
            litresMilli: 40000,
            costMinor: 50000,
            date: inside,
          ),
          fuel(
            id: 'f2',
            vehicleId: 'v1',
            litresMilli: 10000,
            costMinor: 20000,
            date: inside,
            status: ApprovalStatus.pending,
          ),
        ],
        maintenance: [
          maintenance(id: 'm1', vehicleId: 'v1', costMinor: 30000, at: inside),
          maintenance(
            id: 'm2',
            vehicleId: 'v1',
            costMinor: 70000,
            at: inside,
            status: ApprovalStatus.rejected,
          ),
        ],
        expenses: [
          expense(id: 'e1', vehicleId: 'v1', amountMinor: 5000, date: inside),
        ],
        vehicleLabels: labels,
      );

      final vehicle = report.vehicles.single;
      expect(vehicle.fuelMinor, 50000);
      expect(vehicle.maintenanceMinor, 30000);
      expect(vehicle.otherExpensesMinor, 5000);
      expect(vehicle.expensesMinor, 85000);
      expect(vehicle.netMinor, 15000);
      expect(report.netMinor, 15000);
      expect(report.revenueMinor, 100000);
      expect(report.expensesMinor, 85000);
    });

    test('rounds the average trip price to the piastre', () {
      final report = VehiclePerformanceReport.build(
        from: from,
        to: to,
        trips: [
          trip(
            id: 't1',
            vehicleId: 'v1',
            priceMinor: 1000,
            meters: 1000,
            start: inside,
          ),
          trip(
            id: 't2',
            vehicleId: 'v1',
            priceMinor: 1001,
            meters: 1000,
            start: inside,
          ),
          trip(
            id: 't3',
            vehicleId: 'v1',
            priceMinor: 1001,
            meters: 1000,
            start: inside,
          ),
        ],
        fuel: const [],
        maintenance: const [],
        expenses: const [],
        vehicleLabels: labels,
      );

      expect(report.vehicles.single.averageTripPriceMinor, 1001);
    });

    test('one row per vehicle, biggest revenue first', () {
      final report = VehiclePerformanceReport.build(
        from: from,
        to: to,
        trips: [
          trip(
            id: 't1',
            vehicleId: 'v1',
            priceMinor: 10000,
            meters: 1000,
            start: inside,
          ),
          trip(
            id: 't2',
            vehicleId: 'v2',
            priceMinor: 90000,
            meters: 2000,
            start: inside,
          ),
        ],
        fuel: const [],
        maintenance: const [],
        expenses: const [],
        vehicleLabels: labels,
      );

      expect(report.vehicles.map((v) => v.vehicleId), ['v2', 'v1']);
    });
  });

  group('fuel use', () {
    test('litres, km per litre, cost per km and price per litre', () {
      final report = FuelUsageReport.build(
        from: from,
        to: to,
        trips: [
          trip(
            id: 't1',
            vehicleId: 'v1',
            priceMinor: 0,
            meters: 400000,
            start: inside,
          ),
        ],
        fuel: [
          fuel(
            id: 'f1',
            vehicleId: 'v1',
            litresMilli: 50000,
            costMinor: 100000,
            date: inside,
          ),
        ],
        vehicleLabels: labels,
      );

      final vehicle = report.vehicles.single;
      expect(vehicle.litres, 50);
      expect(vehicle.costMinor, 100000);
      expect(vehicle.kmPerLitre, closeTo(8, 0.001));
      expect(vehicle.costPerKmMinor, 250);
      expect(vehicle.pricePerLitreMinor, 2000);
    });

    test('unapproved fill-ups are not consumption', () {
      final report = FuelUsageReport.build(
        from: from,
        to: to,
        trips: const [],
        fuel: [
          fuel(
            id: 'f1',
            vehicleId: 'v1',
            litresMilli: 50000,
            costMinor: 100000,
            date: inside,
            status: ApprovalStatus.pending,
          ),
        ],
        vehicleLabels: labels,
      );

      expect(report.isEmpty, isTrue);
      expect(report.litresMilli, 0);
    });

    test('an empty vehicle does not read as zero consumption', () {
      final report = FuelUsageReport.build(
        from: from,
        to: to,
        trips: const [],
        fuel: [
          fuel(
            id: 'f1',
            vehicleId: 'v1',
            litresMilli: 50000,
            costMinor: 100000,
            date: inside,
          ),
        ],
        vehicleLabels: labels,
      );

      expect(report.vehicles.single.kmPerLitre, isNull);
      expect(report.vehicles.single.costPerKmMinor, isNull);
    });
  });

  group('period comparison', () {
    VehiclePerformanceReport reportWith(int revenue, int meters) =>
        VehiclePerformanceReport.build(
          from: from,
          to: to,
          trips: [
            trip(
              id: 't',
              vehicleId: 'v1',
              priceMinor: revenue,
              meters: meters,
              start: inside,
            ),
          ],
          fuel: const [],
          maintenance: const [],
          expenses: const [],
          vehicleLabels: labels,
        );

    test('reports the change against the period before', () {
      final comparison = PeriodComparison.compare(
        current: reportWith(150000, 300000),
        previous: reportWith(100000, 200000),
      );

      final change = comparison.changes.single;
      expect(change.revenueDelta, 50000);
      expect(change.distanceDelta, 100000);
      expect(change.revenuePercent, 50);
      expect(change.distancePercent, 50);
      expect(comparison.revenueDelta, 50000);
    });

    test('a vehicle with no history has no percentage', () {
      final comparison = PeriodComparison.compare(
        current: reportWith(150000, 300000),
        previous: VehiclePerformanceReport.build(
          from: from,
          to: to,
          trips: const [],
          fuel: const [],
          maintenance: const [],
          expenses: const [],
          vehicleLabels: labels,
        ),
      );

      final change = comparison.changes.single;
      expect(change.revenuePercent, isNull);
      expect(change.previous.revenueMinor, 0);
      expect(change.current.revenueMinor, 150000);
    });
  });

  group('CSV', () {
    test('the performance CSV lists each vehicle and the totals', () {
      final report = VehiclePerformanceReport.build(
        from: from,
        to: to,
        trips: [
          trip(
            id: 't1',
            vehicleId: 'v1',
            priceMinor: 100000,
            meters: 200000,
            start: inside,
          ),
        ],
        fuel: [
          fuel(
            id: 'f1',
            vehicleId: 'v1',
            litresMilli: 40000,
            costMinor: 50000,
            date: inside,
          ),
        ],
        maintenance: const [],
        expenses: const [],
        vehicleLabels: labels,
      );

      final csv = CsvExportService.buildVehiclePerformanceCsv(report);
      final lines = csv.split('\n');

      expect(lines.first, contains('أداء العربيات'));
      expect(csv, contains('ABC-123'));
      expect(csv, contains('200.0'));
      expect(csv, contains('1000.00'));
      expect(csv, contains('الإجمالي'));
    });

    test('the fuel CSV shows a dash when there is nothing to divide', () {
      final report = FuelUsageReport.build(
        from: from,
        to: to,
        trips: const [],
        fuel: [
          fuel(
            id: 'f1',
            vehicleId: 'v1',
            litresMilli: 40000,
            costMinor: 50000,
            date: inside,
          ),
        ],
        vehicleLabels: labels,
      );

      final csv = CsvExportService.buildFuelUsageCsv(report);
      expect(csv, contains('استهلاك الجاز'));
      expect(csv, contains('40.0'));
      expect(csv, contains('-'));
    });

    test('the comparison CSV carries the percentages', () {
      final current = VehiclePerformanceReport.build(
        from: from,
        to: to,
        trips: [
          trip(
            id: 't1',
            vehicleId: 'v1',
            priceMinor: 150000,
            meters: 300000,
            start: inside,
          ),
        ],
        fuel: const [],
        maintenance: const [],
        expenses: const [],
        vehicleLabels: labels,
      );
      final previous = VehiclePerformanceReport.build(
        from: from,
        to: to,
        trips: [
          trip(
            id: 't2',
            vehicleId: 'v1',
            priceMinor: 100000,
            meters: 200000,
            start: inside,
          ),
        ],
        fuel: const [],
        maintenance: const [],
        expenses: const [],
        vehicleLabels: labels,
      );

      final csv = CsvExportService.buildPeriodComparisonCsv(
        PeriodComparison.compare(current: current, previous: previous),
      );

      expect(csv, contains('مقارنة فترة بفترة'));
      expect(csv, contains('50%'));
      expect(csv, contains('ABC-123'));
    });
  });
}
