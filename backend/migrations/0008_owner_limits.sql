-- What the super admin decides per owner: how many admins that owner may have
-- and how many drivers. NULL means no limit has been set for that owner, and the
-- limits are enforced by the API, not only hidden in the screen.
ALTER TABLE owners ADD COLUMN max_admins INTEGER;
ALTER TABLE owners ADD COLUMN max_drivers INTEGER;

-- The site's own details, edited by the super admin alone.
CREATE TABLE IF NOT EXISTS platform_settings (
  key TEXT PRIMARY KEY,
  value TEXT,
  updated_at INTEGER NOT NULL
);
