# Implementation progress

## Phase 1 - repository inspection and architecture: done
- No existing repository was found for this product; the project was created
  from scratch (`flutter create`, org `com.devsquadsolutions`).
- Architecture, folder structure, database schema, eTrack plan, P2P plan,
  Android/iOS compatibility notes and service/cost analysis written.
- Flutter, Android and iOS project configuration in place; app shell builds
  under `flutter analyze` with zero errors.

## Phase 2 - local database foundation: done
- 30 tables, migrations v1, encrypted opener, repositories for drivers,
  vehicles, assignments, commission rules, trips, expenses, fuel, ledger,
  tracking and settings.
- Audit log and outbox written transactionally with each change.
- Navigation, themes, Arabic/English and RTL.

## Phase 3 - business modules: mostly done
Drivers, vehicles, assignment history, trips (manual create, review, approve,
reject, cancel), expenses (submit, approve, reject), fuel records, commission
rules and snapshots, append-only ledger with confirmed/pending balances,
reports from real local data. Attachments and fuel photos are schema-only.

## Phase 4 - eTrack proof of concept: blocked
Client implemented from the official documentation and unit tested, including
the documented signature vector and pagination rules. **No live call has been
made** because there are no eTrack credentials. The proof of concept (device
list, one IMEI, live position, playback, map) cannot be marked complete.

## Phase 5 - automatic trip detection: pipeline done
Engine, settings and persistence implemented and tested. The ingestion pipeline
is now wired end to end: samples are fetched from a GPS feed, stored, replayed
through the engine, and turned into trips, stops and route points.

- `services/tracking/gps_feed.dart` - `GpsFeed` interface with `EtrackGpsFeed`
  (real playback, **unverified**) and `DemoGpsFeed` (deterministic Cairo to
  Alexandria route with a short mid-route stop and a long final stop).
- `services/tracking/trip_ingestion_service.dart` - fetch, store, replay, apply.
  Idempotent: samples deduplicate on (imei, gpsTime, source) and trip ids come
  from the start minute, so replaying a window never duplicates a trip. The open
  trip row in the database is the source of truth, so a restart mid-trip
  continues that trip instead of opening a second one.
- `TripRepository.createAutomatic / appendRoutePoints / recordStop /
  completeAutomatic / updatePrice` - trip lifecycle for detected trips, with
  audit and outbox entries in the same transaction. `updatePrice` recomputes the
  commission with the rules active on the trip date.
- Tracking screen: "Pull GPS data" runs the pipeline for every device linked to
  a vehicle and reports points / trips started / trips completed. It says on the
  screen that the pull uses the demo feed until an eTrack account exists.

Tests (`test/database/trip_ingestion_test.dart`): a playback window produces one
pending-review trip with the assigned driver, >100 km distance, route points and
a recorded stop; replaying the window adds nothing; a device with no vehicle
records points but creates no trip; setting a price stores it and keeps the trip
pending.

## Phase 6-7 - P2P: transport and session done, device proof outstanding
Identity, pairing token, envelope, outbox/inbox and idempotent appliers are
implemented, and now so are the transport layers:

- `transport/sync_transport.dart` - transport-agnostic frames (hello,
  operations, ack, error) plus an in-memory channel for tests.
- `transport/sync_session.dart` - one session: push the pending outbox, apply
  what the peer sends through `SyncEngine`, acknowledge, mark the outbox
  acknowledged. Applying is idempotent, so a lost ack costs a resend, not a
  duplicate row.
- `transport/webrtc_transport.dart` - WebRTC data channel (offer/answer/ICE),
  LAN only: no STUN/TURN. **Compile-checked, never run on a device.**
- `transport/lan_signaling.dart` - UDP broadcast discovery plus offer/answer/
  candidate exchange, no server. Message codec tested; sockets not exercised.
- `sync_coordinator.dart` + sync screen - nearby device list, pair and sync,
  with the result shown on screen and an on-screen note that the two-device
  proof is outstanding.

Tests: a trip created on device A reaches device B with the same number and
price, A's outbox becomes acknowledged, a second session sends nothing and
creates no duplicate, and frames round-trip through JSON.

Still missing: attachment bytes over the channel (chunking), the manual
offer/answer code fallback for networks that block broadcast, reconnect/backoff,
and a real two-phone sync run.

