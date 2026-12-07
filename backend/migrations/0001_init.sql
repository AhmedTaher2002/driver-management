-- Fleet backend, first slice: tenancy, accounts, fleet, trips, expenses,
-- attachments, the driver ledger, settlements and the audit log.
--
-- Every tenant-owned row carries owner_id so a query can never cross tenants by
-- accident: the API adds the owner filter from the signed-in account, and the
-- indexes below make that the natural access path.
--
-- Ids are UUIDs generated on the device, so a row created offline keeps its id
-- when it reaches the server. version + updated_at are the conflict pair the
-- sync slice will use.

PRAGMA foreign_keys = ON;

CREATE TABLE owners (
  id TEXT PRIMARY KEY,
  company TEXT NOT NULL,
  name TEXT NOT NULL,
  phone TEXT,
  email TEXT,
  active INTEGER NOT NULL DEFAULT 1,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  version INTEGER NOT NULL DEFAULT 1
);

CREATE TABLE drivers (
  id TEXT PRIMARY KEY,
  owner_id TEXT NOT NULL REFERENCES owners(id),
  name TEXT NOT NULL,
  phone TEXT,
  licence TEXT,
  active INTEGER NOT NULL DEFAULT 1,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  version INTEGER NOT NULL DEFAULT 1
);
CREATE INDEX drivers_owner ON drivers(owner_id);

CREATE TABLE vehicles (
  id TEXT PRIMARY KEY,
  owner_id TEXT NOT NULL REFERENCES owners(id),
  plate TEXT NOT NULL,
  name TEXT NOT NULL,
  brand TEXT,
  model TEXT,
  driver_id TEXT REFERENCES drivers(id),
  active INTEGER NOT NULL DEFAULT 1,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  version INTEGER NOT NULL DEFAULT 1
);
CREATE INDEX vehicles_owner ON vehicles(owner_id);
CREATE UNIQUE INDEX vehicles_owner_plate ON vehicles(owner_id, plate);

CREATE TABLE vehicle_assignments (
  id TEXT PRIMARY KEY,
  owner_id TEXT NOT NULL REFERENCES owners(id),
  vehicle_id TEXT NOT NULL REFERENCES vehicles(id),
  driver_id TEXT NOT NULL REFERENCES drivers(id),
  from_date INTEGER NOT NULL,
  to_date INTEGER,
  created_at INTEGER NOT NULL
);
CREATE INDEX vehicle_assignments_vehicle ON vehicle_assignments(vehicle_id);
CREATE INDEX vehicle_assignments_driver ON vehicle_assignments(driver_id);

CREATE TABLE commission_rules (
  id TEXT PRIMARY KEY,
  owner_id TEXT NOT NULL REFERENCES owners(id),
  vehicle_id TEXT REFERENCES vehicles(id),
  basis TEXT NOT NULL CHECK (basis IN ('percent', 'fixed')),
  value_bp INTEGER NOT NULL DEFAULT 0,
  fixed_minor INTEGER NOT NULL DEFAULT 0,
  effective_from INTEGER NOT NULL,
  effective_to INTEGER,
  created_at INTEGER NOT NULL
);
CREATE INDEX commission_rules_owner ON commission_rules(owner_id);

