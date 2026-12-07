import '../../database/app_database.dart';
import '../../domain/enums.dart';

class VehicleMileageDay {
  const VehicleMileageDay({
    required this.day,
    required this.meters,
    required this.trips,
  });

  /// Local calendar day.
  final DateTime day;
  final int meters;
  final int trips;
}

class VehicleMileage {
  const VehicleMileage({
    required this.vehicleId,
    required this.label,
    required this.totalMeters,
    required this.tripCount,
    required this.days,
  });

  final String vehicleId;
  final String label;
  final int totalMeters;
  final int tripCount;
  final List<VehicleMileageDay> days;
}

/// Distance driven per vehicle over a period, taken from the trips themselves.
///
/// A trip counts unless it was a draft or was rejected or cancelled: those did
/// not happen on the road. The distance is the one recorded on the trip, so the
/// report and the trip list can never disagree.
class MileageReport {
  const MileageReport({
    required this.from,
    required this.to,
    required this.vehicles,
  });

  final DateTime from;
  final DateTime to;
  final List<VehicleMileage> vehicles;

  int get totalMeters =>
      vehicles.fold<int>(0, (sum, vehicle) => sum + vehicle.totalMeters);

  int get totalTrips =>
      vehicles.fold<int>(0, (sum, vehicle) => sum + vehicle.tripCount);

  bool get isEmpty => vehicles.isEmpty;

  static const Set<TripStatus> ignoredStatuses = {
    TripStatus.draft,
    TripStatus.rejected,
    TripStatus.cancelled,
  };

  static MileageReport build({
    required List<Trip> trips,
    required Map<String, String> vehicleLabels,
    required DateTime from,
    required DateTime to,
  }) {
    final fromUtc = from.toUtc();
    final toUtc = to.toUtc();
    final perVehicle = <String, Map<DateTime, ({int meters, int trips})>>{};
    final totals = <String, ({int meters, int trips})>{};

    for (final trip in trips) {
      if (ignoredStatuses.contains(trip.status)) continue;
      final startedAt = DateTime.fromMillisecondsSinceEpoch(
        trip.startTime,
        isUtc: true,
      );
      if (startedAt.isBefore(fromUtc) || startedAt.isAfter(toUtc)) continue;
      final day = DateTime(
        startedAt.toLocal().year,
        startedAt.toLocal().month,
        startedAt.toLocal().day,
      );
      final days = perVehicle.putIfAbsent(trip.vehicleId, () => {});
      final dayEntry = days[day] ?? (meters: 0, trips: 0);
      days[day] = (
        meters: dayEntry.meters + trip.distanceMeters,
        trips: dayEntry.trips + 1,
      );
      final total = totals[trip.vehicleId] ?? (meters: 0, trips: 0);
      totals[trip.vehicleId] = (
        meters: total.meters + trip.distanceMeters,
        trips: total.trips + 1,
      );
    }

    final vehicles = <VehicleMileage>[];
    for (final entry in totals.entries) {
      final days = perVehicle[entry.key] ?? {};
      final orderedDays = days.keys.toList()..sort((a, b) => a.compareTo(b));
      vehicles.add(
        VehicleMileage(
          vehicleId: entry.key,
          label: vehicleLabels[entry.key] ?? entry.key,
          totalMeters: entry.value.meters,
          tripCount: entry.value.trips,
          days: [
            for (final day in orderedDays)
              VehicleMileageDay(
                day: day,
                meters: days[day]!.meters,
                trips: days[day]!.trips,
              ),
          ],
        ),
      );
    }
    vehicles.sort((a, b) => b.totalMeters.compareTo(a.totalMeters));
    return MileageReport(from: from, to: to, vehicles: vehicles);
  }
}
