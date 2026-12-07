import '../../core/geo/geo.dart';
import '../../domain/enums.dart';

const Object _unset = Object();

class TripDetectionSettings {
  const TripDetectionSettings({
    this.minSpeedKph = 8,
    this.minConsecutiveSamples = 3,
    this.minMovementDuration = const Duration(seconds: 90),
    this.minDisplacementMeters = 300,
    this.maxGpsGap = const Duration(minutes: 10),
    this.stopDuration = const Duration(minutes: 5),
    this.tripCompletionTimeout = const Duration(minutes: 15),
    this.accMandatory = false,
    this.maxSegmentMeters = 5000,
    this.minStopToRecord = const Duration(seconds: 60),
  });

  final int minSpeedKph;
  final int minConsecutiveSamples;
  final Duration minMovementDuration;
  final int minDisplacementMeters;
  final Duration maxGpsGap;
  final Duration stopDuration;
  final Duration tripCompletionTimeout;
  final bool accMandatory;
  final double maxSegmentMeters;
  final Duration minStopToRecord;

  Map<String, Object?> toJson() => {
    'minSpeedKph': minSpeedKph,
    'minConsecutiveSamples': minConsecutiveSamples,
    'minMovementDurationSeconds': minMovementDuration.inSeconds,
    'minDisplacementMeters': minDisplacementMeters,
    'maxGpsGapSeconds': maxGpsGap.inSeconds,
    'stopDurationSeconds': stopDuration.inSeconds,
    'tripCompletionTimeoutSeconds': tripCompletionTimeout.inSeconds,
    'accMandatory': accMandatory,
    'maxSegmentMeters': maxSegmentMeters,
    'minStopToRecordSeconds': minStopToRecord.inSeconds,
  };
}

class DetectionSample {
  const DetectionSample({
    required this.imei,
    required this.latitude,
    required this.longitude,
    required this.gpsTime,
    this.speedKph,
    this.accStatus,
  });

  final String imei;
  final double latitude;
  final double longitude;
  final DateTime gpsTime;
  final int? speedKph;
  final int? accStatus;

  bool get hasAcc => accStatus != null && accStatus! >= 0;
  bool get accOn => accStatus == 1;
}

sealed class DetectionEvent {
  const DetectionEvent(this.imei, this.occurredAt);
  final String imei;
  final DateTime occurredAt;
}

class TripStarted extends DetectionEvent {
  const TripStarted(
    super.imei,
    super.occurredAt, {
    required this.latitude,
    required this.longitude,
    required this.speedKph,
  });

  final double latitude;
  final double longitude;
  final int? speedKph;
}

class TripResumed extends DetectionEvent {
  const TripResumed(super.imei, super.occurredAt);
}

class TripStopRecorded extends DetectionEvent {
  const TripStopRecorded(
    super.imei,
    super.occurredAt, {
    required this.startedAt,
    required this.latitude,
    required this.longitude,
    required this.duration,
  });

  final DateTime startedAt;
  final double latitude;
  final double longitude;
  final Duration duration;
}

class TripCompleted extends DetectionEvent {
  const TripCompleted(
    super.imei,
    super.occurredAt, {
    required this.startTime,
    required this.distanceMeters,
    required this.latitude,
    required this.longitude,
    this.hasUncertainty = false,
    this.uncertaintyReason,
  });

  final DateTime startTime;
  final int distanceMeters;
  final double latitude;
  final double longitude;
  final bool hasUncertainty;
  final String? uncertaintyReason;
}

class DetectionUncertainty extends DetectionEvent {
  const DetectionUncertainty(super.imei, super.occurredAt, this.reason);
  final String reason;
}