-- One login table for the three roles. owner_admin is tied to an owner,
-- driver to a driver (and to that driver's owner), super_admin to neither.
CREATE TABLE accounts (
  id TEXT PRIMARY KEY,
  email TEXT UNIQUE,
  phone TEXT UNIQUE,
  name TEXT NOT NULL,
  role TEXT NOT NULL CHECK (role IN ('super_admin', 'owner_admin', 'driver')),
  owner_id TEXT REFERENCES owners(id),
  driver_id TEXT REFERENCES drivers(id),
  password_hash TEXT NOT NULL,
  password_salt TEXT NOT NULL,
  password_iterations INTEGER NOT NULL,
  active INTEGER NOT NULL DEFAULT 1,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  CHECK (
    (role = 'super_admin' AND owner_id IS NULL AND driver_id IS NULL)
    OR (role = 'owner_admin' AND owner_id IS NOT NULL AND driver_id IS NULL)
    OR (role = 'driver' AND owner_id IS NOT NULL AND driver_id IS NOT NULL)
  )
);
CREATE INDEX accounts_owner ON accounts(owner_id);

-- Sessions are rows, not signed tokens, so a logout or a revoked device takes
-- effect on the next request. Only the SHA-256 of the token is stored.
CREATE TABLE sessions (
  id TEXT PRIMARY KEY,
  account_id TEXT NOT NULL REFERENCES accounts(id),
  token_hash TEXT NOT NULL UNIQUE,
  created_at INTEGER NOT NULL,
  expires_at INTEGER NOT NULL,
  revoked_at INTEGER,
  user_agent TEXT
);
CREATE INDEX sessions_account ON sessions(account_id);

CREATE TABLE trips (
  id TEXT PRIMARY KEY,
  owner_id TEXT NOT NULL REFERENCES owners(id),
  vehicle_id TEXT NOT NULL REFERENCES vehicles(id),
  driver_id TEXT REFERENCES drivers(id),
  number TEXT NOT NULL,
  source TEXT NOT NULL CHECK (source IN ('automatic_gps', 'driver_manual', 'admin_manual')),
  loading_location TEXT,
  unloading_location TEXT,
  start_time INTEGER NOT NULL,
  end_time INTEGER,
  distance_m INTEGER NOT NULL DEFAULT 0,
  price_minor INTEGER NOT NULL DEFAULT 0,
  commission_minor INTEGER,
  currency TEXT NOT NULL DEFAULT 'EGP',
  status TEXT NOT NULL CHECK (status IN ('draft', 'pending_review', 'approved', 'rejected', 'cancelled')),
  settled_at INTEGER,
  notes TEXT,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  version INTEGER NOT NULL DEFAULT 1
);
CREATE INDEX trips_owner_time ON trips(owner_id, start_time);
CREATE INDEX trips_vehicle_time ON trips(vehicle_id, start_time);
CREATE INDEX trips_driver_time ON trips(driver_id, start_time);
CREATE UNIQUE INDEX trips_owner_number ON trips(owner_id, number);

CREATE TABLE trip_stops (
  id TEXT PRIMARY KEY,
  owner_id TEXT NOT NULL REFERENCES owners(id),
  trip_id TEXT NOT NULL REFERENCES trips(id),
  seq INTEGER NOT NULL,
  kind TEXT NOT NULL CHECK (kind IN ('loading', 'unloading', 'waypoint')),
  label TEXT,
  latitude REAL,
  longitude REAL,
  occurred_at INTEGER,
  created_at INTEGER NOT NULL
);
CREATE INDEX trip_stops_trip ON trip_stops(trip_id, seq);

CREATE TABLE expenses (
  id TEXT PRIMARY KEY,
  owner_id TEXT NOT NULL REFERENCES owners(id),
  trip_id TEXT REFERENCES trips(id),
  driver_id TEXT REFERENCES drivers(id),
  vehicle_id TEXT REFERENCES vehicles(id),
  category TEXT NOT NULL CHECK (category IN ('fuel', 'road_card', 'tolls', 'maintenance', 'food', 'accommodation', 'other')),
  amount_minor INTEGER NOT NULL,
  currency TEXT NOT NULL DEFAULT 'EGP',
  description TEXT,
  expense_date INTEGER NOT NULL,
  approval_status TEXT NOT NULL CHECK (approval_status IN ('pending', 'approved', 'rejected')),
  rejection_reason TEXT,
  reviewed_by TEXT REFERENCES accounts(id),
  reviewed_at INTEGER,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  version INTEGER NOT NULL DEFAULT 1
);
CREATE INDEX expenses_owner_date ON expenses(owner_id, expense_date);
CREATE INDEX expenses_driver_date ON expenses(driver_id, expense_date);
CREATE INDEX expenses_vehicle_date ON expenses(vehicle_id, expense_date);

-- Files live in R2; this table is the pointer a device syncs.
CREATE TABLE attachments (
  id TEXT PRIMARY KEY,
  owner_id TEXT NOT NULL REFERENCES owners(id),
  entity_type TEXT NOT NULL CHECK (entity_type IN ('expense', 'trip', 'maintenance', 'settlement')),
  entity_id TEXT NOT NULL,
  r2_key TEXT NOT NULL,
  filename TEXT NOT NULL,
  mime_type TEXT NOT NULL,
  byte_size INTEGER NOT NULL,
  uploaded_by TEXT REFERENCES accounts(id),
  created_at INTEGER NOT NULL
);
CREATE INDEX attachments_entity ON attachments(entity_type, entity_id);

CREATE TABLE driver_financial_accounts (
  id TEXT PRIMARY KEY,
  owner_id TEXT NOT NULL REFERENCES owners(id),
  driver_id TEXT NOT NULL REFERENCES drivers(id),
  currency TEXT NOT NULL DEFAULT 'EGP',
  created_at INTEGER NOT NULL,
  UNIQUE (owner_id, driver_id)
);

-- Append-only money ledger. A row is never rewritten: a correction is a new
-- row. commission_minor on a trip becomes exactly one 'commission' row.
CREATE TABLE financial_transactions (
  id TEXT PRIMARY KEY,
  owner_id TEXT NOT NULL REFERENCES owners(id),
  driver_id TEXT NOT NULL REFERENCES drivers(id),
  trip_id TEXT REFERENCES trips(id),
  type TEXT NOT NULL CHECK (type IN ('commission', 'payment', 'advance', 'deduction', 'bonus')),
  amount_minor INTEGER NOT NULL,
  currency TEXT NOT NULL DEFAULT 'EGP',
  note TEXT,
  status TEXT NOT NULL CHECK (status IN ('pending', 'approved', 'rejected')),
  occurred_at INTEGER NOT NULL,
  created_by TEXT REFERENCES accounts(id),
  created_at INTEGER NOT NULL,
  version INTEGER NOT NULL DEFAULT 1
);
CREATE INDEX financial_transactions_driver ON financial_transactions(owner_id, driver_id, occurred_at);
CREATE UNIQUE INDEX financial_transactions_one_commission
  ON financial_transactions(trip_id)
  WHERE type = 'commission' AND status <> 'rejected';

CREATE TABLE statement_settlements (
  id TEXT PRIMARY KEY,
  owner_id TEXT NOT NULL REFERENCES owners(id),
  driver_id TEXT NOT NULL REFERENCES drivers(id),
  vehicle_id TEXT REFERENCES vehicles(id),
  period_start INTEGER NOT NULL,
  period_end INTEGER NOT NULL,
  net_minor INTEGER NOT NULL,
  currency TEXT NOT NULL DEFAULT 'EGP',
  status TEXT NOT NULL CHECK (status IN ('open', 'settled', 'cancelled')),
  created_by TEXT REFERENCES accounts(id),
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  version INTEGER NOT NULL DEFAULT 1
);
CREATE INDEX statement_settlements_driver ON statement_settlements(owner_id, driver_id, period_start);

CREATE TABLE statement_settlement_events (
  id TEXT PRIMARY KEY,
  owner_id TEXT NOT NULL REFERENCES owners(id),
  settlement_id TEXT NOT NULL REFERENCES statement_settlements(id),
  action TEXT NOT NULL CHECK (action IN ('created', 'settled', 'reopened', 'cancelled')),
  note TEXT,
  actor_account_id TEXT REFERENCES accounts(id),
  occurred_at INTEGER NOT NULL
);
CREATE INDEX statement_settlement_events_settlement ON statement_settlement_events(settlement_id, occurred_at);

CREATE TABLE audit_logs (
  id TEXT PRIMARY KEY,
  owner_id TEXT REFERENCES owners(id),
  actor_account_id TEXT REFERENCES accounts(id),
  action TEXT NOT NULL,
  entity_type TEXT NOT NULL,
  entity_id TEXT,
  detail_json TEXT,
  occurred_at INTEGER NOT NULL
);
CREATE INDEX audit_logs_owner_time ON audit_logs(owner_id, occurred_at);
