-- Safety net for the demo logins that scripts/seed-local.mjs creates. Those five
-- accounts (password 1234) belong to a local or disposable database only; a
-- database anyone can reach must never accept them.
--
-- If a deployment was ever seeded by mistake, this disables those accounts and
-- revokes their sessions. On a database that was never seeded it changes
-- nothing. A local database is seeded after migrations run, and the seed itself
-- re-activates its accounts, so local development keeps working.

UPDATE accounts
   SET active = 0,
       updated_at = CAST(strftime('%s', 'now') AS INTEGER) * 1000
 WHERE id IN (
   'acc_super',
   'acc_owner_a',
   'acc_owner_b',
   'acc_driver_a1',
   'acc_driver_b1'
 );

DELETE FROM sessions
 WHERE account_id IN (
   'acc_super',
   'acc_owner_a',
   'acc_owner_b',
   'acc_driver_a1',
   'acc_driver_b1'
 );
