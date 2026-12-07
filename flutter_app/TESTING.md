# Testing

## Automated (current)
`flutter test` - 25 tests, all passing:
- Money: parsing, integer arithmetic, basis-point rounding, formatting,
  currency mismatch.
- Ledger: signs per transaction type, reversal mirroring, rejection of
  non-positive entries.
- Commission: percentage and fixed rules, specificity resolution, effective
  window.
- Trip detection: ACC-only, single sample, sustained movement, restart without
  duplicate trip, short vs long stop, GPS gap uncertainty, invalid coordinates.
- eTrack: documented signature vector, lowercase hex, mileage window rules.
- P2P: signature verification and tamper rejection, X25519 shared-key agreement
  from both sides, AES-GCM envelope round trip and wrong-key failure, pairing
  token round trip, expiry and tamper rejection.

## Planned
- Drift repository tests against an in-memory database (assignment history,
  unique trip numbers, ledger rebuild).
- Sync engine tests: duplicate operation, financial conflict, approved-trip
  reopen refusal.
- Pairing token: expiry, tampering, wrong key.
- Golden screenshot tests for the main screens.
- eTrack integration test with real credentials (blocked until an account
  exists).
- P2P tests on two physical devices, Android and iOS.

## Not tested
Anything that needs a device: background execution, notifications, camera,
WebRTC, iOS lifecycle.
