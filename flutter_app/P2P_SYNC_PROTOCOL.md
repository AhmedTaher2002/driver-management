# Peer-to-peer sync protocol

## Identity and pairing
Each device generates an Ed25519 signing key and an X25519 agreement key in the
platform keystore. The admin shows a QR containing a `PairingToken`: version,
device id, signing public key, agreement public key, issued/expiry (5 minutes),
nonce, and an Ed25519 signature over those fields. The QR never contains a
private key or an account credential.

The driver scans the token, verifies the signature and expiry, replies with its
own public keys, and both sides derive a shared AES-256 key with X25519 + HKDF
(salt = token nonce). The trusted device is stored locally and can be revoked.

## Transport
WebRTC data channel; the signaling service only exchanges connection metadata
and never sees business payloads. Every message is additionally sealed with
AES-256-GCM.

## Operation flow
1. Authenticate peer, negotiate protocol version.
2. Exchange summaries (per entity type: highest known operation timestamp).
3. Sender pushes outbox operations in order.
4. Receiver inserts into `sync_inbox` (primary key = operation id), applies,
   records the outcome, and acknowledges.
5. Sender marks the outbox row acknowledged only after a valid ack.

## Idempotency and conflicts
Duplicate delivery is a primary-key hit and changes nothing. Financial records
are never merged with last-write-wins: any mismatch becomes a `sync_conflicts`
row for the administrator. Trips accept a status change only from a higher
version, and an approved trip cannot be reopened by a peer. Attachments move in
chunks with SHA-256 verification and are never deleted on the sender before the
receiver confirms storage.

## Status
Crypto, token format, operation model, inbox/outbox and appliers are implemented
and unit-testable. The live WebRTC transport and signaling client are **not**
wired yet, so no two-device sync has been demonstrated.
