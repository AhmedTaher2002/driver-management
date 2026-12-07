import 'dart:convert';

import 'package:fleet_system/services/server_sync/server_sync_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// The phone signs in against the server once, keeps the token, and never keeps
/// the password. These tests pin the request that does it.
void main() {
  test('login posts the identifier and password and returns the token', () async {
    late http.Request seen;
    final client = MockClient((request) async {
      seen = request;
      return http.Response(
        jsonEncode({
          'token': 't-123',
          'account': {'id': 'acc_owner_a', 'role': 'owner_admin'},
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    });

    final body = await ServerSyncApi.login(
      baseUrl: 'https://fleet.example.workers.dev',
      identifier: 'a@nile.test',
      password: '1234',
      client: client,
    );

    expect(body['token'], 't-123');
    expect(seen.method, 'POST');
    expect(
      seen.url.toString(),
      'https://fleet.example.workers.dev/api/auth/login',
    );
    expect(jsonDecode(seen.body), {
      'identifier': 'a@nile.test',
      'password': '1234',
    });
    expect(seen.headers['content-type'], contains('application/json'));
  });

  test('a rejected login carries the server status and message', () async {
    final client = MockClient(
      (request) async => http.Response(
        jsonEncode({
          'error': {
            'code': 'invalid_credentials',
            'message': 'Wrong email, phone or password.',
          },
        }),
        401,
        headers: {'content-type': 'application/json'},
      ),
    );

    await expectLater(
      ServerSyncApi.login(
        baseUrl: 'https://fleet.example.workers.dev',
        identifier: 'a@nile.test',
        password: 'nope',
        client: client,
      ),
      throwsA(
        isA<ServerSyncException>()
            .having((error) => error.statusCode, 'statusCode', 401)
            .having(
              (error) => error.message,
              'message',
              'Wrong email, phone or password.',
            ),
      ),
    );
  });
}
