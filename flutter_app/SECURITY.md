# Security

- Database encrypted with SQLCipher; key generated on first launch and stored in
  the platform keystore. The key is never written to the database or to logs.
- eTrack credentials live only on the admin device, in secure storage. The
  database stores a credential reference, not the secret.
- Logs redact tokens, passwords, signatures and long hex strings.
- Money is integer-only; financial rows are append-only with reversal entries.
- Every business change writes an audit row and an outbox row in the same
  transaction.
- Device identity is Ed25519; pairing tokens are signed and expire in five
  minutes; sync payloads are AES-256-GCM sealed.
- Input validation covers phone numbers, IMEI (15 digits + Luhn), amounts and
  years. Coordinates are validated before storage.
- Tracking is transparent: no covert tracking, no engine immobilisation or
  remote vehicle commands in this product.

## Known residual risks
- A compromised admin device can extract eTrack credentials from memory while a
  request is in flight. The documented mitigation is an optional stateless
  gateway, not part of v1.
- SQLCipher key derivation uses the passphrase form; a 32-byte hex key is used,
  which is equivalent to a raw key with a fixed KDF cost.
- No jailbreak/root detection and no certificate pinning yet.
