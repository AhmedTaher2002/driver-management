import 'package:flutter_test/flutter_test.dart';
import 'package:fleet_system/services/auth/pin_service.dart';

void main() {
  late InMemorySecretStore store;
  late DateTime now;
  late PinService pin;

  setUp(() {
    store = InMemorySecretStore();
    now = DateTime.utc(2026, 12, 5, 9);
    pin = PinService(
      store: store,
      iterations: 1000,
      lockout: const Duration(minutes: 1),
      now: () => now,
    );
  });

  test('a PIN is verified without ever storing it in clear', () async {
    await pin.setPin('1234');

    expect(await pin.isConfigured, isTrue);
    expect(await pin.verify('1234'), isTrue);
    expect(await pin.verify('0000'), isFalse);

    final stored = await store.read(PinService.pinKey);
    expect(stored, isNotNull);
    expect(stored!.contains('1234'), isFalse);
    expect(stored, startsWith('v1\$'));
  });

  test('four to eight digits only', () async {
    expect(() => pin.setPin('123'), throwsArgumentError);
    expect(() => pin.setPin('123456789'), throwsArgumentError);
    expect(() => pin.setPin('12a4'), throwsArgumentError);
    await pin.setPin('000000');
    expect(await pin.verify('000000'), isTrue);
  });

  test('five wrong attempts lock entry for a minute', () async {
    await pin.setPin('1234');
    for (var i = 0; i < 5; i++) {
      expect(await pin.verify('9999'), isFalse);
    }

    await expectLater(
      pin.verify('1234'),
      throwsA(isA<PinLockedOutException>()),
    );
    final until = await pin.lockedUntil();
    expect(until, isNotNull);
    expect(until!.isAfter(now), isTrue);

    // The lockout expires on its own.
    now = now.add(const Duration(minutes: 2));
    expect(await pin.lockedUntil(), isNull);
    expect(await pin.verify('1234'), isTrue);
  });

  test('clearing the PIN removes the hash and the failure counter', () async {
    await pin.setPin('4321');
    await pin.verify('0000');
    await pin.clearPin();

    expect(await pin.isConfigured, isFalse);
    expect(await store.read(PinService.failuresKey), isNull);
    expect(await pin.verify('4321'), isFalse);
  });
}
