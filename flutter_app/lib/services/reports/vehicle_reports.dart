import '../../database/app_database.dart';
import '../../domain/enums.dart';
import '../finance/vehicle_account.dart';

bool _inRange(int milliseconds, DateTime from, DateTime to) {
  final at = DateTime.fromMillisecondsSinceEpoch(milliseconds, isUtc: true);
  return !at.isBefore(from) && !at.isAfter(to);
}

/// How one vehicle did in a period: distance, trips, money in and money out.
///
/// Only approved trips and approved fuel, maintenance and expenses count. What
/// a driver records is a claim until the owner approves it, so an unapproved
/// claim must never appear in a report the owner reads.
class VehiclePerformance {
  const VehiclePerformance({
    required this.vehicleId,
    required this.label,
    required this.distanceMeters,
    required this.trips,
    required this.revenueMinor,
    required this.fuelMinor,
    required this.maintenanceMinor,
    required this.otherExpensesMinor,
    this.currency = 'EGP',
  });

  final String vehicleId;
  final String label;
  final int distanceMeters;
  final int trips;
  final int revenueMinor;
  final int fuelMinor;
  final int maintenanceMinor;
  final int otherExpensesMinor;
  final String currency;

  int get expensesMinor => fuelMinor + maintenanceMinor + otherExpensesMinor;

  /// إيراد الرحلات ناقص المصاريف المعتمدة.
  int get netMinor => revenueMinor - expensesMinor;

  /// متوسط سعر الرحلة, rounded to the minor unit.
  int get averageTripPriceMinor =>
      trips == 0 ? 0 : (revenueMinor / trips).round();
}

class VehiclePerformanceReport {
  const VehiclePerformanceReport({
    required this.from,
    required this.to,
    required this.vehicles,
  });

  final DateTime from;
  final DateTime to;
  final List<VehiclePerformance> vehicles;

  int get distanceMeters =>
      vehicles.fold<int>(0, (sum, vehicle) => sum + vehicle.distanceMeters);
  int get trips => vehicles.fold<int>(0, (sum, vehicle) => sum + vehicle.trips);
  int get revenueMinor =>
      vehicles.fold<int>(0, (sum, vehicle) => sum + vehicle.revenueMinor);
  int get expensesMinor =>
      vehicles.fold<int>(0, (sum, vehicle) => sum + vehicle.expensesMinor);
  int get netMinor =>
      vehicles.fold<int>(0, (sum, vehicle) => sum + vehicle.netMinor);

  bool get isEmpty => vehicles.isEmpty;

  static VehiclePerformanceReport build({
    required DateTime from,
    required DateTime to,
    required List<Trip> trips,
    required List<FuelRecord> fuel,
    required List<MaintenanceRecord> maintenance,
    required List<Expense> expenses,
    required Map<String, String> vehicleLabels,
  }) {
    final distance = <String, int>{};
    final tripCount = <String, int>{};
    final revenue = <String, int>{};
    final fuelCost = <String, int>{};
    final maintenanceCost = <String, int>{};
    final otherCost = <String, int>{};
    var currency = 'EGP';

    void add(Map<String, int> map, String key, int amount) {
      map[key] = (map[key] ?? 0) + amount;
    }

    for (final trip in trips) {
      if (trip.status != TripStatus.approved) continue;
      if (!_inRange(trip.startTime, from, to)) continue;
      currency = trip.currency;
      add(distance, trip.vehicleId, trip.distanceMeters);
      add(tripCount, trip.vehicleId, 1);
      add(revenue, trip.vehicleId, trip.tripPriceMinor);
    }
    for (final record in fuel) {
      final vehicleId = record.vehicleId;
      if (vehicleId == null) continue;
      if (!countsInOwnerAccount(record.approvalStatus)) continue;
      if (!_inRange(record.fuelDate, from, to)) continue;
      currency = record.currency;
      add(fuelCost, vehicleId, record.totalCostMinor);
    }
    for (final record in maintenance) {
      final vehicleId = record.vehicleId;
      if (vehicleId == null) continue;
      if (!countsInOwnerAccount(record.approvalStatus)) continue;
      if (!_inRange(record.occurredAt, from, to)) continue;
      currency = record.currency;
      add(maintenanceCost, vehicleId, record.costMinor);
    }
    for (final expense in expenses) {
      final vehicleId = expense.vehicleId;
      if (vehicleId == null) continue;
      if (!countsInOwnerAccount(expense.approvalStatus)) continue;
      if (!_inRange(expense.expenseDate, from, to)) continue;
      currency = expense.currency;
      add(otherCost, vehicleId, expense.amountMinor);
    }

    final vehicleIds = <String>{
      ...distance.keys,
      ...revenue.keys,
      ...fuelCost.keys,
      ...maintenanceCost.keys,
      ...otherCost.keys,
    };
    final rows = [
      for (final vehicleId in vehicleIds)
        VehiclePerformance(
          vehicleId: vehicleId,
          label: vehicleLabels[vehicleId] ?? vehicleId,
          distanceMeters: distance[vehicleId] ?? 0,
          trips: tripCount[vehicleId] ?? 0,
          revenueMinor: revenue[vehicleId] ?? 0,
          fuelMinor: fuelCost[vehicleId] ?? 0,
          maintenanceMinor: maintenanceCost[vehicleId] ?? 0,
          otherExpensesMinor: otherCost[vehicleId] ?? 0,
          currency: currency,
        ),
    ]..sort((a, b) => b.revenueMinor.compareTo(a.revenueMinor));

    return VehiclePerformanceReport(from: from, to: to, vehicles: rows);
  }
}

