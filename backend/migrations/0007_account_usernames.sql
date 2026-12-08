-- Signing in with a username or an email, not only a phone number.
--
-- `email` and `phone` are already unique from the first migration, and both may
-- be null. The username joins them as a third identifier: unique, lower-cased,
-- and required for the first super admin (the setup page asks for it). A NULL
-- username stays allowed so accounts created before this change, and driver
-- logins that only carry a phone, keep working.
ALTER TABLE accounts ADD COLUMN username TEXT;

CREATE UNIQUE INDEX IF NOT EXISTS accounts_username ON accounts(username);
