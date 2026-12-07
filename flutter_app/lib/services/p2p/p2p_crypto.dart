import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';

class DeviceKeyMaterial {
  const DeviceKeyMaterial({
    required this.signingPrivateKey,
    required this.signingPublicKey,
    required this.agreementPrivateKey,
    required this.agreementPublicKey,
  });

  final String signingPrivateKey;
  final String signingPublicKey;
  final String agreementPrivateKey;
  final String agreementPublicKey;

  Map<String, Object?> toJson() => {
    'signingPrivateKey': signingPrivateKey,
    'signingPublicKey': signingPublicKey,
    'agreementPrivateKey': agreementPrivateKey,
    'agreementPublicKey': agreementPublicKey,
  };
}

class EncryptedPayload {
  const EncryptedPayload({
    required this.nonce,
    required this.cipherText,
    required this.mac,
  });

  final String nonce;
  final String cipherText;
  final String mac;

  String toJsonString() => jsonEncode({'n': nonce, 'c': cipherText, 'm': mac});

  static EncryptedPayload fromJsonString(String value) {
    final json = jsonDecode(value) as Map<String, dynamic>;
    return EncryptedPayload(
      nonce: json['n'] as String,
      cipherText: json['c'] as String,
      mac: json['m'] as String,
    );
  }
}

/// Cryptographic primitives for device pairing and the encrypted sync channel.
///
/// Identity keys are Ed25519 (signatures), key agreement is X25519, and the
/// data channel payload is encrypted with AES-256-GCM on top of WebRTC's own
/// DTLS encryption.
class P2pCrypto {
  const P2pCrypto._();

  static final Ed25519 _ed25519 = Ed25519();
  static final X25519 _x25519 = X25519();
  static final AesGcm _aes = AesGcm.with256bits();

  static Future<DeviceKeyMaterial> generateKeyMaterial() async {
    final signing = await _ed25519.newKeyPair();
    final agreement = await _x25519.newKeyPair();
    final signingPrivate = await signing.extractPrivateKeyBytes();
    final agreementPrivate = await agreement.extractPrivateKeyBytes();
    final signingPublic = await signing.extractPublicKey();
    final agreementPublic = await agreement.extractPublicKey();
    return DeviceKeyMaterial(
      signingPrivateKey: base64Encode(signingPrivate),
      signingPublicKey: base64Encode(signingPublic.bytes),
      agreementPrivateKey: base64Encode(agreementPrivate),
      agreementPublicKey: base64Encode(agreementPublic.bytes),
    );
  }

  static Future<String> sign({
    required String message,
    required String signingPrivateKeyBase64,
  }) async {
    final keyPair = await _ed25519.newKeyPairFromSeed(
      base64Decode(signingPrivateKeyBase64),
    );
    final signature = await _ed25519.sign(
      utf8.encode(message),
      keyPair: keyPair,
    );
    return base64Encode(signature.bytes);
  }

  static Future<bool> verify({
    required String message,
    required String signatureBase64,
    required String publicKeyBase64,
  }) async {
    try {
      final publicKey = SimplePublicKey(
        base64Decode(publicKeyBase64),
        type: KeyPairType.ed25519,
      );
      return await _ed25519.verify(
        utf8.encode(message),
        signature: Signature(
          base64Decode(signatureBase64),
          publicKey: publicKey,
        ),
      );
    } catch (_) {
      return false;
    }
  }

  static Future<SecretKey> deriveSharedKey({
    required String agreementPrivateKeyBase64,
    required String remoteAgreementPublicKeyBase64,
    required String salt,
  }) async {
    final keyPair = await _x25519.newKeyPairFromSeed(
      base64Decode(agreementPrivateKeyBase64),
    );
    final remote = SimplePublicKey(
      base64Decode(remoteAgreementPublicKeyBase64),
      type: KeyPairType.x25519,
    );
    final shared = await _x25519.sharedSecretKey(
      keyPair: keyPair,
      remotePublicKey: remote,
    );
    final hkdf = Hkdf(hmac: Hmac.sha256(), outputLength: 32);
    return hkdf.deriveKey(
      secretKey: shared,
      nonce: utf8.encode(salt),
      info: utf8.encode('fleet-system-sync-v1'),
    );
  }

  static Future<EncryptedPayload> encryptJson(
    Map<String, Object?> payload,
    SecretKey key,
  ) async {
    final nonce = _randomBytes(12);
    final box = await _aes.encrypt(
      utf8.encode(jsonEncode(payload)),
      secretKey: key,
      nonce: nonce,
    );
    return EncryptedPayload(
      nonce: base64Encode(box.nonce),
      cipherText: base64Encode(box.cipherText),
      mac: base64Encode(box.mac.bytes),
    );
  }

