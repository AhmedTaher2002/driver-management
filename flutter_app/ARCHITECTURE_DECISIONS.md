# Architecture decisions

## ADR-001 Local-first, no central business database
Accepted. Operational data lives only on devices. Server-side components are
limited to signaling and optional TURN relay, and neither stores business data.

## ADR-002 Drift + SQLCipher for local storage
Accepted. Drift gives typed queries, migrations and compile-time checked
schema. Encryption comes from SQLite 3.x build hooks with `source: sqlcipher`;
`sqlcipher_flutter_libs` is obsolete after sqlite3 3.x and is not used. The key
is generated on first launch and kept in `flutter_secure_storage`.

## ADR-003 Integer money
Accepted. All amounts are integer minor units. No `double` touches money,
including parsing and commission percentages (basis points, half-up rounding).

## ADR-004 Append-only ledger
Accepted. `financial_transactions` is never updated or deleted. Corrections are
`reversal` rows referencing the original. The cached
`driver_financial_accounts` row is a read model rebuilt in the same transaction.

## ADR-005 Outbox in the business transaction
Accepted. Every business write enqueues its sync operation inside the same
database transaction, so a crash cannot leave a change without its outbox row.

## ADR-006 Inbox with primary-key dedupe
Accepted. `sync_inbox.operationId` is the primary key. Applying an operation is
idempotent; duplicates are detected before any write.

## ADR-007 No last-write-wins on money
Accepted. Financial mismatches become `sync_conflicts` rows for the
administrator. Trips may take status updates only when the peer version is
higher and the local trip is not approved.

## ADR-008 Detector state persisted per IMEI
Accepted. The state machine is pure and deterministic; its state row survives
restarts and reboots, which is what prevents duplicate trips.

## ADR-009 One primary admin device
Accepted for v1. Multiple admin devices are explicitly out of scope until
multi-master replication, identity and conflict policy are designed.

## ADR-010 Hand-maintained localisation for now
Accepted with a debt note. A generated ARB workflow is planned once the string
set stabilises; the current table avoids a codegen step in the build.
