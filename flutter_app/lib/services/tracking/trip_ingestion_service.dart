import 'dart:convert';

import 'package:drift/drift.dart';

import '../../core/geo/geo.dart';
import '../../data/repositories/master_data_repository.dart';
import '../../data/repositories/operations_repository.dart';
import '../../data/repositories/tracking_repository.dart';
import '../../database/app_database.dart';
import '../detection/trip_detection_engine.dart';
import '../etrack/models.dart';
import 'gps_feed.dart';

/// Outcome of one ingestion run, so the UI can tell the user exactly what the
/// GPS evidence produced instead of a vague "done".
class IngestionResult {
  const IngestionResult({
    this.devices = 0,
    this.pointsStored = 0,
    this.tripsStarted = 0,
    this.tripsCompleted = 0,
    this.stopsRecorded = 0,
    this.uncertainties = 0,
    this.openTripIds = const [],
    this.completedTripIds = const [],
  });

  final int devices;
  final int pointsStored;
  final int tripsStarted;
  final int tripsCompleted;
  final int stopsRecorded;
  final int uncertainties;
  final List<String> openTripIds;
  final List<String> completedTripIds;

  bool get hasActivity =>
      pointsStored > 0 || tripsStarted > 0 || tripsCompleted > 0;

  IngestionResult merge(IngestionResult other) => IngestionResult(
    devices: devices + other.devices,
    pointsStored: pointsStored + other.pointsStored,
    tripsStarted: tripsStarted + other.tripsStarted,
    tripsCompleted: tripsCompleted + other.tripsCompleted,
    stopsRecorded: stopsRecorded + other.stopsRecorded,
    uncertainties: uncertainties + other.uncertainties,
    openTripIds: [...openTripIds, ...other.openTripIds],
    completedTripIds: [...completedTripIds, ...other.completedTripIds],
  );
}

/// Turns raw GPS samples into trips.
///
/// The pipeline is: fetch a window of samples from a [GpsFeed], store them as
/// tracking points, replay them through [TripDetectionEngine] with its
/// persisted state, and apply the resulting events to the trip tables. The
/// database is the source of truth for an open trip, so a restart in the middle
/// of a trip continues that trip instead of starting a second one.
class TripIngestionService {
  TripIngestionService({
    required this.tracking,
    required this.trips,
    required this.vehicles,
    required this.feed,
    this.settings = const TripDetectionSettings(),
    this.deviceId,
  });

  final TrackingRepository tracking;
  final TripRepository trips;
  final VehicleRepository vehicles;
  final GpsFeed feed;
  final TripDetectionSettings settings;
  final String? deviceId;

