import assert from 'node:assert/strict';
import { beforeEach, describe, it } from 'node:test';

import worker from '../src/index.js';
import { createD1 } from './helpers/d1.mjs';
import { applyMigrations } from './helpers/migrate.mjs';

/**
 * The first-run page a person opens on their own phone: a real HTML form, not a
 * header on an API call. Same rules as the JSON endpoint - the SETUP_TOKEN
 * secret, one super admin - and after that first creation the page is gone for
 * good, with one plain answer for every reason it cannot be shown.
 */

const TOKEN = 'page-secret-123';
const UNAVAILABLE = 'الصفحة مش متاحة';

let env;

function freshEnv({ withToken = true } = {}) {
  const d1 = createD1();
  applyMigrations(d1);
  env = { DB: d1, PBKDF2_ITERATIONS: '2000', SESSION_TTL_HOURS: '720' };
  if (withToken) env.SETUP_TOKEN = TOKEN;
}

async function get(path) {
  const response = await worker.fetch(new Request(`https://api.test${path}`), env);
  return { status: response.status, body: await response.text() };
}

async function postForm(fields) {
  const body = new URLSearchParams(fields).toString();
  const response = await worker.fetch(
    new Request('https://api.test/setup', {
      method: 'POST',
      headers: { 'content-type': 'application/x-www-form-urlencoded' },
      body,
    }),
    env,
  );
  return { status: response.status, body: await response.text() };
}

const GOOD = {
  name: 'أحمد طاهر',
  username: 'ahmed.taher',
  email: 'ahmed@fleet.test',
  password: 'fleet-pass-9',
  confirm: 'fleet-pass-9',
};

