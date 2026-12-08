#!/usr/bin/env node
/**
 * Creates one live password-reset link on the deployed Worker.
 *
 *   node scripts/make-reset-link.mjs                 # the single super admin, 60 minutes
 *   node scripts/make-reset-link.mjs --minutes 30
 *   node scripts/make-reset-link.mjs --account-id acc_... --base https://api.example
 *
 * It generates a 32-byte token, stores only its SHA-256 in `password_resets`,
 * retires any link still open for that account, and prints the URL once. The
 * token is never written to a file, so if the printed line is lost the link has
 * to be made again. Nothing about the account changes until the person submits
 * the form.
 *
 * Needs CLOUDFLARE_API_TOKEN in the environment, like the other wrangler calls.
 */

import { execFileSync } from 'node:child_process';
import { createHash, randomBytes } from 'node:crypto';

const DEFAULT_BASE = 'https://driver-management.ahmed-taher-salah-1.workers.dev';

function arg(name, fallback = null) {
  const index = process.argv.indexOf(`--${name}`);
  if (index === -1) return fallback;
  const value = process.argv[index + 1];
  return value && !value.startsWith('--') ? value : fallback;
}

function sqlQuote(value) {
  return `'${String(value).replace(/'/g, "''")}'`;
}

function d1(command) {
  return execFileSync(
    'npx',
    ['wrangler', 'd1', 'execute', 'fleet-db', '--remote', '--yes', '--json', '--command', command],
    { encoding: 'utf8', env: { ...process.env, CI: '1' }, stdio: ['ignore', 'pipe', 'pipe'] },
  );
}

function rows(output) {
  const parsed = JSON.parse(output);
  const first = Array.isArray(parsed) ? parsed[0] : parsed;
  return first?.results ?? [];
}

const minutes = Number(arg('minutes', '60'));
if (!Number.isFinite(minutes) || minutes <= 0) {
  console.error('--minutes must be a positive number of minutes.');
  process.exit(1);
}

const base = (arg('base', process.env.FLEET_API_BASE ?? DEFAULT_BASE)).replace(/\/+$/, '');
const accountId = arg('account-id', null);

const accounts = rows(
  d1(
    accountId
      ? `SELECT id, name, phone, role FROM accounts WHERE id = ${sqlQuote(accountId)}`
      : "SELECT id, name, phone, role FROM accounts WHERE role = 'super_admin' ORDER BY created_at LIMIT 1",
  ),
);
if (accounts.length !== 1) {
  console.error(`Expected exactly one account, found ${accounts.length}. Pass --account-id.`);
  process.exit(1);
}
const account = accounts[0];

const token = randomBytes(32).toString('hex');
const hash = createHash('sha256').update(token).digest('hex');
const now = Date.now();
const expiresAt = now + Math.round(minutes * 60 * 1000);

// One live link per account: the new one retires the old.
d1(
  `DELETE FROM password_resets WHERE account_id = ${sqlQuote(account.id)} AND used_at IS NULL`,
);
d1(
  `INSERT INTO password_resets (token_hash, account_id, created_at, expires_at, used_at)
   VALUES (${sqlQuote(hash)}, ${sqlQuote(account.id)}, ${now}, ${expiresAt}, NULL)`,
);

console.log(JSON.stringify({
  url: `${base}/reset?token=${token}`,
  account: { id: account.id, name: account.name, phone: account.phone, role: account.role },
  expiresAt: new Date(expiresAt).toISOString(),
  minutes,
}, null, 2));
