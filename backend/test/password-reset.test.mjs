import assert from 'node:assert/strict';
import { createHash, randomBytes } from 'node:crypto';
import { beforeEach, describe, it } from 'node:test';

import worker from '../src/index.js';
import { passwordRecord } from '../src/auth.js';
import { createD1 } from './helpers/d1.mjs';
import { applyMigrations } from './helpers/migrate.mjs';

/**
 * The one-time page where a person sets his own password: two fields, one new
 * password and its confirmation, and nothing else in reach.
 *
 * Every test here asks the same kind of question: can the link do more than
 * change that one password, once, while it is still live? It cannot create an
 * account, cannot be pointed at another account, cannot change the name, the
 * phone login or the role, and after one successful submit both the page and the
 * endpoint refuse for good.
 */

const SETUP_TOKEN = 'reset-page-setup-token';
const UNAVAILABLE = 'الصفحة مش متاحة';
const PHONE = '01096318125';
const OLD_PASSWORD = 'old-pass-1234';
const NEW_PASSWORD = 'new-pass-5678';
const SHORT = 'short7x';

let env;
let accountId;

function freshEnv() {
  const d1 = createD1();
  applyMigrations(d1);
  env = { DB: d1, PBKDF2_ITERATIONS: '2000', SESSION_TTL_HOURS: '720', SETUP_TOKEN };
}

async function fetchPage(path, init) {
  const response = await worker.fetch(new Request(`https://api.test${path}`, init), env);
  return { status: response.status, body: await response.text() };
}

async function postForm(fields, path = '/reset') {
  return fetchPage(path, {
    method: 'POST',
    headers: { 'content-type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams(fields).toString(),
  });
}

async function login(identifier, password) {
  const response = await worker.fetch(
    new Request('https://api.test/api/auth/login', {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ identifier, password }),
    }),
    env,
  );
  return { status: response.status, body: await response.json() };
}

async function createSuperAdmin() {
  const created = await fetchPage('/api/setup', {
    method: 'POST',
    headers: { 'content-type': 'application/json', 'x-setup-token': SETUP_TOKEN },
    body: JSON.stringify({
      name: 'Super Admin',
      username: 'super.admin',
      email: 'admin@fleet.test',
      phone: PHONE,
      password: OLD_PASSWORD,
    }),
  });
  assert.equal(created.status, 201, created.body);
  return JSON.parse(created.body).account.id;
}

/** A live link row, the way scripts/make-reset-link.mjs writes one. */
async function makeLink({ account = accountId, minutes = 60, token = null } = {}) {
  const value = token ?? randomBytes(32).toString('hex');
  const hash = createHash('sha256').update(value).digest('hex');
  const now = Date.now();
  await env.DB.prepare(
    `INSERT INTO password_resets (token_hash, account_id, created_at, expires_at, used_at)
     VALUES (?, ?, ?, ?, NULL)`,
  )
    .bind(hash, account, now, now + minutes * 60 * 1000)
    .run();
  return value;
}

async function accountRow(id = accountId) {
  return env.DB.prepare('SELECT * FROM accounts WHERE id = ?').bind(id).first();
}