describe('the setup page', () => {
  it('sends the success step to the configured login address', async () => {
    env.WEB_URL = 'https://preview.example.test/login';
    const created = await postForm({ ...GOOD, token: TOKEN });
    assert.equal(created.status, 200);
    assert.match(created.body, /url=https:\/\/preview\.example\.test\/login/);
    assert.match(created.body, /href="https:\/\/preview\.example\.test\/login"/);
  });

  beforeEach(() => freshEnv());

  it('shows the form with the right token', async () => {
    const page = await get(`/setup?token=${TOKEN}`);
    assert.equal(page.status, 200);
    assert.match(page.body, /dir="rtl"/);
    for (const name of ['name', 'username', 'email', 'password', 'confirm']) {
      assert.match(page.body, new RegExp(`name="${name}"`), `missing field ${name}`);
    }
    // The order he asked for: name, username, email, password, confirm.
    const order = ['name="name"', 'name="username"', 'name="email"', 'name="password"', 'name="confirm"']
      .map((needle) => page.body.indexOf(needle));
    assert.deepEqual(order, [...order].sort((a, b) => a - b), 'fields are out of order');
    assert.doesNotMatch(page.body, /name="identifier"/);
  });

  it('answers one plain page for a missing, empty or wrong token', async () => {
    for (const path of ['/setup', '/setup?token=', '/setup?token=nope', `/setup?token=${TOKEN}x`]) {
      const page = await get(path);
      assert.equal(page.status, 404, path);
      assert.match(page.body, new RegExp(UNAVAILABLE));
      assert.doesNotMatch(page.body, /name="password"/, `${path} leaked the form`);
    }
  });

  it('answers the same page when the secret is not configured at all', async () => {
    freshEnv({ withToken: false });
    const page = await get(`/setup?token=${TOKEN}`);
    assert.equal(page.status, 404);
    assert.match(page.body, new RegExp(UNAVAILABLE));
  });

  it('refuses a post with a wrong token', async () => {
    const answer = await postForm({ ...GOOD, token: 'wrong' });
    assert.equal(answer.status, 404);
    assert.match(answer.body, new RegExp(UNAVAILABLE));
    const accounts = await env.DB.prepare('SELECT count(*) AS n FROM accounts').first();
    assert.equal(accounts.n, 0);
  });

  it('shows Arabic errors next to the fields and creates nothing', async () => {
    const short = await postForm({ ...GOOD, token: TOKEN, password: 'short', confirm: 'short' });
    assert.equal(short.status, 400);
    assert.match(short.body, /8 حروف على الأقل/);

    const mismatch = await postForm({ ...GOOD, token: TOKEN, confirm: 'different-pass' });
    assert.equal(mismatch.status, 400);
    assert.match(mismatch.body, /مش زي التأكيد/);

    const noName = await postForm({ ...GOOD, token: TOKEN, name: '' });
    assert.equal(noName.status, 400);
    assert.match(noName.body, /اكتب الاسم/);

    const badEmail = await postForm({ ...GOOD, token: TOKEN, email: 'not-an-email' });
    assert.equal(badEmail.status, 400);
    assert.match(badEmail.body, /الإيميل مش مظبوط/);

    const noEmail = await postForm({ ...GOOD, token: TOKEN, email: '' });
    assert.equal(noEmail.status, 400);
    assert.match(noEmail.body, /اكتب الإيميل/);

    const badUsername = await postForm({ ...GOOD, token: TOKEN, username: 'ab' });
    assert.equal(badUsername.status, 400);
    assert.match(badUsername.body, /اسم المستخدم من 3 لـ 40 حرف/);

    const noUsername = await postForm({ ...GOOD, token: TOKEN, username: '' });
    assert.equal(noUsername.status, 400);
    assert.match(noUsername.body, /اكتب اسم المستخدم/);

    const accounts = await env.DB.prepare('SELECT count(*) AS n FROM accounts').first();
    assert.equal(accounts.n, 0);
  });

  it('creates the super admin once, then the page is gone for good', async () => {
    const created = await postForm({ ...GOOD, token: TOKEN });
    assert.equal(created.status, 200);
    assert.match(created.body, /تم إنشاء حساب السوبر أدمن/);
    // The account exists now, so the page sends him to the login form: a refresh
    // for the browser and a button for anything that ignores it.
    assert.match(
      created.body,
      /<meta http-equiv="refresh" content="3; url=https:\/\/driver-management\.pages\.dev\/">/,
    );
    assert.match(created.body, /href="https:\/\/driver-management\.pages\.dev\/"/);
    assert.match(created.body, /صفحة الدخول/);

    const account = await env.DB.prepare(
      'SELECT role, username, email, phone, name FROM accounts',
    ).first();
    assert.equal(account.role, 'super_admin');
    assert.equal(account.username, GOOD.username);
    assert.equal(account.email, GOOD.email);
    assert.equal(account.phone, null);

    const login = await worker.fetch(
      new Request('https://api.test/api/auth/login', {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ identifier: GOOD.username, password: GOOD.password }),
      }),
      env,
    );
    assert.equal(login.status, 200);

    // Page, second post and the JSON endpoint all refuse now.
    const again = await get(`/setup?token=${TOKEN}`);
    assert.equal(again.status, 404);
    const second = await postForm({ ...GOOD, token: TOKEN });
    assert.equal(second.status, 404);
    const api = await worker.fetch(
      new Request('https://api.test/api/setup', {
        method: 'POST',
        headers: { 'content-type': 'application/json', 'x-setup-token': TOKEN },
        body: JSON.stringify({ name: 'x', username: 'xxxxx', email: 'x@y.test', password: 'abcdefgh' }),
      }),
      env,
    );
    assert.equal(api.status, 409);
  });

  it('stays closed even if the accounts table is emptied', async () => {
    await postForm({ ...GOOD, token: TOKEN });
    await env.DB.prepare('DELETE FROM audit_logs').run();
    await env.DB.prepare('DELETE FROM accounts').run();
    const page = await get(`/setup?token=${TOKEN}`);
    assert.equal(page.status, 404);
    assert.match(page.body, new RegExp(UNAVAILABLE));
  });
});
