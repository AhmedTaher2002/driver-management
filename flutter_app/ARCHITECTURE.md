# Architecture

## Shape

Feature-first clean architecture on top of a local-first data layer.

```
lib/
  app/            app shell: router, theme, session, providers, shared widgets
  core/           money, geo, clock, logging, validation
  domain/         enums and value types shared by every layer
  database/       Drift tables, AppDatabase, migrations, opener
  data/           repositories (Drift-backed) and repository base
  services/       etrack, detection, p2p, backup
  features/       screens grouped by business area
  l10n/           English/Arabic strings
```

Dependencies point inward: UI -> repositories -> database. Provider-specific
DTOs (eTrack JSON) are converted to `Normalized*` models at the client boundary,
so no screen or repository depends on provider field names.

## Local-first

Each device has one encrypted SQLite database. All business operations are
transactions on that database and work with no connectivity. Cross-device data
moves only through the P2P engine.

The admin device is the primary collector for GPS: it authenticates to eTrack,
polls tracking data, detects trips, and distributes authorised records. If the
admin device is offline, tracking data cannot be fetched; nothing pretends
otherwise.

## Money and time

Money is `Money(minorUnits, currency)` with integer arithmetic only. Timestamps
are stored as UTC epoch milliseconds; provider GPS time and local receipt time
are separate columns. Display converts to local time.

## Roles

`AppRole.admin` and `AppRole.driver` are stored per device. The router keeps each
device inside its own route tree. Role checks in repositories are deliberately
absent at this phase: the device role is a UI boundary, and the sync engine is
the enforcement point for what a peer may write.

## Failure model

- Provider outages: cached last known point, explicit `stale` state, no
  fabricated coordinates.
- Sync outages: operations stay in the outbox with retry counters.
- Process death: detector state is persisted per IMEI, so a restart cannot
  create a second trip.