describe('the password reset page', () => {
  beforeEach(async () => {
    freshEnv();
    accountId = await createSuperAdmin();
  });

  it('answers the same unavailable page for a missing, wrong or expired token', async () => {
    const missing = await fetchPage('/reset');
    assert.equal(missing.status, 404);
    assert.match(missing.body, new RegExp(UNAVAILABLE));
    assert.doesNotMatch(missing.body, /name="password"/);

    const wrong = await fetchPage(`/reset?token=${'a'.repeat(64)}`);
    assert.equal(wrong.status, 404);
    assert.match(wrong.body, new RegExp(UNAVAILABLE));

    const expired = await makeLink({ minutes: -1 });
    const late = await fetchPage(`/reset?token=${expired}`);
    assert.equal(late.status, 404);
    assert.match(late.body, new RegExp(UNAVAILABLE));
  });

  it('shows exactly two password fields with the right token', async () => {
    const token = await makeLink();
    const page = await fetchPage(`/reset?token=${token}`);
    assert.equal(page.status, 200);
    assert.match(page.body, /dir="rtl"/);
    assert.match(page.body, /الباسورد الجديد/);
    assert.match(page.body, /تأكيد الباسورد/);
    assert.match(page.body, /name="password"/);
    assert.match(page.body, /name="confirm"/);
    assert.match(page.body, new RegExp(`name="token" value="${token}"`));
    // No field for a name, a phone or a role: the link cannot touch them.
    for (const absent of ['name="name"', 'name="identifier"', 'name="phone"', 'name="role"']) {
      assert.doesNotMatch(page.body, new RegExp(absent), `unexpected field ${absent}`);
    }
  });

  it('rejects a mismatch and a short password without changing anything', async () => {
    const token = await makeLink();
    const before = await accountRow();

    const mismatch = await postForm({ token, password: NEW_PASSWORD, confirm: 'new-pass-5679' });
    assert.equal(mismatch.status, 400);
    assert.match(mismatch.body, /الباسورد مش زي التأكيد/);

    const short = await postForm({ token, password: SHORT, confirm: SHORT });
    assert.equal(short.status, 400);
    assert.match(short.body, /8 حروف/);

    const after = await accountRow();
    assert.equal(after.password_hash, before.password_hash);
    assert.equal((await login(PHONE, OLD_PASSWORD)).status, 200);
    // The link is still live after a rejected attempt.
    assert.equal((await fetchPage(`/reset?token=${token}`)).status, 200);
  });

  it('sets the password once, and the link then refuses for good', async () => {
    const token = await makeLink();
    const before = await accountRow();

    const saved = await postForm({ token, password: NEW_PASSWORD, confirm: NEW_PASSWORD });
    assert.equal(saved.status, 200);
    assert.match(saved.body, /تم تغيير الباسورد/);
    assert.match(saved.body, /01096318125/);

    const after = await accountRow();
    assert.notEqual(after.password_hash, before.password_hash);
    assert.equal(after.password_hash.includes(NEW_PASSWORD), false);

    // The phone he types signs in with the new password; the old one is dead.
    const signedIn = await login(PHONE, NEW_PASSWORD);
    assert.equal(signedIn.status, 200);
    assert.equal(signedIn.body.account.role, 'super_admin');
    assert.equal((await login(PHONE, OLD_PASSWORD)).status, 401);

    // Same name, same phone login, same role: only the hash moved.
    assert.equal(after.name, before.name);
    assert.equal(after.phone, before.phone);
    assert.equal(after.email, before.email);
    assert.equal(after.role, before.role);
    assert.equal(after.owner_id, before.owner_id);
    assert.equal(after.driver_id, before.driver_id);
    assert.equal(after.active, before.active);
    assert.equal(after.created_at, before.created_at);

    // Both doors closed now.
    assert.equal((await fetchPage(`/reset?token=${token}`)).status, 404);
    const again = await postForm({ token, password: 'third-pass-999', confirm: 'third-pass-999' });
    assert.equal(again.status, 404);
    assert.match(again.body, new RegExp(UNAVAILABLE));
    assert.equal((await login(PHONE, 'third-pass-999')).status, 401);
    assert.equal((await login(PHONE, NEW_PASSWORD)).status, 200);
  });

  it('cannot be pointed at another account or create one', async () => {
    const other = await passwordRecord('other-pass-1234', 2000);
    await env.DB.prepare(
      `INSERT INTO accounts (id, email, phone, name, role, owner_id, driver_id,
                             password_hash, password_salt, password_iterations,
                             active, created_at, updated_at)
       VALUES ('acc_other', NULL, '01111111111', 'Other', 'super_admin', NULL, NULL, ?, ?, ?, 1, ?, ?)`,
    )
      .bind(other.hash, other.salt, other.iterations, Date.now(), Date.now())
      .run();
    const before = await env.DB.prepare("SELECT * FROM accounts WHERE id = 'acc_other'").first();
    const countBefore = (await env.DB.prepare('SELECT count(*) AS n FROM accounts').first()).n;

    const token = await makeLink();
    // A hand-written body naming another account and a role: both are ignored.
    const saved = await postForm({
      token,
      password: NEW_PASSWORD,
      confirm: NEW_PASSWORD,
      accountId: 'acc_other',
      account_id: 'acc_other',
      id: 'acc_other',
      role: 'super_admin',
    });
    assert.equal(saved.status, 200);

    const after = await env.DB.prepare("SELECT * FROM accounts WHERE id = 'acc_other'").first();
    assert.equal(after.password_hash, before.password_hash);
    assert.equal((await login('01111111111', 'other-pass-1234')).status, 200);
    assert.equal((await login('01111111111', NEW_PASSWORD)).status, 401);
    assert.equal((await env.DB.prepare('SELECT count(*) AS n FROM accounts').first()).n, countBefore);
    // The link's own account did change, once.
    assert.equal((await login(PHONE, NEW_PASSWORD)).status, 200);
  });

  it('refuses a token whose account is switched off', async () => {
    const token = await makeLink();
    const before = await accountRow();
    await env.DB.prepare('UPDATE accounts SET active = 0 WHERE id = ?').bind(accountId).run();
    const page = await fetchPage(`/reset?token=${token}`);
    assert.equal(page.status, 404);
    const post = await postForm({ token, password: NEW_PASSWORD, confirm: NEW_PASSWORD });
    assert.equal(post.status, 404);
    assert.equal((await accountRow()).password_hash, before.password_hash);
    assert.equal((await env.DB.prepare('SELECT count(*) AS n FROM accounts').first()).n, 1);
  });

  it('retires the other links for the same account on success', async () => {
    const first = await makeLink();
    const second = await makeLink();
    const saved = await postForm({ token: first, password: NEW_PASSWORD, confirm: NEW_PASSWORD });
    assert.equal(saved.status, 200);
    assert.equal((await fetchPage(`/reset?token=${second}`)).status, 404);
  });
});
