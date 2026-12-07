import '../../core/geo/geo.dart';

/// Normalised tracking point. The provider DTOs are converted into this shape
/// so the rest of the app never depends on eTrack field names.
class NormalizedTrackPoint {
  const NormalizedTrackPoint({
    required this.imei,
    required this.latitude,
    required this.longitude,
    required this.gpsTime,
    this.serverTime,
    this.speedKph,
    this.course,
    this.accStatus,
    this.source = TrackPointSource.live,
    this.isValid = true,
    this.invalidReason,
  });

  final String imei;
  final double latitude;
  final double longitude;
  final DateTime gpsTime;
  final DateTime? serverTime;
  final int? speedKph;
  final int? course;

  /// 1 = ACC on, 0 = ACC off, -1 or null = provider has no ACC information.
  final int? accStatus;
  final TrackPointSource source;
  final bool isValid;
  final String? invalidReason;

  GeoPoint toGeoPoint() => GeoPoint(
    latitude: latitude,
    longitude: longitude,
    timestamp: gpsTime,
    speedKph: speedKph,
  );

  NormalizedTrackPoint copyWith({
    bool? isValid,
    String? invalidReason,
    TrackPointSource? source,
  }) => NormalizedTrackPoint(
    imei: imei,
    latitude: latitude,
    longitude: longitude,
    gpsTime: gpsTime,
    serverTime: serverTime,
    speedKph: speedKph,
    course: course,
    accStatus: accStatus,
    source: source ?? this.source,
    isValid: isValid ?? this.isValid,
    invalidReason: invalidReason ?? this.invalidReason,
  );
}

enum TrackPointSource { live, playback, alarm }

class NormalizedDevice {
  const NormalizedDevice({
    required this.imei,
    this.deviceName,
    this.deviceType,
    this.plateNumber,
    this.simCard,
    this.iccid,
    this.activatedTime,
    this.platformDueTime,
  });

  final String imei;
  final String? deviceName;
  final String? deviceType;
  final String? plateNumber;
  final String? simCard;
  final String? iccid;
  final DateTime? activatedTime;
  final DateTime? platformDueTime;
}

class NormalizedAlarm {
  const NormalizedAlarm({
    required this.imei,
    required this.alarmType,
    required this.latitude,
    required this.longitude,
    required this.gpsTime,
    this.systemTime,
    this.speedKph,
    this.course,
    this.geofenceId,
    this.geofenceName,
  });

  final String imei;
  final int alarmType;
  final double latitude;
  final double longitude;
  final DateTime gpsTime;
  final DateTime? systemTime;
  final int? speedKph;
  final int? course;
  final int? geofenceId;
  final String? geofenceName;
}

class MileageReportEntry {
  const MileageReportEntry({required this.imei, required this.kilometres});

  final String imei;
  final double kilometres;
}
