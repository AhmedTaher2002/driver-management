-- Sync. The phone's SQLite is the primary store; this side keeps what it needs
-- to accept the same entry twice without duplicating it, and a change feed the
-- other device pulls from.

ALTER TABLE trips ADD COLUMN deleted_at INTEGER;
ALTER TABLE expenses ADD COLUMN deleted_at INTEGER;

CREATE INDEX trips_owner_updated ON trips(owner_id, updated_at);
CREATE INDEX expenses_owner_updated ON expenses(owner_id, updated_at);

-- One row per phone or browser that ever pushed.
CREATE TABLE sync_devices (
  id TEXT PRIMARY KEY,
  owner_id TEXT REFERENCES owners(id),
  account_id TEXT NOT NULL REFERENCES accounts(id),
  label TEXT,
  first_seen_at INTEGER NOT NULL,
  last_seen_at INTEGER NOT NULL
);

-- The id map: an entry made offline keeps its identity when it lands, so the
-- phone can point its local row at the server row and never re-create it.
CREATE TABLE sync_client_ids (
  device_id TEXT NOT NULL,
  client_id TEXT NOT NULL,
  owner_id TEXT REFERENCES owners(id),
  entity TEXT NOT NULL,
  server_id TEXT NOT NULL,
  created_at INTEGER NOT NULL,
  PRIMARY KEY (device_id, client_id)
);
CREATE INDEX sync_client_ids_server ON sync_client_ids(entity, server_id);

-- Append-only feed. seq is the cursor a device stores after each pull.
CREATE TABLE sync_changes (
  seq INTEGER PRIMARY KEY AUTOINCREMENT,
  owner_id TEXT REFERENCES owners(id),
  entity TEXT NOT NULL,
  row_id TEXT NOT NULL,
  op TEXT NOT NULL CHECK (op IN ('upsert', 'delete')),
  origin_device_id TEXT,
  changed_at INTEGER NOT NULL
);
CREATE INDEX sync_changes_owner_seq ON sync_changes(owner_id, seq);
