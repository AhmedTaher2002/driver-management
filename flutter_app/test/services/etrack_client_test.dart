import 'package:fleet_system/services/etrack/etrack_client.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('eTrack signature', () {
    test('matches the documented example', () {
      // https://etrack.vip/api.jsp 2.1: password Abc@34590, time 1556243443
      expect(
        ETrackClient.signatureFor(password: 'Abc@34590', unixTime: 1556243443),
        '3844afd2c3bf68f0f3f4aa0a9ee8ee6c',
      );
    });

    test('uses lowercase hex', () {
      final signature = ETrackClient.signatureFor(
        password: 'secret',
        unixTime: 1700000000,
      );
      expect(signature, matches(RegExp(r'^[0-9a-f]{32}$')));
    });
  });

  group('mileage window validation', () {
    test('rejects windows longer than seven days', () {
      expect(
        () => ETrackClient.validateMileageWindow(
          DateTime.utc(2026, 1, 1),
          DateTime.utc(2026, 1, 9),
        ),
        throwsArgumentError,
      );
    });

    test('rejects boundaries not on the half hour', () {
      expect(
        () => ETrackClient.validateMileageWindow(
          DateTime.utc(2026, 1, 1, 1, 15),
          DateTime.utc(2026, 1, 1, 2),
        ),
        throwsArgumentError,
      );
    });
  });
}
