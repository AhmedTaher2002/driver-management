import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../database/app_database.dart';
import '../../domain/enums.dart';
import 'p2p_crypto.dart';

/// Creates and persists this device's identity: an Ed25519 signing key and an
/// X25519 agreement key in the platform keystore, plus a public row in the
/// local database so the other device can display who it is paired with.
class DeviceIdentityService {
  DeviceIdentityService({required this.db, FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  final AppDatabase db;
  final FlutterSecureStorage _storage;

  static const _signingPrivateKey = 'device.signing.private';
  static const _signingPublicKey = 'device.signing.public';
  static const _agreementPrivateKey = 'device.agreement.private';
  static const _agreementPublicKey = 'device.agreement.public';

  Future<DeviceKeyMaterial> ensureKeyMaterial() async {
    final existing = DeviceKeyMaterial(
      signingPrivateKey: await _storage.read(key: _signingPrivateKey) ?? '',
      signingPublicKey: await _storage.read(key: _signingPublicKey) ?? '',
      agreementPrivateKey: await _storage.read(key: _agreementPrivateKey) ?? '',
      agreementPublicKey: await _storage.read(key: _agreementPublicKey) ?? '',
    );
    if (existing.signingPrivateKey.isNotEmpty &&
        existing.signingPublicKey.isNotEmpty &&
        existing.agreementPrivateKey.isNotEmpty &&
        existing.agreementPublicKey.isNotEmpty) {
      return existing;
    }
    final generated = await P2pCrypto.generateKeyMaterial();
    await _storage.write(
      key: _signingPrivateKey,
      value: generated.signingPrivateKey,
    );
    await _storage.write(
      key: _signingPublicKey,
      value: generated.signingPublicKey,
    );
    await _storage.write(
      key: _agreementPrivateKey,
      value: generated.agreementPrivateKey,
    );
    await _storage.write(
      key: _agreementPublicKey,
      value: generated.agreementPublicKey,
    );
    return generated;
  }

  Future<DeviceIdentity> register({
    required String deviceId,
    required String displayName,
    required String platform,
    required AppRole role,
    required bool isPrimaryAdmin,
  }) async {
    final keys = await ensureKeyMaterial();
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    await db
        .into(db.deviceIdentities)
        .insertOnConflictUpdate(
          DeviceIdentitiesCompanion.insert(
            id: deviceId,
            displayName: displayName,
            platform: platform,
            publicKey: keys.signingPublicKey,
            role: role,
            isPrimaryAdmin: Value(isPrimaryAdmin),
            createdAt: now,
            lastStartedAt: Value(now),
          ),
        );
    return (await (db.select(
      db.deviceIdentities,
    )..where((t) => t.id.equals(deviceId))).getSingle());
  }

  Future<String> exportPublicIdentityJson({required String deviceId}) async {
    final keys = await ensureKeyMaterial();
    return jsonEncode({
      'deviceId': deviceId,
      'signingPublicKey': keys.signingPublicKey,
      'agreementPublicKey': keys.agreementPublicKey,
    });
  }
}