  static Future<Map<String, Object?>> decryptJson(
    EncryptedPayload payload,
    SecretKey key,
  ) async {
    final box = SecretBox(
      base64Decode(payload.cipherText),
      nonce: base64Decode(payload.nonce),
      mac: Mac(base64Decode(payload.mac)),
    );
    final clear = await _aes.decrypt(box, secretKey: key);
    return jsonDecode(utf8.decode(clear)) as Map<String, Object?>;
  }

  static List<int> _randomBytes(int length) {
    final random = Random.secure();
    return List<int>.generate(length, (_) => random.nextInt(256));
  }
}

/// Short-lived pairing token carried in the admin's QR code.
///
/// The QR never contains a long-lived private key or an account credential: it
/// carries a public agreement key, a nonce and an expiry, signed by the admin
/// device's identity key.
class PairingToken {
  const PairingToken({
    required this.version,
    required this.adminDeviceId,
    required this.adminSigningPublicKey,
    required this.adminAgreementPublicKey,
    required this.issuedAt,
    required this.expiresAt,
    required this.nonce,
    required this.signature,
  });

  final int version;
  final String adminDeviceId;
  final String adminSigningPublicKey;
  final String adminAgreementPublicKey;
  final DateTime issuedAt;
  final DateTime expiresAt;
  final String nonce;
  final String signature;

  Map<String, Object?> _signedBody() => {
    'v': version,
    'd': adminDeviceId,
    's': adminSigningPublicKey,
    'a': adminAgreementPublicKey,
    'i': issuedAt.toUtc().millisecondsSinceEpoch,
    'e': expiresAt.toUtc().millisecondsSinceEpoch,
    'n': nonce,
  };

  String get signedBody => jsonEncode(_signedBody());

  Map<String, Object?> toJson() => {..._signedBody(), 'sig': signature};

  String encode() => base64Url.encode(utf8.encode(jsonEncode(toJson())));

  static PairingToken decode(String encoded) {
    final json = jsonDecode(
      utf8.decode(base64Url.decode(encoded)),
    ) as Map<String, dynamic>;
    return PairingToken(
      version: json['v'] as int,
      adminDeviceId: json['d'] as String,
      adminSigningPublicKey: json['s'] as String,
      adminAgreementPublicKey: json['a'] as String,
      issuedAt: DateTime.fromMillisecondsSinceEpoch(
        json['i'] as int,
        isUtc: true,
      ),
      expiresAt: DateTime.fromMillisecondsSinceEpoch(
        json['e'] as int,
        isUtc: true,
      ),
      nonce: json['n'] as String,
      signature: json['sig'] as String,
    );
  }
}

class PairingTokenService {
  const PairingTokenService({this.lifetime = const Duration(minutes: 5)});

  final Duration lifetime;

  Future<PairingToken> create({
    required String adminDeviceId,
    required String signingPrivateKeyBase64,
    required String signingPublicKeyBase64,
    required String agreementPublicKeyBase64,
    DateTime? now,
  }) async {
    final issued = (now ?? DateTime.now().toUtc());
    final nonce = base64Url.encode(P2pCrypto._randomBytes(16));
    final unsigned = PairingToken(
      version: 1,
      adminDeviceId: adminDeviceId,
      adminSigningPublicKey: signingPublicKeyBase64,
      adminAgreementPublicKey: agreementPublicKeyBase64,
      issuedAt: issued,
      expiresAt: issued.add(lifetime),
      nonce: nonce,
      signature: '',
    );
    final signature = await P2pCrypto.sign(
      message: unsigned.signedBody,
      signingPrivateKeyBase64: signingPrivateKeyBase64,
    );
    return PairingToken(
      version: unsigned.version,
      adminDeviceId: unsigned.adminDeviceId,
      adminSigningPublicKey: unsigned.adminSigningPublicKey,
      adminAgreementPublicKey: unsigned.adminAgreementPublicKey,
      issuedAt: unsigned.issuedAt,
      expiresAt: unsigned.expiresAt,
      nonce: unsigned.nonce,
      signature: signature,
    );
  }

  Future<bool> verify(PairingToken token, {DateTime? now}) async {
    final current = now ?? DateTime.now().toUtc();
    if (token.version != 1) return false;
    if (current.isAfter(token.expiresAt)) return false;
    if (token.expiresAt.difference(token.issuedAt) >
        const Duration(minutes: 15))
      return false;
    return P2pCrypto.verify(
      message: token.signedBody,
      signatureBase64: token.signature,
      publicKeyBase64: token.adminSigningPublicKey,
    );
  }
}
