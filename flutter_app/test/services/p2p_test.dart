import 'package:fleet_system/services/p2p/p2p_crypto.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('signature verifies and tampering is rejected', () async {
    final keys = await P2pCrypto.generateKeyMaterial();
    final signature = await P2pCrypto.sign(
      message: 'pairing-payload',
      signingPrivateKeyBase64: keys.signingPrivateKey,
    );
    expect(
      await P2pCrypto.verify(
        message: 'pairing-payload',
        signatureBase64: signature,
        publicKeyBase64: keys.signingPublicKey,
      ),
      isTrue,
    );
    expect(
      await P2pCrypto.verify(
        message: 'pairing-payload-changed',
        signatureBase64: signature,
        publicKeyBase64: keys.signingPublicKey,
      ),
      isFalse,
    );
  });

  test(
    'both devices derive the same shared key and can exchange an envelope',
    () async {
      final admin = await P2pCrypto.generateKeyMaterial();
      final driver = await P2pCrypto.generateKeyMaterial();
      final adminKey = await P2pCrypto.deriveSharedKey(
        agreementPrivateKeyBase64: admin.agreementPrivateKey,
        remoteAgreementPublicKeyBase64: driver.agreementPublicKey,
        salt: 'nonce-1',
      );
      final driverKey = await P2pCrypto.deriveSharedKey(
        agreementPrivateKeyBase64: driver.agreementPrivateKey,
        remoteAgreementPublicKeyBase64: admin.agreementPublicKey,
        salt: 'nonce-1',
      );
      final envelope = await P2pCrypto.encryptJson({
        'entityType': 'trip',
        'id': 'abc',
      }, adminKey);
      final decoded = await P2pCrypto.decryptJson(
        EncryptedPayload.fromJsonString(envelope.toJsonString()),
        driverKey,
      );
      expect(decoded['id'], 'abc');

      final other = await P2pCrypto.generateKeyMaterial();
      final wrongKey = await P2pCrypto.deriveSharedKey(
        agreementPrivateKeyBase64: other.agreementPrivateKey,
        remoteAgreementPublicKeyBase64: admin.agreementPublicKey,
        salt: 'nonce-1',
      );
      expect(
        () => P2pCrypto.decryptJson(envelope, wrongKey),
        throwsA(anything),
      );
    },
  );

  test('pairing token round-trips, expires and rejects tampering', () async {
    final keys = await P2pCrypto.generateKeyMaterial();
    final service = PairingTokenService();
    final now = DateTime.utc(2026, 12, 5, 10);
    final token = await service.create(
      adminDeviceId: 'admin-1',
      signingPrivateKeyBase64: keys.signingPrivateKey,
      signingPublicKeyBase64: keys.signingPublicKey,
      agreementPublicKeyBase64: keys.agreementPublicKey,
      now: now,
    );
    final decoded = PairingToken.decode(token.encode());
    expect(
      await service.verify(decoded, now: now.add(const Duration(minutes: 1))),
      isTrue,
    );
    expect(
      await service.verify(decoded, now: now.add(const Duration(minutes: 6))),
      isFalse,
    );

    final tampered = PairingToken(
      version: decoded.version,
      adminDeviceId: 'attacker',
      adminSigningPublicKey: decoded.adminSigningPublicKey,
      adminAgreementPublicKey: decoded.adminAgreementPublicKey,
      issuedAt: decoded.issuedAt,
      expiresAt: decoded.expiresAt,
      nonce: decoded.nonce,
      signature: decoded.signature,
    );
    expect(await service.verify(tampered, now: now), isFalse);
  });
}
