import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart' as crypto;
import 'package:http/http.dart' as http;

import '../../core/geo/geo.dart';
import '../../core/logging/app_logger.dart';
import 'models.dart';

class ETrackException implements Exception {
  ETrackException(this.message, {this.code, this.statusCode});

  final String message;
  final int? code;
  final int? statusCode;

  @override
  String toString() =>
      'ETrackException($message, code: $code, status: $statusCode)';
}

class ETrackCredentials {
  const ETrackCredentials({required this.account, required this.password});

  final String account;
  final String password;

  /// Never logged. Used only to derive the request signature.
  String get maskedAccount =>
      account.isEmpty ? '' : '${account.substring(0, 1)}***';
}

class ETrackSession {
  const ETrackSession({required this.accessToken, required this.expiresAt});

  final String accessToken;
  final DateTime expiresAt;

  bool isValidAt(DateTime now) =>
      now.isBefore(expiresAt.subtract(const Duration(minutes: 5)));
}

/// Thin client for the documented eTrack Open API.
///
/// Every endpoint, parameter and limit here is taken from
/// https://etrack.vip/api.jsp. The client does not scrape the eTrack web app
/// and does not send commands to devices.
class ETrackClient {
  ETrackClient({
    http.Client? httpClient,
    this.baseUrl = 'https://api.etrack.vip',
    AppLogger? logger,
    this.timeout = const Duration(seconds: 30),
  }) : _http = httpClient ?? http.Client(),
       _logger = logger ?? AppLogger();

  final http.Client _http;
  final String baseUrl;
  final AppLogger _logger;
  final Duration timeout;

  ETrackSession? _session;

  /// md5(md5(password) + time), lowercase hex, as documented by eTrack.
  static String signatureFor({
    required String password,
    required int unixTime,
  }) {
    final inner = crypto.md5.convert(utf8.encode(password)).toString();
    final outer = crypto.md5.convert(utf8.encode('$inner$unixTime')).toString();
    return outer;
  }

  ETrackSession? get cachedSession => _session;

  Future<ETrackSession> authorize(
    ETrackCredentials credentials, {
    DateTime? now,
  }) async {
    final current = now ?? DateTime.now().toUtc();
    final unixTime = current.millisecondsSinceEpoch ~/ 1000;
    final signature = signatureFor(
      password: credentials.password,
      unixTime: unixTime,
    );
    final uri = Uri.parse('$baseUrl/api/authorization').replace(
      queryParameters: {
        'time': '$unixTime',
        'account': credentials.account,
        'signature': signature,
      },
    );
    final json = await _get(uri, authenticated: false);
    final record = json['record'];
    if (record is! Map<String, dynamic>) {
      throw ETrackException(
        'authorization response has no record',
        code: json['code'] as int?,
      );
    }
    final token = record['access_token'] as String?;
    final expiresIn = (record['expires_in'] as num?)?.toInt() ?? 7200;
    if (token == null || token.isEmpty) {
      throw ETrackException(
        'authorization response has no access token',
        code: json['code'] as int?,
      );
    }
    final session = ETrackSession(
      accessToken: token,
      expiresAt: current.add(Duration(seconds: expiresIn)),
    );
    _session = session;
    _logger.info(
      'eTrack authorization succeeded for ${credentials.maskedAccount}',
    );
    return session;
  }

  Future<ETrackSession> _ensureSession(
    ETrackCredentials credentials, {
    bool forceRefresh = false,
  }) async {
    final current = _session;
    if (!forceRefresh &&
        current != null &&
        current.isValidAt(DateTime.now().toUtc())) {
      return current;
    }
    return authorize(credentials);
  }

  Future<List<NormalizedDevice>> listDevices(
    ETrackCredentials credentials, {
    String? account,
  }) async {
    final session = await _ensureSession(credentials);
    final uri = Uri.parse('$baseUrl/api/device/list').replace(
      queryParameters: {
        'access_token': session.accessToken,
        if (account != null) 'account': account,
      },
    );
    final json = await _get(uri, authenticated: true, credentials: credentials);
    final record = json['record'];
    if (record is! List) return const [];
    return record
        .whereType<Map<String, dynamic>>()
        .map(
          (item) => NormalizedDevice(
            imei: (item['imei'] ?? '').toString(),
            deviceName: _stringOrNull(item['devicename']),
            deviceType: _stringOrNull(item['devicetype']),
            plateNumber: _stringOrNull(item['platenumber']),
            simCard: _stringOrNull(item['simcard']),
            iccid: _stringOrNull(item['iccid']),
            activatedTime: _timeOrNull(item['activatedtime']),
            platformDueTime: _timeOrNull(item['platformduetime']),
          ),
        )
        .where((device) => device.imei.isNotEmpty)
        .toList();
  }