  /// Ingests one device. Safe to call repeatedly: samples are deduplicated by
  /// (imei, gpsTime, source) and trip ids are derived from the start minute.
  Future<IngestionResult> ingestDevice({
    required String imei,
    required DateTime from,
    required DateTime to,
  }) async {
    final device = await tracking.findByImei(imei);
    final vehicleId = device?.vehicleId;
    final samples =
        (await feed.fetch(imei: imei, from: from, to: to))
            .where(
              (point) =>
                  point.isValid &&
                  isValidCoordinate(point.latitude, point.longitude),
            )
            .toList()
          ..sort((a, b) => a.gpsTime.compareTo(b.gpsTime));
    if (samples.isEmpty) return const IngestionResult(devices: 1);

    await tracking.storePoints(samples, vehicleId: vehicleId);

    final engine = TripDetectionEngine(
      imei: imei,
      settings: settings,
      initial: await tracking.loadDetectionState(imei),
    );

    Trip? active = await trips.activeAutomaticTrip(imei);
    final pendingRoute = <NormalizedTrackPoint>[];
    final pendingStops = <TripStopRecorded>[];
    TripCompleted? completion;
    String? completedTripId;
    var tripsStarted = 0;
    var uncertainties = 0;

    for (final sample in samples) {
      final events = engine.onSample(
        DetectionSample(
          imei: imei,
          latitude: sample.latitude,
          longitude: sample.longitude,
          gpsTime: sample.gpsTime,
          speedKph: sample.speedKph,
          accStatus: sample.accStatus,
        ),
      );
      for (final event in events) {
        if (event is TripStarted) {
          if (active != null || vehicleId == null) continue;
          final driver = await vehicles.currentDriver(vehicleId);
          active = await trips.createAutomatic(
            vehicleId: vehicleId,
            imei: imei,
            startTime: event.occurredAt,
            startLatitude: event.latitude,
            startLongitude: event.longitude,
            driverId: driver?.id,
            detectionMetadataJson: jsonEncode({
              'feed': feed.label,
              'settings': settings.toJson(),
              'startSpeedKph': event.speedKph,
            }),
          );
          tripsStarted++;
          await tracking.recordMovementEvent(
            imei: imei,
            vehicleId: vehicleId,
            eventType: 'tripStarted',
            occurredAt: event.occurredAt,
            latitude: event.latitude,
            longitude: event.longitude,
            speedKph: event.speedKph,
            detailsJson: jsonEncode({'tripId': active.id}),
          );
        } else if (event is TripStopRecorded) {
          if (active != null) pendingStops.add(event);
        } else if (event is TripCompleted) {
          if (active == null) continue;
          completedTripId = active.id;
          completion = event;
          await tracking.recordMovementEvent(
            imei: imei,
            vehicleId: vehicleId,
            eventType: 'tripCompleted',
            occurredAt: event.occurredAt,
            latitude: event.latitude,
            longitude: event.longitude,
            detailsJson: jsonEncode({
              'tripId': completedTripId,
              'distanceMeters': event.distanceMeters,
            }),
          );
        } else if (event is DetectionUncertainty) {
          uncertainties++;
          await tracking.recordMovementEvent(
            imei: imei,
            vehicleId: vehicleId,
            eventType: 'detectionUncertainty',
            occurredAt: event.occurredAt,
            detailsJson: jsonEncode({'reason': event.reason}),
          );
          final openTrip = active;
          if (openTrip != null) {
            await (trips.db.update(
              trips.db.trips,
            )..where((t) => t.id.equals(openTrip.id))).write(
              TripsCompanion(
                hasDetectionUncertainty: const Value(true),
                notes: Value(event.reason),
              ),
            );
          }
        }
      }
      final openTrip = active;
      if (openTrip != null && completedTripId != openTrip.id)
        pendingRoute.add(sample);
    }

    if (active != null && pendingRoute.isNotEmpty) {
      await trips.appendRoutePoints(active.id, pendingRoute);
    }
    if (active != null) {
      final openTrip = active;
      for (final stop in pendingStops) {
        await trips.recordStop(
          tripId: openTrip.id,
          startedAt: stop.startedAt,
          endedAt: stop.startedAt.add(stop.duration),
          latitude: stop.latitude,
          longitude: stop.longitude,
        );
      }
    }

    if (completion != null && completedTripId != null) {
      final trip = await trips.findById(completedTripId);
      if (trip != null) {
        final route = await trips.routePoints(trip.id);
        final routeDistance = routeDistanceMeters(
          route.map(
            (point) =>
                GeoPoint(latitude: point.latitude, longitude: point.longitude),
          ),
          maxSegmentMeters: settings.maxSegmentMeters,
        );
        await trips.completeAutomatic(
          trip: trip,
          endTime: completion.occurredAt,
          endLatitude: completion.latitude,
          endLongitude: completion.longitude,
          distanceMeters: routeDistance > 0
              ? routeDistance
              : completion.distanceMeters,
          hasUncertainty: completion.hasUncertainty,
          uncertaintyReason: completion.uncertaintyReason,
        );
        active = null;
      }
    }

    await tracking.saveDetectionState(imei, engine.state, vehicleId: vehicleId);

    final open = active;
    return IngestionResult(
      devices: 1,
      pointsStored: samples.length,
      tripsStarted: tripsStarted,
      tripsCompleted: completion == null ? 0 : 1,
      stopsRecorded: pendingStops.length,
      uncertainties: uncertainties,
      openTripIds: open == null ? const [] : [open.id],
      completedTripIds: completedTripId == null ? const [] : [completedTripId],
    );
  }

  /// Ingests every device that is linked to a vehicle.
  Future<IngestionResult> ingestLinkedDevices({
    required List<TrackingDevice> devices,
    required DateTime from,
    required DateTime to,
  }) async {
    var total = const IngestionResult();
    for (final device in devices.where(
      (device) => device.vehicleId != null && device.isEnabled,
    )) {
      total = total.merge(
        await ingestDevice(imei: device.imei, from: from, to: to),
      );
    }
    return total;
  }
}