/// What one vehicle burned and what that cost per kilometre.
class VehicleFuelUsage {
  const VehicleFuelUsage({
    required this.vehicleId,
    required this.label,
    required this.litresMilli,
    required this.costMinor,
    required this.distanceMeters,
    this.currency = 'EGP',
  });

  final String vehicleId;
  final String label;

  /// Litres in thousandths, integer arithmetic only.
  final int litresMilli;
  final int costMinor;
  final int distanceMeters;
  final String currency;

  double get litres => litresMilli / 1000;

  /// كم لكل لتر. Null when the vehicle has no approved fuel or no distance, so
  /// an empty vehicle never reads as zero consumption.
  double? get kmPerLitre => litresMilli == 0 || distanceMeters == 0
      ? null
      : distanceMeters / litresMilli;

  /// تكلفة الكيلومتر in minor units. Null when the vehicle drove nothing.
  int? get costPerKmMinor =>
      distanceMeters == 0 ? null : (costMinor * 1000 / distanceMeters).round();

  /// Cost of a litre in minor units. Null when no fuel was recorded.
  int? get pricePerLitreMinor =>
      litresMilli == 0 ? null : (costMinor * 1000 / litresMilli).round();
}

class FuelUsageReport {
  const FuelUsageReport({
    required this.from,
    required this.to,
    required this.vehicles,
  });

  final DateTime from;
  final DateTime to;
  final List<VehicleFuelUsage> vehicles;

  int get litresMilli =>
      vehicles.fold<int>(0, (sum, vehicle) => sum + vehicle.litresMilli);
  int get costMinor =>
      vehicles.fold<int>(0, (sum, vehicle) => sum + vehicle.costMinor);
  int get distanceMeters =>
      vehicles.fold<int>(0, (sum, vehicle) => sum + vehicle.distanceMeters);

  double? get kmPerLitre => litresMilli == 0 || distanceMeters == 0
      ? null
      : distanceMeters / litresMilli;

  int? get costPerKmMinor =>
      distanceMeters == 0 ? null : (costMinor * 1000 / distanceMeters).round();

  bool get isEmpty => vehicles.isEmpty;