  /// Live tracking. The provider accepts at most 100 IMEIs per request.
  Future<List<NormalizedTrackPoint>> track(
    ETrackCredentials credentials,
    List<String> imeis,
  ) async {
    if (imeis.isEmpty) return const [];
    final chunks = <List<String>>[];
    for (var i = 0; i < imeis.length; i += 100) {
      chunks.add(
        imeis.sublist(i, i + 100 > imeis.length ? imeis.length : i + 100),
      );
    }
    final result = <NormalizedTrackPoint>[];
    for (final chunk in chunks) {
      final session = await _ensureSession(credentials);
      final uri = Uri.parse('$baseUrl/api/track').replace(
        queryParameters: {
          'access_token': session.accessToken,
          'imeis': chunk.join(','),
        },
      );
      final json = await _get(
        uri,
        authenticated: true,
        credentials: credentials,
      );
      final record = json['record'];
      if (record is! List) continue;
      for (final item in record.whereType<Map<String, dynamic>>()) {
        final point = _parseTrackPoint(item);
        if (point != null) result.add(point);
      }
    }
    return result;
  }

  /// Historical playback. Pages through 1000-record batches, using the last
  /// returned GPS time as the next begin time, and drops the duplicate boundary
  /// record.
  Future<List<NormalizedTrackPoint>> playback(
    ETrackCredentials credentials, {
    required String imei,
    required DateTime begin,
    required DateTime end,
    int maxPages = 20,
  }) async {
    final points = <NormalizedTrackPoint>[];
    final seen = <int>{};
    var cursor = begin.toUtc();
    for (var page = 0; page < maxPages; page++) {
      final session = await _ensureSession(credentials);
      final uri = Uri.parse('$baseUrl/api/playback').replace(
        queryParameters: {
          'access_token': session.accessToken,
          'imei': imei,
          'begintime': '${cursor.millisecondsSinceEpoch ~/ 1000}',
          'endtime': '${end.toUtc().millisecondsSinceEpoch ~/ 1000}',
        },
      );
      final json = await _get(
        uri,
        authenticated: true,
        credentials: credentials,
      );
      final record = json['record'];
      if (record is! String || record.isEmpty) break;
      final batch = _parsePlaybackRecord(imei, record);
      if (batch.isEmpty) break;
      var added = 0;
      for (final point in batch) {
        final key = point.gpsTime.millisecondsSinceEpoch;
        if (seen.add(key)) {
          points.add(point);
          added++;
        }
      }
      final last = batch.last.gpsTime;
      if (batch.length < 1000) break;
      if (added == 0) break;
      cursor = last;
    }
    return points;
  }

  /// Alarm history. The provider returns at most 100 records per call and the
  /// next begin time is the last record's system time.
  Future<List<NormalizedAlarm>> alarms(
    ETrackCredentials credentials, {
    required String imei,
    required DateTime begin,
    required DateTime end,
    int maxPages = 20,
  }) async {
    final alarms = <NormalizedAlarm>[];
    var cursor = begin.toUtc();
    for (var page = 0; page < maxPages; page++) {
      final session = await _ensureSession(credentials);
      final uri = Uri.parse('$baseUrl/api/alarm/list2').replace(
        queryParameters: {
          'access_token': session.accessToken,
          'imei': imei,
          'begintime': '${cursor.millisecondsSinceEpoch ~/ 1000}',
          'endtime': '${end.toUtc().millisecondsSinceEpoch ~/ 1000}',
        },
      );
      final json = await _get(
        uri,
        authenticated: true,
        credentials: credentials,
      );
      final record = json['record'];
      if (record is! List || record.isEmpty) break;
      for (final item in record.whereType<Map<String, dynamic>>()) {
        alarms.add(
          NormalizedAlarm(
            imei: imei,
            alarmType: (item['alarmtype'] as num?)?.toInt() ?? 0,
            latitude: (item['latitude'] as num?)?.toDouble() ?? 0,
            longitude: (item['longitude'] as num?)?.toDouble() ?? 0,
            gpsTime:
                _timeOrNull(item['gpstime']) ??
                DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
            systemTime: _timeOrNull(item['systemtime']),
            speedKph: (item['speed'] as num?)?.toInt(),
            course: (item['course'] as num?)?.toInt(),
            geofenceId: (item['geofenceid'] as num?)?.toInt(),
            geofenceName: _stringOrNull(item['geofencename']),
          ),
        );
      }
      if (record.length < 100) break;
      final lastSystem = alarms.isEmpty ? null : alarms.last.systemTime;
      if (lastSystem == null) break;
      cursor = lastSystem;
    }
    return alarms;
  }

