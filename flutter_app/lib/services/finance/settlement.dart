import '../../database/app_database.dart';
import '../../domain/enums.dart';
import 'vehicle_account.dart';

/// What one vehicle did in a settlement period.
class VehicleSettlement {
  const VehicleSettlement({
    required this.vehicleId,
    required this.revenueMinor,
    required this.fuelMinor,
    required this.maintenanceMinor,
    required this.tollCardsMinor,
    required this.otherExpensesMinor,
    required this.commissionMinor,
  });

  final String vehicleId;
  final int revenueMinor;
  final int fuelMinor;
  final int maintenanceMinor;
  final int tollCardsMinor;
  final int otherExpensesMinor;
  final int commissionMinor;

  /// Everything the vehicle cost, commission excluded.
  int get expensesMinor =>
      fuelMinor + maintenanceMinor + tollCardsMinor + otherExpensesMinor;

  /// صافي دخل العربية: transport revenue minus the approved expenses.
  int get vehicleNetMinor => revenueMinor - expensesMinor;

  /// صافي دخل صاحب العربية: the vehicle net after the driver's commission.
  int get ownerNetMinor => vehicleNetMinor - commissionMinor;
}

/// What one driver earned in a settlement period.
class DriverSettlement {
  const DriverSettlement({
    required this.driverId,
    required this.commissionMinor,
    required this.tripCount,
  });

  final String driverId;
  final int commissionMinor;
  final int tripCount;
}

/// A settlement for one period, grouped by vehicle and by driver.
class SettlementReport {
  const SettlementReport({
    required this.from,
    required this.to,
    required this.vehicles,
    required this.drivers,
  });

  final DateTime from;
  final DateTime to;
  final List<VehicleSettlement> vehicles;
  final List<DriverSettlement> drivers;

  int get revenueMinor =>
      vehicles.fold<int>(0, (sum, vehicle) => sum + vehicle.revenueMinor);

  int get expensesMinor =>
      vehicles.fold<int>(0, (sum, vehicle) => sum + vehicle.expensesMinor);

  int get commissionMinor =>
      vehicles.fold<int>(0, (sum, vehicle) => sum + vehicle.commissionMinor);

  /// صافي دخل العربية for every vehicle together.
  int get vehicleNetMinor =>
      vehicles.fold<int>(0, (sum, vehicle) => sum + vehicle.vehicleNetMinor);

  /// صافي دخل السواق: every driver's commission.
  int get driversNetMinor =>
      drivers.fold<int>(0, (sum, driver) => sum + driver.commissionMinor);

  /// صافي دخل صاحب العربية for every vehicle together.
  int get ownerNetMinor =>
      vehicles.fold<int>(0, (sum, vehicle) => sum + vehicle.ownerNetMinor);
}

bool _inRange(int milliseconds, DateTime from, DateTime to) {
  final at = DateTime.fromMillisecondsSinceEpoch(milliseconds, isUtc: true);
  return !at.isBefore(from) && !at.isAfter(to);
}

/// Builds the settlement for [from]..[to] from the local records.
///
/// Only approved trips, fuel, maintenance and expenses count. Everything a
/// driver records is a claim until an admin approves it. The formulas live here, in one place.
SettlementReport buildSettlement({
  required DateTime from,
  required DateTime to,
  required List<Trip> trips,
  required List<FuelRecord> fuel,
  required List<MaintenanceRecord> maintenance,
  required List<Expense> expenses,
}) {
  final revenue = <String, int>{};
  final commission = <String, int>{};
  final fuelByVehicle = <String, int>{};
  final maintenanceByVehicle = <String, int>{};
  final tollsByVehicle = <String, int>{};
  final otherByVehicle = <String, int>{};
  final commissionByDriver = <String, int>{};
  final tripsByDriver = <String, int>{};

  void add(Map<String, int> map, String key, int amount) {
    map[key] = (map[key] ?? 0) + amount;
  }

  for (final trip in trips) {
    if (trip.status != TripStatus.approved) continue;
    if (!_inRange(trip.startTime, from, to)) continue;
    add(revenue, trip.vehicleId, trip.tripPriceMinor);
    final cut = trip.commissionAmountMinor ?? 0;
    add(commission, trip.vehicleId, cut);
    final driverId = trip.driverId;
    if (driverId != null && driverId.isNotEmpty) {
      add(commissionByDriver, driverId, cut);
      add(tripsByDriver, driverId, 1);
    }
  }

  for (final record in fuel) {
    final vehicleId = record.vehicleId;
    if (vehicleId == null) continue;
    if (!countsInOwnerAccount(record.approvalStatus)) continue;
    if (!_inRange(record.fuelDate, from, to)) continue;
    add(fuelByVehicle, vehicleId, record.totalCostMinor);
  }

  for (final record in maintenance) {
    final vehicleId = record.vehicleId;
    if (vehicleId == null) continue;
    if (!countsInOwnerAccount(record.approvalStatus)) continue;
    if (!_inRange(record.occurredAt, from, to)) continue;
    add(maintenanceByVehicle, vehicleId, record.costMinor);
  }

  for (final expense in expenses) {
    final vehicleId = expense.vehicleId;
    if (vehicleId == null) continue;
    if (!countsInOwnerAccount(expense.approvalStatus)) continue;
    if (!_inRange(expense.expenseDate, from, to)) continue;
    if (expense.category == ExpenseCategory.tolls) {
      add(tollsByVehicle, vehicleId, expense.amountMinor);
    } else {
      add(otherByVehicle, vehicleId, expense.amountMinor);
    }
  }

  final vehicleIds = <String>{
    ...revenue.keys,
    ...fuelByVehicle.keys,
    ...maintenanceByVehicle.keys,
    ...tollsByVehicle.keys,
    ...otherByVehicle.keys,
  };

  final vehicleRows = [
    for (final vehicleId in vehicleIds)
      VehicleSettlement(
        vehicleId: vehicleId,
        revenueMinor: revenue[vehicleId] ?? 0,
        fuelMinor: fuelByVehicle[vehicleId] ?? 0,
        maintenanceMinor: maintenanceByVehicle[vehicleId] ?? 0,
        tollCardsMinor: tollsByVehicle[vehicleId] ?? 0,
        otherExpensesMinor: otherByVehicle[vehicleId] ?? 0,
        commissionMinor: commission[vehicleId] ?? 0,
      ),
  ]..sort((a, b) => b.revenueMinor.compareTo(a.revenueMinor));

  final driverRows = [
    for (final driverId in commissionByDriver.keys)
      DriverSettlement(
        driverId: driverId,
        commissionMinor: commissionByDriver[driverId] ?? 0,
        tripCount: tripsByDriver[driverId] ?? 0,
      ),
  ]..sort((a, b) => b.commissionMinor.compareTo(a.commissionMinor));

  return SettlementReport(
    from: from,
    to: to,
    vehicles: vehicleRows,
    drivers: driverRows,
  );
}