  static FuelUsageReport build({
    required DateTime from,
    required DateTime to,
    required List<Trip> trips,
    required List<FuelRecord> fuel,
    required Map<String, String> vehicleLabels,
  }) {
    final litres = <String, int>{};
    final cost = <String, int>{};
    final distance = <String, int>{};
    var currency = 'EGP';

    for (final record in fuel) {
      final vehicleId = record.vehicleId;
      if (vehicleId == null) continue;
      if (!countsInOwnerAccount(record.approvalStatus)) continue;
      if (!_inRange(record.fuelDate, from, to)) continue;
      currency = record.currency;
      litres[vehicleId] = (litres[vehicleId] ?? 0) + record.quantityMilliLitres;
      cost[vehicleId] = (cost[vehicleId] ?? 0) + record.totalCostMinor;
    }
    for (final trip in trips) {
      if (trip.status != TripStatus.approved) continue;
      if (!_inRange(trip.startTime, from, to)) continue;
      distance[trip.vehicleId] =
          (distance[trip.vehicleId] ?? 0) + trip.distanceMeters;
    }

    final vehicleIds = <String>{...litres.keys, ...distance.keys};
    final rows = [
      for (final vehicleId in vehicleIds)
        VehicleFuelUsage(
          vehicleId: vehicleId,
          label: vehicleLabels[vehicleId] ?? vehicleId,
          litresMilli: litres[vehicleId] ?? 0,
          costMinor: cost[vehicleId] ?? 0,
          distanceMeters: distance[vehicleId] ?? 0,
          currency: currency,
        ),
    ]..sort((a, b) => b.costMinor.compareTo(a.costMinor));

    return FuelUsageReport(from: from, to: to, vehicles: rows);
  }
}

/// One vehicle, this period against the one before it.
class VehiclePeriodChange {
  const VehiclePeriodChange({
    required this.vehicleId,
    required this.label,
    required this.current,
    required this.previous,
  });

  final String vehicleId;
  final String label;
  final VehiclePerformance current;
  final VehiclePerformance previous;

  int get distanceDelta => current.distanceMeters - previous.distanceMeters;
  int get revenueDelta => current.revenueMinor - previous.revenueMinor;
  int get netDelta => current.netMinor - previous.netMinor;
  int get tripsDelta => current.trips - previous.trips;

  int? get distancePercent =>
      _percent(current.distanceMeters, previous.distanceMeters);
  int? get revenuePercent =>
      _percent(current.revenueMinor, previous.revenueMinor);
  int? get netPercent => _percent(current.netMinor, previous.netMinor);

  /// Percent change, or null when there is nothing to compare against.
  static int? _percent(int current, int previous) =>
      previous == 0 ? null : ((current - previous) * 100 / previous).round();
}

/// Period against the period before it, vehicle by vehicle.
class PeriodComparison {
  const PeriodComparison({
    required this.current,
    required this.previous,
    required this.changes,
  });

  final VehiclePerformanceReport current;
  final VehiclePerformanceReport previous;
  final List<VehiclePeriodChange> changes;

  int get revenueDelta => current.revenueMinor - previous.revenueMinor;
  int get netDelta => current.netMinor - previous.netMinor;
  int get distanceDelta => current.distanceMeters - previous.distanceMeters;

  static PeriodComparison compare({
    required VehiclePerformanceReport current,
    required VehiclePerformanceReport previous,
  }) {
    final previousByVehicle = {
      for (final vehicle in previous.vehicles) vehicle.vehicleId: vehicle,
    };
    final currentByVehicle = {
      for (final vehicle in current.vehicles) vehicle.vehicleId: vehicle,
    };
    final vehicleIds = <String>{
      ...currentByVehicle.keys,
      ...previousByVehicle.keys,
    };
    final changes = <VehiclePeriodChange>[];
    for (final vehicleId in vehicleIds) {
      final now = currentByVehicle[vehicleId];
      final before = previousByVehicle[vehicleId];
      changes.add(
        VehiclePeriodChange(
          vehicleId: vehicleId,
          label: now?.label ?? before?.label ?? vehicleId,
          current:
              now ??
              VehiclePerformance(
                vehicleId: vehicleId,
                label: before?.label ?? vehicleId,
                distanceMeters: 0,
                trips: 0,
                revenueMinor: 0,
                fuelMinor: 0,
                maintenanceMinor: 0,
                otherExpensesMinor: 0,
              ),
          previous:
              before ??
              VehiclePerformance(
                vehicleId: vehicleId,
                label: now?.label ?? vehicleId,
                distanceMeters: 0,
                trips: 0,
                revenueMinor: 0,
                fuelMinor: 0,
                maintenanceMinor: 0,
                otherExpensesMinor: 0,
              ),
        ),
      );
    }
    changes.sort(
      (a, b) => b.current.revenueMinor.compareTo(a.current.revenueMinor),
    );
    return PeriodComparison(
      current: current,
      previous: previous,
      changes: changes,
    );
  }
}