## Phase 8 - reports, maps, backup, security: partial
Reports and settings are real. The trip route map and attachment capture are now
built:

- `features/trips/trip_route_map.dart` + `core/geo/route_bounds.dart` - offline
  schematic route view drawn on a canvas (no tiles, no network): polyline, start
  and end markers, aspect-corrected projection. Unit tested in
  `test/core/route_bounds_test.dart`.
- `services/attachments/attachment_service.dart` +
  `data/repositories/attachment_repository.dart` - photos are copied into app
  storage, hashed with SHA-256, recorded with owner type/id and audited. The
  outbox entry carries metadata only and says `fileTransferred: false`, because
  peer file transfer is not implemented yet.
- UI: attachments strip on the trip detail screen and on each expense row (pick
  from gallery, preview, long-press to delete); trip detail also shows the route
  map, stops, and an admin price editor.

Backup export is wired: the backup screen asks for a passphrase (confirmed,
minimum 8 characters), picks a destination folder, writes the encrypted archive
(database + attachments + manifest), records it in backup history and stores the
last-backup timestamp. Restore still has no screen.

## Phase 9 - production builds: not started
No APK/AAB and no iOS archive; the environment lacks the toolchains.

## Next tasks
1. Real eTrack credentials via a secure vault link, then run the Phase 4 proof
   and switch `gpsFeedProvider` from `DemoGpsFeed` to `EtrackGpsFeed`.
2. WebRTC transport + signaling, then a two-device sync proof.
3. Attachment bytes over P2P (chunking), so `fileTransferred` can become true.
4. Restore UI and a scheduled backup reminder.
5. Android build on a proper machine, then iOS on macOS.
6. Optional: real map tiles behind a provider, offline tile cache.

## Phase 8b — restore from backup

- `BackupService.inspectBackup` opens an archive, decrypts it and checks every
  file hash without writing anything, so the user sees what is inside first.
- `BackupService.restoreBackup` returns a `BackupManifest` and writes only into
  the folder it is given; it never touches the live database.
- `BackupRestoreService` stages a restore under `<app support>/restore/restore-<stamp>/`
  with `restored-app.db` and the attachments tree.
- `RestoreScreen` (`/admin/restore`): pick a `.fsbk`, enter the passphrase,
  inspect, confirm, then see where the copy landed. Reachable from the backup
  screen.
- Not done: swapping the staged database in on next start. The screen says so.

## Phase 7b — attachment bytes over sync

- `SyncFrame` carries a `data` map; file frames are `fileStart`, `fileChunk`,
  `fileEnd`, `fileAck`, `fileReject`.
- `AttachmentChunker` (48 KB), `AttachmentSender`, `AttachmentReceiver`; the
  receiver verifies SHA-256 before it writes anything.
- A local attachment is queued with `fileTransferred: false`; the flag flips to
  true when the peer acknowledges the file. Files that arrive from a peer are
  not announced back.
- `SyncEngine` ignores `attachment` operations: metadata alone would create a
  row pointing at a file that is not on this device.
- Tested over `InMemorySyncChannel` only. No real two-device run yet.

## Phase 9 — driver entries

- Fuel: `FuelRepository.create` now writes inside a transaction with an audit
  row and a queued sync operation. A reading below the vehicle's last odometer
  is refused with `OdometerRegressionException` instead of being stored.
- Maintenance: new `MaintenanceRecords` table and `MaintenanceType`
  (oil change, tyres, brakes, electrical, mechanical, wash, other), schema v2.
- Toll cards: new `TollCards` table (name, optional number, active flag) and
  `Expenses.tollCardId`. Spending per card comes from
  `TollCardRepository.spendByCard()`. No balance or top-up: that is deliberately
  left for later.
- `DriverEntryScreen` (`/driver/entry`, `/admin/entries`): four tabs — fuel,
  expense, toll card, maintenance — each with an optional photo picker that
  stores photos through `AttachmentService` (copy, SHA-256, audit row).
- `TollCardsScreen` (`/admin/toll-cards`, `/driver/toll-cards`): cards with
  their total spend; admins add cards and switch them on or off.
