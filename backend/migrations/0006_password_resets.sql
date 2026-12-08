-- A one-time link for a person to set their own password.
--
-- The row holds the SHA-256 of the token, never the token itself, so a copy of
-- the database cannot be used to open the page. `expires_at` closes the link on
-- its own, and `used_at` is written the first time the form is submitted, so a
-- link works once and then answers the same «الصفحة مش متاحة» page as setup.
--
-- The row also names the one account the link may change. Nothing else about
-- that account is touched, and no row here can create an account.
CREATE TABLE IF NOT EXISTS password_resets (
  token_hash TEXT PRIMARY KEY,
  account_id TEXT NOT NULL,
  created_at INTEGER NOT NULL,
  expires_at INTEGER NOT NULL,
  used_at INTEGER
);

CREATE INDEX IF NOT EXISTS idx_password_resets_account
  ON password_resets (account_id, used_at);