/// Persisted detector state, so a restart or reboot cannot create a second trip
/// for movement that has already been recorded.
class DetectionState {
  const DetectionState({
    this.state = DetectionPhase.idle,
    this.consecutiveMovementSamples = 0,
    this.candidateSince,
    this.candidateStartLatitude,
    this.candidateStartLongitude,
    this.tripStartTime,
    this.lastMovementAt,
    this.lastSampleAt,
    this.stopSince,
    this.stopLatitude,
    this.stopLongitude,
    this.lastLatitude,
    this.lastLongitude,
    this.lastSpeedKph,
    this.lastAccStatus,
    this.distanceMeters = 0,
    this.hasUncertainty = false,
    this.uncertaintyReason,
  });

  final DetectionPhase state;
  final int consecutiveMovementSamples;
  final DateTime? candidateSince;
  final double? candidateStartLatitude;
  final double? candidateStartLongitude;
  final DateTime? tripStartTime;
  final DateTime? lastMovementAt;
  final DateTime? lastSampleAt;
  final DateTime? stopSince;
  final double? stopLatitude;
  final double? stopLongitude;
  final double? lastLatitude;
  final double? lastLongitude;
  final int? lastSpeedKph;
  final int? lastAccStatus;
  final int distanceMeters;
  final bool hasUncertainty;
  final String? uncertaintyReason;

  bool get hasActiveTrip =>
      state == DetectionPhase.inProgress ||
      state == DetectionPhase.stopCandidate ||
      state == DetectionPhase.temporarilyStopped ||
      state == DetectionPhase.tripStarted;

  DetectionState copyWith({
    DetectionPhase? state,
    int? consecutiveMovementSamples,
    Object? candidateSince = _unset,
    Object? candidateStartLatitude = _unset,
    Object? candidateStartLongitude = _unset,
    Object? tripStartTime = _unset,
    Object? lastMovementAt = _unset,
    Object? lastSampleAt = _unset,
    Object? stopSince = _unset,
    Object? stopLatitude = _unset,
    Object? stopLongitude = _unset,
    Object? lastLatitude = _unset,
    Object? lastLongitude = _unset,
    Object? lastSpeedKph = _unset,
    Object? lastAccStatus = _unset,
    int? distanceMeters,
    bool? hasUncertainty,
    Object? uncertaintyReason = _unset,
  }) => DetectionState(
    state: state ?? this.state,
    consecutiveMovementSamples:
        consecutiveMovementSamples ?? this.consecutiveMovementSamples,
    candidateSince: identical(candidateSince, _unset)
        ? this.candidateSince
        : candidateSince as DateTime?,
    candidateStartLatitude: identical(candidateStartLatitude, _unset)
        ? this.candidateStartLatitude
        : candidateStartLatitude as double?,
    candidateStartLongitude: identical(candidateStartLongitude, _unset)
        ? this.candidateStartLongitude
        : candidateStartLongitude as double?,
    tripStartTime: identical(tripStartTime, _unset)
        ? this.tripStartTime
        : tripStartTime as DateTime?,
    lastMovementAt: identical(lastMovementAt, _unset)
        ? this.lastMovementAt
        : lastMovementAt as DateTime?,
    lastSampleAt: identical(lastSampleAt, _unset)
        ? this.lastSampleAt
        : lastSampleAt as DateTime?,
    stopSince: identical(stopSince, _unset)
        ? this.stopSince
        : stopSince as DateTime?,
    stopLatitude: identical(stopLatitude, _unset)
        ? this.stopLatitude
        : stopLatitude as double?,
    stopLongitude: identical(stopLongitude, _unset)
        ? this.stopLongitude
        : stopLongitude as double?,
    lastLatitude: identical(lastLatitude, _unset)
        ? this.lastLatitude
        : lastLatitude as double?,
    lastLongitude: identical(lastLongitude, _unset)
        ? this.lastLongitude
        : lastLongitude as double?,
    lastSpeedKph: identical(lastSpeedKph, _unset)
        ? this.lastSpeedKph
        : lastSpeedKph as int?,
    lastAccStatus: identical(lastAccStatus, _unset)
        ? this.lastAccStatus
        : lastAccStatus as int?,
    distanceMeters: distanceMeters ?? this.distanceMeters,
    hasUncertainty: hasUncertainty ?? this.hasUncertainty,
    uncertaintyReason: identical(uncertaintyReason, _unset)
        ? this.uncertaintyReason
        : uncertaintyReason as String?,
  );
}

