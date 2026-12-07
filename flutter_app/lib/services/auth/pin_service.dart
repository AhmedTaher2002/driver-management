import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Where the PIN hash is kept. The platform keychain/keystore in the app, an
/// in-memory map in tests.
abstract class SecretStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class SecureSecretStore implements SecretStore {
  SecureSecretStore([this._storage = const FlutterSecureStorage()]);

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

class InMemorySecretStore implements SecretStore {
  final Map<String, String> _values = {};

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, String value) async => _values[key] = value;

  @override
  Future<void> delete(String key) async => _values.remove(key);
}

/// Too many wrong attempts: nothing is accepted until [until].
class PinLockedOutException implements Exception {
  const PinLockedOutException(this.until);

  final DateTime until;

  Duration get remaining => until.difference(DateTime.now());

  @override
  String toString() => 'PinLockedOutException(until $until)';
}

/// The app PIN.
///
/// Only a salted PBKDF2 hash is stored, never the PIN itself. Five wrong
/// attempts lock entry for a minute, so a phone left on a table cannot be
/// guessed through.
class PinService {
  PinService({
    required this.store,
    this.iterations = 60000,
    this.maxAttempts = 5,
    this.lockout = const Duration(minutes: 1),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final SecretStore store;
  final int iterations;
  final int maxAttempts;
  final Duration lockout;
  final DateTime Function() _now;

  static const String pinKey = 'auth.pin';
  static const String failuresKey = 'auth.pin.failures';

  Future<bool> get isConfigured async => await store.read(pinKey) != null;

  Future<void> setPin(String pin) async {
    _validate(pin);
    await store.write(
      pinKey,
      await PinHash.create(pin, iterations: iterations),
    );
    await store.delete(failuresKey);
  }

  Future<void> clearPin() async {
    await store.delete(pinKey);
    await store.delete(failuresKey);
  }

  /// Checks the PIN. Throws [PinLockedOutException] while the lockout is active,
  /// and returns false for a wrong PIN.
  Future<bool> verify(String pin) async {
    final stored = await store.read(pinKey);
    if (stored == null) return false;
    final lockedTill = await lockedUntil();
    if (lockedTill != null && lockedTill.isAfter(_now())) {
      throw PinLockedOutException(lockedTill);
    }
    if (await PinHash.verify(pin, stored)) {
      await store.delete(failuresKey);
      return true;
    }
    await _recordFailure();
    return false;
  }

  /// When the current lockout ends, or null when there is none.
  Future<DateTime?> lockedUntil() async {
    final raw = await store.read(failuresKey);
    if (raw == null) return null;
    final json = jsonDecode(raw) as Map<String, Object?>;
    final until = (json['lockUntilMs'] as num?)?.toInt();
    if (until == null) return null;
    final at = DateTime.fromMillisecondsSinceEpoch(until);
    return at.isAfter(_now()) ? at : null;
  }

  Future<void> _recordFailure() async {
    final raw = await store.read(failuresKey);
    var count = 0;
    if (raw != null) {
      count = ((jsonDecode(raw) as Map<String, Object?>)['count'] as num? ?? 0)
          .toInt();
    }
    count += 1;
    final locked = count >= maxAttempts;
    await store.write(
      failuresKey,
      jsonEncode({
        'count': locked ? 0 : count,
        'lockUntilMs': locked
            ? _now().add(lockout).millisecondsSinceEpoch
            : null,
      }),
    );
  }

  static void _validate(String pin) => PinHash.validate(pin);
}

/// PBKDF2 hashing shared by the app PIN and the fleet admin PIN. Only the
/// salted hash is ever stored, never the PIN itself.
class PinHash {
  PinHash._();

  static const int defaultIterations = 60000;

  static void validate(String pin) {
    if (!RegExp(r'^\d{4,8}$').hasMatch(pin)) {
      throw ArgumentError('PIN must be 4 to 8 digits');
    }
  }

  static Future<String> create(
    String pin, {
    int iterations = defaultIterations,
  }) async {
    validate(pin);
    final salt = _randomSalt();
    final hash = await _derive(pin, salt, iterations);
    return 'v1\$$iterations\$${base64Encode(salt)}\$${base64Encode(hash)}';
  }

  /// True when [pin] matches the stored hash. A malformed hash is a miss.
  static Future<bool> verify(String pin, String stored) async {
    final parts = stored.split(r'$');
    if (parts.length != 4 || parts.first != 'v1') return false;
    final rounds = int.tryParse(parts[1]);
    if (rounds == null || rounds <= 0) return false;
    final salt = base64Decode(parts[2]);
    final expected = base64Decode(parts[3]);
    final actual = await _derive(pin, salt, rounds);
    return _constantTimeEquals(actual, expected);
  }

  static Future<List<int>> _derive(
    String pin,
    List<int> salt,
    int iterations,
  ) async {
    final pbkdf2 = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: iterations,
      bits: 256,
    );
    final key = await pbkdf2.deriveKey(
      secretKey: SecretKey(utf8.encode(pin)),
      nonce: salt,
    );
    return key.extractBytes();
  }

  static List<int> _randomSalt() {
    final random = Random.secure();
    return List<int>.generate(16, (_) => random.nextInt(256));
  }

  static bool _constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }
}