  /// Provider mileage in kilometres. The interval may not exceed 7 days and the
  /// minute of each boundary must be 0 or 30.
  Future<List<MileageReportEntry>> mileage(
    ETrackCredentials credentials, {
    required List<String> imeis,
    required DateTime begin,
    required DateTime end,
  }) async {
    validateMileageWindow(begin, end);
    final session = await _ensureSession(credentials);
    final uri = Uri.parse('$baseUrl/api/device/mileage').replace(
      queryParameters: {
        'access_token': session.accessToken,
        'imeis': imeis.join(','),
        'begintime': '${begin.toUtc().millisecondsSinceEpoch ~/ 1000}',
        'endtime': '${end.toUtc().millisecondsSinceEpoch ~/ 1000}',
      },
    );
    final json = await _get(uri, authenticated: true, credentials: credentials);
    final record = json['record'];
    if (record is! List) return const [];
    return record
        .whereType<Map<String, dynamic>>()
        .map(
          (item) => MileageReportEntry(
            imei: (item['imei'] ?? '').toString(),
            kilometres: (item['mileage'] as num?)?.toDouble() ?? 0,
          ),
        )
        .toList();
  }

  static void validateMileageWindow(DateTime begin, DateTime end) {
    final span = end.difference(begin);
    if (span.isNegative) throw ArgumentError('end must be after begin');
    if (span > const Duration(days: 7)) {
      throw ArgumentError(
        'eTrack mileage reports are limited to 7 days per request',
      );
    }
    if (begin.minute % 30 != 0 || end.minute % 30 != 0) {
      throw ArgumentError('mileage boundaries must fall on :00 or :30');
    }
  }

  Future<Map<String, dynamic>> _get(
    Uri uri, {
    required bool authenticated,
    ETrackCredentials? credentials,
    bool retried = false,
  }) async {
    http.Response response;
    try {
      response = await _http.get(uri).timeout(timeout);
    } on TimeoutException {
      throw ETrackException('eTrack request timed out');
    }
    if (response.statusCode == 401 &&
        authenticated &&
        credentials != null &&
        !retried) {
      await _ensureSession(credentials, forceRefresh: true);
      final refreshed = await _ensureSession(credentials);
      final retryUri = uri.replace(
        queryParameters: {
          ...uri.queryParameters,
          'access_token': refreshed.accessToken,
        },
      );
      return _get(
        retryUri,
        authenticated: authenticated,
        credentials: credentials,
        retried: true,
      );
    }
    if (response.statusCode != 200) {
      throw ETrackException(
        'eTrack returned HTTP ${response.statusCode}',
        statusCode: response.statusCode,
      );
    }
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! Map<String, dynamic>) {
      throw ETrackException('eTrack returned an unexpected payload');
    }
    final code = (decoded['code'] as num?)?.toInt() ?? 0;
    if (code != 0) {
      throw ETrackException(
        'eTrack error ${decoded['message'] ?? ''}'.trim(),
        code: code,
      );
    }
    return decoded;
  }

  NormalizedTrackPoint? _parseTrackPoint(Map<String, dynamic> item) {
    final imei = (item['imei'] ?? '').toString();
    final latitude = (item['latitude'] as num?)?.toDouble();
    final longitude = (item['longitude'] as num?)?.toDouble();
    final gpsTime = _timeOrNull(item['gpstime']);
    if (imei.isEmpty ||
        latitude == null ||
        longitude == null ||
        gpsTime == null)
      return null;
    final valid = isValidCoordinate(latitude, longitude);
    return NormalizedTrackPoint(
      imei: imei,
      latitude: latitude,
      longitude: longitude,
      gpsTime: gpsTime,
      serverTime: _timeOrNull(item['servertime']),
      speedKph: (item['speed'] as num?)?.toInt(),
      course: (item['course'] as num?)?.toInt(),
      accStatus: (item['accstatus'] as num?)?.toInt(),
      isValid: valid,
      invalidReason: valid ? null : 'invalid coordinates',
    );
  }

  List<NormalizedTrackPoint> _parsePlaybackRecord(String imei, String record) {
    final points = <NormalizedTrackPoint>[];
    for (final chunk in record.split(';')) {
      final parts = chunk.split(',');
      if (parts.length < 5) continue;
      final longitude = double.tryParse(parts[0]);
      final latitude = double.tryParse(parts[1]);
      final seconds = int.tryParse(parts[2]);
      if (longitude == null || latitude == null || seconds == null) continue;
      final valid = isValidCoordinate(latitude, longitude);
      points.add(
        NormalizedTrackPoint(
          imei: imei,
          latitude: latitude,
          longitude: longitude,
          gpsTime: DateTime.fromMillisecondsSinceEpoch(
            seconds * 1000,
            isUtc: true,
          ),
          speedKph: int.tryParse(parts[3]),
          course: int.tryParse(parts[4]),
          source: TrackPointSource.playback,
          isValid: valid,
          invalidReason: valid ? null : 'invalid coordinates',
        ),
      );
    }
    return points;
  }

  static String? _stringOrNull(Object? value) {
    if (value == null) return null;
    final text = value.toString().trim();
    return text.isEmpty ? null : text;
  }

  static DateTime? _timeOrNull(Object? value) {
    final seconds = (value as num?)?.toInt();
    if (seconds == null || seconds <= 0) return null;
    return DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true);
  }
}
