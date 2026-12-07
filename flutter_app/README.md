# Fleet Manager

Offline-first driver, fleet, trips and financial management for Android and iOS.
Flutter + Drift/SQLite (SQLCipher) + Riverpod + GoRouter, with eTrack GPS
integration and peer-to-peer sync between trusted devices. There is no central
business database: every device owns its data.

## Status (Phase 1 complete, Phase 2 in progress)

Implemented and tested:
- Flutter project configured for Android and iOS with an encrypted local database.
- Full Drift schema for master data, tracking, operations, finance, sync and audit.
- Repositories with audit logging and an outbox entry written in the same
  transaction as every business change.
- Integer-only money type, append-only driver ledger, commission calculator.
- Automatic trip detection state machine (pure Dart, unit tested).
- eTrack Open API client with the documented endpoints, limits, pagination and
  signature algorithm (unit tested against the provider's own example).
- P2P crypto: device identities (Ed25519 + X25519), signed short-lived pairing
  tokens, AES-256-GCM envelope, and a sync engine that applies operations
  exactly once.
- Admin and driver UI shell: dashboards, vehicles, drivers, trips, expenses,
  accounts/ledger, reports, tracking, sync, backup, settings, Arabic/English, RTL.

Not yet verified or not yet built:
- Real eTrack calls: no account credentials exist yet. The client is exercised
  only against unit tests; it is **not** proven against the live provider.
- WebRTC transport and signaling: protocol, crypto and applier are implemented;
  the live data channel is not wired.
- Android APK/AAB and iOS builds: no Android SDK or macOS toolchain in the build
  environment. See ANDROID_BUILD.md and IOS_BUILD.md.
- Attachment capture, maps rendering and the backup UI destination picker.

## Run

```
flutter pub get
flutter analyze
flutter test
flutter run
```

The database key is generated on first launch and stored in the platform
keystore; the database is opened with `PRAGMA key` before any other statement.

## Documentation

ARCHITECTURE.md, ARCHITECTURE_DECISIONS.md, DATABASE_SCHEMA.md,
ETRACK_INTEGRATION.md, AUTOMATIC_TRIP_DETECTION.md, P2P_SYNC_PROTOCOL.md,
SECURITY.md, PRIVACY.md, BACKUP_AND_RECOVERY.md, ANDROID_BUILD.md,
IOS_BUILD.md, TESTING.md, IMPLEMENTATION_PROGRESS.md.
