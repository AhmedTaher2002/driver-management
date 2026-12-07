# Database schema

SQLite via Drift, schema version 1, foreign keys enabled per connection.

## Master data
- `drivers` - profile, licence, active flag, optional device identity, version.
- `vehicles` - registration (unique), name, type, brand/model/year, chassis.
- `vehicle_assignments` - one row per assignment period; the open row
  (`unassigned_at IS NULL`) is the current driver. Trips keep their own
  `driver_id`, so reassignment never rewrites history.
- `commission_rules` - percentage (basis points) or fixed amount, optional
  driver/vehicle scope, effective window.

## Tracking
- `tracking_provider_accounts` - provider account and a secure-storage
  credential reference; the secret is never in the database.
- `tracking_devices` - IMEI (unique), provider metadata, optional vehicle link.
- `tracking_points` - normalised samples, unique on (imei, gps_time, source).
- `vehicle_movement_events` - ACC/movement/online events from the provider.
- `trip_detection_states` - persisted detector state keyed by IMEI.

## Operations
- `trips` - trip number (unique), driver, vehicle, source, coordinates, times,
  distance in metres, provider mileage kept separate, price, commission snapshot,
  status, detection metadata, version.
- `trip_stops`, `trip_route_points` (unique trip+gps time),
  `loading_operations`, `unloading_operations`.
- `expenses` - category, amount, approval status, rejection reason.
- `fuel_records` - quantity in thousandths of a litre, unit price, derived total.
- `attachments` - owner, kind, path, MIME, size, SHA-256, transfer time.
- `commission_snapshots` - one per trip, immutable JSON of the applied rule.
- `notifications`.

## Finance
- `driver_financial_accounts` - cached confirmed and pending totals per driver.
- `financial_transactions` - append-only, signed minor units, type, related trip,
  reversal link, approval status, version.

## Sync and system
- `device_identities`, `trusted_devices` (revocation timestamp).
- `sync_outbox`, `sync_inbox`, `sync_history`, `sync_conflicts`.
- `audit_logs`, `backup_history`, `app_settings`.

## Migration strategy
`schemaVersion = 1`. Each future change adds a `MigrationStrategy.onUpgrade`
step; migrations must be additive or explicitly backfilled. Backup manifests
carry the schema version so a restore can refuse incompatible data.