/// Detects real vehicle movement from GPS samples.
///
/// The engine is deliberately conservative: ACC alone never starts a trip, a
/// single sample never starts a trip, and a temporary stop does not end one.
/// All decisions are made from the samples it is given and the persisted state,
/// never from wall-clock time, so replays are deterministic.
class TripDetectionEngine {
  TripDetectionEngine({
    required this.imei,
    this.settings = const TripDetectionSettings(),
    DetectionState? initial,
  }) : _state = initial ?? const DetectionState();

  final String imei;
  final TripDetectionSettings settings;
  DetectionState _state;

  DetectionState get state => _state;

  List<DetectionEvent> onSample(DetectionSample sample) {
    final events = <DetectionEvent>[];
    if (sample.imei != imei) return events;
    if (!isValidCoordinate(sample.latitude, sample.longitude)) return events;
    if (_state.lastSampleAt != null &&
        !sample.gpsTime.isAfter(_state.lastSampleAt!)) {
      // Out-of-order or duplicate sample: never rewrite history from it.
      return events;
    }

    var s = _state;

    // 1. Gaps in the feed.
    if (s.lastSampleAt != null) {
      final gap = sample.gpsTime.difference(s.lastSampleAt!);
      if (gap > settings.maxGpsGap) {
        events.add(
          DetectionUncertainty(
            imei,
            sample.gpsTime,
            'GPS gap of ${gap.inMinutes} minutes',
          ),
        );
        s = s.copyWith(
          hasUncertainty: true,
          uncertaintyReason: 'gps gap of ${gap.inMinutes} minutes',
        );
      }
      if (s.hasActiveTrip && gap > settings.tripCompletionTimeout) {
        events.add(
          TripCompleted(
            imei,
            s.lastMovementAt ?? s.lastSampleAt!,
            startTime: s.tripStartTime ?? s.lastSampleAt!,
            distanceMeters: s.distanceMeters,
            latitude: s.lastLatitude ?? sample.latitude,
            longitude: s.lastLongitude ?? sample.longitude,
            hasUncertainty: true,
            uncertaintyReason: 'tracking stopped mid-trip',
          ),
        );
        _state = DetectionState(
          lastSampleAt: sample.gpsTime,
          lastLatitude: sample.latitude,
          lastLongitude: sample.longitude,
          lastSpeedKph: sample.speedKph,
          lastAccStatus: sample.accStatus,
        );
        return events;
      }
    }

    final moving =
        (sample.speedKph ?? 0) >= settings.minSpeedKph &&
        (!settings.accMandatory || sample.accOn);

    switch (s.state) {
      case DetectionPhase.idle:
      case DetectionPhase.movementCandidate:
        if (!moving) {
          s = s.copyWith(
            state: DetectionPhase.idle,
            consecutiveMovementSamples: 0,
            candidateSince: null,
            candidateStartLatitude: null,
            candidateStartLongitude: null,
          );
          break;
        }
        final consecutive = s.consecutiveMovementSamples + 1;
        final candidateSince = s.candidateSince ?? sample.gpsTime;
        final startLat = s.candidateStartLatitude ?? sample.latitude;
        final startLon = s.candidateStartLongitude ?? sample.longitude;
        final duration = sample.gpsTime.difference(candidateSince);
        final displacement = haversineMeters(
          startLat,
          startLon,
          sample.latitude,
          sample.longitude,
        );
        if (consecutive >= settings.minConsecutiveSamples &&
            duration >= settings.minMovementDuration &&
            displacement >= settings.minDisplacementMeters) {
          s = s.copyWith(
            state: DetectionPhase.inProgress,
            consecutiveMovementSamples: consecutive,
            candidateSince: candidateSince,
            candidateStartLatitude: startLat,
            candidateStartLongitude: startLon,
            tripStartTime: candidateSince,
            lastMovementAt: sample.gpsTime,
            distanceMeters: displacement.round(),
            stopSince: null,
            stopLatitude: null,
            stopLongitude: null,
            hasUncertainty: false,
            uncertaintyReason: null,
          );
          events.add(
            TripStarted(
              imei,
              candidateSince,
              latitude: startLat,
              longitude: startLon,
              speedKph: sample.speedKph,
            ),
          );
        } else {
          s = s.copyWith(
            state: DetectionPhase.movementCandidate,
            consecutiveMovementSamples: consecutive,
            candidateSince: candidateSince,
            candidateStartLatitude: startLat,
            candidateStartLongitude: startLon,
          );
        }
      case DetectionPhase.tripStarted:
      case DetectionPhase.inProgress:
        if (moving) {
          var distance = s.distanceMeters;
          if (s.lastLatitude != null && s.lastLongitude != null) {
            final segment = haversineMeters(
              s.lastLatitude!,
              s.lastLongitude!,
              sample.latitude,
              sample.longitude,
            );
            if (segment <= settings.maxSegmentMeters)
              distance += segment.round();
          }
          s = s.copyWith(
            state: DetectionPhase.inProgress,
            lastMovementAt: sample.gpsTime,
            distanceMeters: distance,
            stopSince: null,
            stopLatitude: null,
            stopLongitude: null,
          );
        } else {
          s = s.copyWith(
            state: DetectionPhase.stopCandidate,
            stopSince: sample.gpsTime,
            stopLatitude: sample.latitude,
            stopLongitude: sample.longitude,
          );
        }
      case DetectionPhase.stopCandidate:
      case DetectionPhase.temporarilyStopped:
        if (moving) {
          if (s.stopSince != null) {
            final duration = sample.gpsTime.difference(s.stopSince!);
            if (duration >= settings.minStopToRecord) {
              events.add(
                TripStopRecorded(
                  imei,
                  s.stopSince!,
                  startedAt: s.stopSince!,
                  latitude: s.stopLatitude ?? sample.latitude,
                  longitude: s.stopLongitude ?? sample.longitude,
                  duration: duration,
                ),
              );
            }
          }
          s = s.copyWith(
            state: DetectionPhase.inProgress,
            lastMovementAt: sample.gpsTime,
            stopSince: null,
            stopLatitude: null,
            stopLongitude: null,
          );
          events.add(TripResumed(imei, sample.gpsTime));
        } else if (s.stopSince != null &&
            sample.gpsTime.difference(s.stopSince!) >= settings.stopDuration) {
          events.add(
            TripCompleted(
              imei,
              s.stopSince!,
              startTime: s.tripStartTime ?? s.stopSince!,
              distanceMeters: s.distanceMeters,
              latitude: s.stopLatitude ?? sample.latitude,
              longitude: s.stopLongitude ?? sample.longitude,
              hasUncertainty: s.hasUncertainty,
              uncertaintyReason: s.uncertaintyReason,
            ),
          );
          s = DetectionState(
            lastSampleAt: sample.gpsTime,
            lastLatitude: sample.latitude,
            lastLongitude: sample.longitude,
            lastSpeedKph: sample.speedKph,
            lastAccStatus: sample.accStatus,
          );
        }
      case DetectionPhase.completionCandidate:
      case DetectionPhase.completed:
      case DetectionPhase.pendingReview:
      case DetectionPhase.approved:
      case DetectionPhase.rejected:
        // Terminal for this detector run; a new trip needs a fresh idle state.
        break;
    }

    _state = s.copyWith(
      lastSampleAt: sample.gpsTime,
      lastLatitude: sample.latitude,
      lastLongitude: sample.longitude,
      lastSpeedKph: sample.speedKph,
      lastAccStatus: sample.accStatus,
    );
    return events;
  }
}