- Migration: v2 creates the two tables and adds `expenses.tollCardId`.
- Not verified: no device or emulator was available, so the screens have been
  compiled and analysed but never run.

## Phase 10 — owner account and commission control

- `VehicleAccountScreen` (`/admin/vehicle-account`): one card per vehicle with
  transport revenue, driver commission, fuel, maintenance, toll cards, other
  expenses and the owner's net, each on its own line.
- `CommissionRulesScreen` (`/admin/commission`): the admin edits the percentage
  and switches rules on or off. `CommissionRuleRepository.ensureDefaultRule`
  creates the fleet-wide 20% rule when none exists, and `updateValue` records
  an audit row and a sync operation.
- Expenses entered by a driver can name the vehicle, so the account screen can
  attribute them. An expense without a vehicle is not counted per vehicle.
- Percentage rules apply to the whole trip price, not to a net figure.

Only approved expenses count in the owner account: a pending expense is the
driver's claim until the admin approves it, and a rejected one never was a cost.
Fuel and maintenance records have no approval step, so they count as recorded.

## Phase 11 — settlement for a period

- `buildSettlement` in `lib/services/finance/settlement.dart` produces, for a
  date range: per vehicle revenue, fuel, maintenance, toll cards, other
  expenses, commission, vehicle net and owner net; per driver commission and
  trip count; and the three totals.
  - صافي دخل العربية = revenue - approved expenses.
  - صافي دخل السواق = sum of trip commissions.
  - صافي دخل صاحب العربية = vehicle net - commission.
- Only approved trips and approved expenses count; fuel and maintenance have no
  approval step.
- `SettlementScreen` (`/admin/settlement`, linked from reports) picks the period
  and shows every line separately.
- The formulas live in one function so a change to the equation is one edit.

## Phase 12 — approvals for fuel and maintenance

- `FuelRecords` and `MaintenanceRecords` gained `approvalStatus`,
  `rejectionReason` and `reviewedAt` (schema v3). Rows created before this
  change default to approved; new driver entries are pending.
- `FuelRepository.review` and `MaintenanceRepository.review` approve or reject
  with an audit row and a queued status change, the same way expenses work.
- The vehicle account and the settlement count approved fuel and maintenance
  only.
- `ApprovalsScreen` (`/admin/approvals`, linked from reports) lists pending
  fuel, maintenance and expenses with approve and reject buttons.
- Migration v2 -> v3 adds the columns without touching existing data.

## Phase 13 — driver statements and payouts

- `Trips.settledAt` and `Trips.settlementTransactionId` (schema v4) record which
  payment covered a trip's commission.
- `DriverStatementRepository.statement` returns the approved trips of a period,
  their commission, what is still due, and the period's payments, advances,
  deductions and bonuses, plus the ledger balance.
- `payDue` writes one `payment` ledger entry for the unpaid commission, marks
  each trip settled with that payment, and audits and queues every change. It
  re-reads the trips inside the transaction, so a trip cannot be paid twice;
  a period with nothing unpaid throws `NothingToPayException`.
- `DriverStatementScreen` (`/admin/driver-statement`, linked from reports): pick
  the driver and the period, see every line, and pay only what is left.

## Phase 14 — manual ledger entries

- `LedgerEntryScreen` (`/admin/ledger-entry`, linked from reports, admin only):
  advance, deduction or bonus with amount, date, note and an optional receipt
  photo.
- Entries go through `FinanceRepository.append`, which writes the ledger row,
  refreshes the cached balance, audits it and queues it for sync.
- Receipts attach with the new `AttachmentOwnerType.financialTransaction`,
  keyed by the ledger entry id.
- The driver statement shows the period's advances, deductions and bonuses, and
  the balance reflects them (bonus credit, advance and deduction debit).

## Phase 15 — CSV export

- `CsvExportService` builds and writes CSV for the driver statement and the
  settlement: UTF-8 with a BOM (so Excel shows Arabic), proper quoting, money in
  major units with two decimals.
- Both screens have an "Export CSV" button that writes the file to the app's
  temporary folder and opens the system share sheet. No network, no new
  dependency.
- PDF and xlsx are deliberately left out: both need a package the project does
  not have, and PDF needs an embedded Arabic font.
- Not verified on a device: the share sheet is platform code and was never run.

