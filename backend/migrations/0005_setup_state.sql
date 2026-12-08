-- The setup page is single use for good.
--
-- `setup_state` gets one row the moment the first super admin is created. The
-- page and the JSON endpoint both refuse while that row exists, so emptying the
-- accounts table afterwards does not reopen first-run setup. There is no delete
-- path in the API: reopening setup takes a deliberate D1 wipe.
CREATE TABLE IF NOT EXISTS setup_state (
  id TEXT PRIMARY KEY,
  completed_at INTEGER NOT NULL
);
