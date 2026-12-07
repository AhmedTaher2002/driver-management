import 'dart:convert';

import 'package:http/http.dart' as http;

/// A failure talking to the server replica. Nothing the user was doing is lost:
/// the outbox keeps the entry and the next run tries again.
class ServerSyncException implements Exception {
  ServerSyncException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() =>
      'ServerSyncException${statusCode == null ? '' : ' ($statusCode)'}: '
      '$message';
}

/// The HTTP surface of the fleet API the phone talks to.
class ServerSyncApi {
  ServerSyncApi({
    required this.baseUrl,
    required this.token,
    http.Client? client,
  }) : _client = client ?? http.Client();

  /// Example: `https://fleet-api.example.workers.dev`.
  final String baseUrl;
  final String token;
  final http.Client _client;

  Map<String, String> get _headers => {'authorization': 'Bearer $token'};

  Uri _uri(String path, [Map<String, String>? query]) =>
      Uri.parse('$baseUrl$path').replace(queryParameters: query);

  /// Signs a phone in against the server and returns the session token.
  /// The password is used for this one request and is never stored.
  static Future<Map<String, Object?>> login({
    required String baseUrl,
    required String identifier,
    required String password,
    http.Client? client,
  }) async {
    final api = ServerSyncApi(baseUrl: baseUrl, token: '', client: client);
    final response = await api._client.post(
      api._uri('/api/auth/login'),
      headers: {'content-type': 'application/json'},
      body: jsonEncode({'identifier': identifier, 'password': password}),
    );
    return api._decode(response, 200);
  }

  Future<Map<String, Object?>> changes({required int since, int? limit}) async {
    final response = await _client.get(
      _uri('/api/sync/changes', {
        'since': '$since',
        if (limit != null) 'limit': '$limit',
      }),
      headers: _headers,
    );
    return _decode(response, 200);
  }

  Future<Map<String, Object?>> push({
    required String deviceId,
    String? label,
    required List<Map<String, Object?>> entries,
  }) async {
    final response = await _client.post(
      _uri('/api/sync/push'),
      headers: {..._headers, 'content-type': 'application/json'},
      body: jsonEncode({
        'deviceId': deviceId,
        'deviceLabel': label,
        'entries': entries,
      }),
    );
    return _decode(response, 200);
  }

  /// Uploads one photo as a plain binary body, so a large file never has to be
  /// base64'd into JSON.
  Future<Map<String, Object?>> uploadPhoto({
    required String entityType,
    required String entityId,
    required String filename,
    required String mimeType,
    required List<int> bytes,
  }) async {
    final response = await _client.post(
      _uri('/api/attachments', {
        'entityType': entityType,
        'entityId': entityId,
        'filename': filename,
        'mimeType': mimeType,
      }),
      headers: {..._headers, 'content-type': mimeType},
      body: bytes,
    );
    return _decode(response, 201);
  }

  Future<Map<String, Object?>> vehicles() async {
    final response = await _client.get(_uri('/api/vehicles'), headers: _headers);
    return _decode(response, 200);
  }

  Future<Map<String, Object?>> drivers() async {
    final response = await _client.get(_uri('/api/drivers'), headers: _headers);
    return _decode(response, 200);
  }

  Map<String, Object?> _decode(http.Response response, int expected) {
    if (response.statusCode != expected) {
      String message = response.body;
      try {
        final body = jsonDecode(response.body);
        if (body is Map && body['error'] is Map) {
          message = '${body['error']['message']}';
        }
      } catch (_) {
        // Keep the raw body; it is more useful than nothing.
      }
      throw ServerSyncException(message, statusCode: response.statusCode);
    }
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! Map) {
      throw ServerSyncException('Unexpected answer from the server.');
    }
    return decoded.cast<String, Object?>();
  }

  void close() => _client.close();
}
