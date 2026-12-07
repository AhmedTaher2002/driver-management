import 'package:fleet_system/database/app_database.dart';
import 'package:fleet_system/domain/enums.dart';
import 'package:fleet_system/services/tracking/mileage_report.dart';
import 'package:flutter_test/flutter_test.dart';

Trip trip({
  required String id,
  required String vehicleId,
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
  tripPriceMinor: 0,
  currency: 'EGP',
  status: status,
  hasDetectionUncertainty: false,
  createdAt: 0,
  updatedAt: 0,
  version: 1,
);

void main() {
  final from = DateTime.utc(2026, 11, 28);
  final to = DateTime.utc(2026, 12, 5, 23, 59);
  const labels = {'v1': 'ABC-123', 'v2': 'XYZ-999'};

  test('adds the distance of the trips that actually happened', () {
    final report = MileageReport.build(
      trips: [
        trip(
          id: 't1',
          vehicleId: 'v1',
          meters: 120000,
          start: DateTime.utc(2026, 12, 4, 8),
        ),
        trip(
          id: 't2',
          vehicleId: 'v1',
          meters: 80000,
          start: DateTime.utc(2026, 12, 4, 15),
        ),
        trip(
          id: 't3',
          vehicleId: 'v2',
          meters: 45000,
          start: DateTime.utc(2026, 12, 5, 9),
        ),
      ],
      vehicleLabels: labels,
      from: from,
      to: to,
    );

    expect(report.vehicles, hasLength(2));
    final first = report.vehicles.first;
    expect(first.label, 'ABC-123');
    expect(first.totalMeters, 200000);
    expect(first.tripCount, 2);
    expect(first.days, hasLength(1), reason: 'both trips were the same day');
    expect(first.days.single.meters, 200000);
    expect(report.totalMeters, 245000);
    expect(report.totalTrips, 3);
  });

  test('drafts, rejected and cancelled trips are not distance driven', () {
    final report = MileageReport.build(
      trips: [
        trip(
          id: 't1',
          vehicleId: 'v1',
          meters: 100000,
          start: DateTime.utc(2026, 12, 4, 8),
          status: TripStatus.rejected,
        ),
        trip(
          id: 't2',
          vehicleId: 'v1',
          meters: 50000,
          start: DateTime.utc(2026, 12, 4, 9),
          status: TripStatus.cancelled,
        ),
        trip(
          id: 't3',
          vehicleId: 'v1',
          meters: 20000,
          start: DateTime.utc(2026, 12, 4, 10),
          status: TripStatus.draft,
        ),
      ],
      vehicleLabels: labels,
      from: from,
      to: to,
    );

    expect(report.isEmpty, isTrue);
    expect(report.totalMeters, 0);
  });

  test('a pending trip still counts, it happened on the road', () {
    final report = MileageReport.build(
      trips: [
        trip(
          id: 't1',
          vehicleId: 'v1',
          meters: 30000,
          start: DateTime.utc(2026, 12, 4, 8),
          status: TripStatus.pendingReview,
        ),
      ],
      vehicleLabels: labels,
      from: from,
      to: to,
    );

    expect(report.totalMeters, 30000);
  });

  test('trips outside the period are left out', () {
    final report = MileageReport.build(
      trips: [
        trip(
          id: 'old',
          vehicleId: 'v1',
          meters: 90000,
          start: DateTime.utc(2026, 11, 20, 8),
        ),
      ],
      vehicleLabels: labels,
      from: from,
      to: to,
    );

    expect(report.isEmpty, isTrue);
  });

  test('an unknown vehicle falls back to its id', () {
    final report = MileageReport.build(
      trips: [
        trip(
          id: 't1',
          vehicleId: 'v9',
          meters: 1000,
          start: DateTime.utc(2026, 12, 4, 8),
        ),
      ],
      vehicleLabels: labels,
      from: from,
      to: to,
    );

    expect(report.vehicles.single.label, 'v9');
  });
}
