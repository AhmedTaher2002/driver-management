import assert from 'node:assert/strict';
import { beforeEach, describe, it } from 'node:test';

import worker from '../src/index.js';
import { DeviceClient } from './helpers/client.mjs';
import { createD1 } from './helpers/d1.mjs';
import { applyMigrations } from './helpers/migrate.mjs';

/**
 * A fresh deployment has no accounts at all: no demo logins, no seed, nothing to
 * sign in as. These tests cover the only way in - POST /api/setup, which works
 * once, needs the SETUP_TOKEN secret, and creates the super admin - and then the
 * super admin's own provisioning of an owner, a car, a driver and their logins.
 *
 * The last test proves the whole point: with no seed anywhere, a driver signs in
 * on one device, records a trip offline, pushes it, and the owner pulls it.
 */

const SETUP_TOKEN = 'setup-secret-123';
const ADMIN = {
  name: 'أحمد طاهر',
  username: 'ahmed.taher',
  email: 'owner@fleet.test',
  password: 'fleet-pass-1',
};

let env;

function freshEnv({ withToken = true } = {}) {
  const d1 = createD1();
  applyMigrations(d1);
  env = { DB: d1, PBKDF2_ITERATIONS: '2000', SESSION_TTL_HOURS: '720' };
  if (withToken) env.SETUP_TOKEN = SETUP_TOKEN;
}

async function api(path, init = {}) {
  const response = await worker.fetch(new Request(`https://api.test${path}`, init), env);
  const text = await response.text();
  let body = null;
  try {
    body = text ? JSON.parse(text) : null;
  } catch {
    body = text;
  }
  return { status: response.status, body };
}

function jsonInit(method, body, headers = {}) {
  return {
    method,
    headers: { 'content-type': 'application/json', ...headers },
    body: JSON.stringify(body),
  };
}

function setup(body = ADMIN, token = SETUP_TOKEN) {
  return api('/api/setup', jsonInit('POST', body, { 'x-setup-token': token }));
}

async function login(identifier, password) {
  const response = await api('/api/auth/login', jsonInit('POST', { identifier, password }));
  assert.equal(
    response.status,
    200,
    `login ${identifier} answered ${response.status} ${JSON.stringify(response.body)}`,
  );
  return response.body;
}

function authed(token, method, body) {
  return {
    method,
    headers: { 'content-type': 'application/json', authorization: `Bearer ${token}` },
    body: JSON.stringify(body),
  };
}

describe('first-run setup', () => {
  beforeEach(() => freshEnv());

  it('is switched off when the deployment has no setup token', async () => {
    freshEnv({ withToken: false });
    const response = await setup();
    assert.equal(response.status, 503);
    assert.equal(response.body.error.code, 'setup_disabled');
  });

  it('refuses a wrong setup token', async () => {
    const response = await setup(ADMIN, 'not-the-token');
    assert.equal(response.status, 403);
    assert.equal(response.body.error.code, 'setup_forbidden');
  });

  it('creates the super admin and that account can sign in', async () => {
    const created = await setup();
    assert.equal(created.status, 201);
    assert.equal(created.body.account.role, 'super_admin');

    const session = await login(ADMIN.email, ADMIN.password);
    assert.equal(session.account.role, 'super_admin');

    const me = await api('/api/auth/me', {
      headers: { authorization: `Bearer ${session.token}` },
    });
    assert.equal(me.status, 200);
    assert.equal(me.body.account.email, ADMIN.email);
  });

  it('cannot run a second time, even with the right token', async () => {
    assert.equal((await setup()).status, 201);
    const second = await setup({
      name: 'شخص تاني',
      username: 'other.person',
      email: 'other@fleet.test',
      password: 'another-pass-1',
    });
    assert.equal(second.status, 409);
    assert.equal(second.body.error.code, 'already_set_up');

    // The second attempt did not create an account either.
    const accounts = await env.DB.prepare('SELECT count(*) AS n FROM accounts').first();
    assert.equal(Number(accounts.n), 1);
  });

  it('rejects a short password the way the app does', async () => {
    const response = await setup({ ...ADMIN, password: '123' });
    assert.equal(response.status, 400);
    assert.equal(response.body.error.code, 'password_too_short');
  });

  it('refuses a username that is badly shaped', async () => {
    for (const username of ['ab', 'ahmed taher', 'أحمد', 'ahmed@taher']) {
      const response = await setup({ ...ADMIN, username });
      assert.equal(response.status, 400, username);
      assert.equal(response.body.error.code, 'bad_username', username);
      assert.equal(response.body.error.field, 'username', username);
    }
  });

  it('refuses an email that is not an email', async () => {
    const response = await setup({ ...ADMIN, email: 'not-an-email' });
    assert.equal(response.status, 400);
    assert.equal(response.body.error.code, 'bad_email');
    assert.equal(response.body.error.field, 'email');
    const accounts = await env.DB.prepare('SELECT count(*) AS n FROM accounts').first();
    assert.equal(Number(accounts.n), 0);
  });

  it('refuses a username or an email that is already taken', async () => {
    await setup({ ...ADMIN, phone: '01143788004' });
    const admin = await login(ADMIN.username, ADMIN.password);
    const owner = await api(
      '/api/owners',
      authed(admin.token, 'POST', { company: 'شركة النيل', name: 'أحمد صابر', phone: '01001112233' }),
    );
    assert.equal(owner.status, 201, JSON.stringify(owner.body));
    const ownerId = owner.body.owner.id;

    const first = await api(
      '/api/accounts',
      authed(admin.token, 'POST', {
        role: 'owner_admin',
        ownerId,
        name: 'أحمد صابر',
        identifier: 'saber@nile.test',
        username: 'saber.nile',
        password: 'owner-pass-1',
      }),
    );
    assert.equal(first.status, 201, JSON.stringify(first.body));

    const sameUsername = await api(
      '/api/accounts',
      authed(admin.token, 'POST', {
        role: 'owner_admin',
        ownerId,
        name: 'حساب تاني',
        identifier: 'second@nile.test',
        username: 'saber.nile',
        password: 'owner-pass-2',
      }),
    );
    assert.equal(sameUsername.status, 409, JSON.stringify(sameUsername.body));
    assert.equal(sameUsername.body.error.code, 'duplicate_username');

    const sameEmail = await api(
      '/api/accounts',
      authed(admin.token, 'POST', {
        role: 'owner_admin',
        ownerId,
        name: 'حساب تالت',
        identifier: 'saber@nile.test',
        username: 'third.name',
        password: 'owner-pass-3',
      }),
    );
    assert.equal(sameEmail.status, 409, JSON.stringify(sameEmail.body));
    assert.equal(sameEmail.body.error.code, 'duplicate_email');

    const adminUsername = await api(
      '/api/accounts',
      authed(admin.token, 'POST', {
        role: 'owner_admin',
        ownerId,
        name: 'حساب رابع',
        identifier: 'fourth@nile.test',
        username: ADMIN.username,
        password: 'owner-pass-4',
      }),
    );
    assert.equal(adminUsername.status, 409, JSON.stringify(adminUsername.body));
    assert.equal(adminUsername.body.error.code, 'duplicate_username');

    const accounts = await env.DB.prepare('SELECT count(*) AS n FROM accounts').first();
    assert.equal(Number(accounts.n), 2, 'only the super admin and the first owner exist');
  });

  it('signs in with the username, the email or the phone, and nothing else', async () => {
    const created = await setup({ ...ADMIN, phone: '01143788004' });
    assert.equal(created.status, 201, JSON.stringify(created.body));
    assert.equal(created.body.account.username, ADMIN.username);
    assert.equal(created.body.account.email, ADMIN.email);
    assert.equal(created.body.account.phone, '01143788004');

    for (const identifier of [
      ADMIN.username,
      ADMIN.email,
      '01143788004',
      `  ${ADMIN.username.toUpperCase()} `,
      ADMIN.email.toUpperCase(),
    ]) {
      const session = await login(identifier, ADMIN.password);
      assert.equal(session.account.username, ADMIN.username, identifier);
      assert.equal(session.account.id, created.body.account.id, identifier);
    }

    const wrong = await api(
      '/api/auth/login',
      jsonInit('POST', { identifier: ADMIN.username, password: 'wrong-pass-1' }),
    );
    assert.equal(wrong.status, 401);
    assert.equal(wrong.body.error.code, 'invalid_credentials');
  });

  it('lets an owner admin be given a username of his own', async () => {
    await setup({ ...ADMIN, phone: '01143788004' });
    const admin = await login(ADMIN.username, ADMIN.password);
    const owner = await api(
      '/api/owners',
      authed(admin.token, 'POST', { company: 'شركة النيل', name: 'أحمد صابر', phone: '01001112233' }),
    );
    assert.equal(owner.status, 201, JSON.stringify(owner.body));
    const created = await api(
      '/api/accounts',
      authed(admin.token, 'POST', {
        role: 'owner_admin',
        ownerId: owner.body.owner.id,
        name: 'أحمد صابر',
        identifier: 'saber@nile.test',
        username: 'saber.nile',
        password: 'owner-pass-1',
      }),
    );
    assert.equal(created.status, 201, JSON.stringify(created.body));
    const session = await login('saber.nile', 'owner-pass-1');
    assert.equal(session.account.username, 'saber.nile');
  });

});

describe('super admin provisioning', () => {
  beforeEach(() => freshEnv());

  it('creates an owner, a car, a driver and their logins, then a real trip flows', async () => {
    await setup();
    const admin = await login(ADMIN.email, ADMIN.password);

    const owner = await api(
      '/api/owners',
      authed(admin.token, 'POST', {
        company: 'شركة النيل للنقل',
        name: 'أحمد صابر',
        phone: '01001112233',
        email: 'a@nile.test',
      }),
    );
    assert.equal(owner.status, 201, JSON.stringify(owner.body));
    const ownerId = owner.body.owner.id;

    const driver = await api(
      '/api/drivers',
      authed(admin.token, 'POST', { ownerId, name: 'محمود عبد الرحمن', phone: '01000000001' }),
    );
    assert.equal(driver.status, 201, JSON.stringify(driver.body));
    const driverId = driver.body.driver.id;

    const vehicle = await api(
      '/api/vehicles',
      authed(admin.token, 'POST', {
        ownerId,
        plate: 'أ ب ج 1234',
        name: 'نقل 128',
        brand: 'مرسيدس',
        model: 'أكتروس',
        driverId,
      }),
    );
    assert.equal(vehicle.status, 201, JSON.stringify(vehicle.body));
    const vehicleId = vehicle.body.vehicle.id;

    const ownerLogin = await api(
      '/api/accounts',
      authed(admin.token, 'POST', {
        role: 'owner_admin',
        ownerId,
        name: 'أحمد صابر',
        identifier: 'a@nile.test',
        username: 'ahmed.saber',
        password: 'owner-pass-1',
      }),
    );
    assert.equal(ownerLogin.status, 201, JSON.stringify(ownerLogin.body));

    const driverLogin = await api(
      '/api/accounts',
      authed(admin.token, 'POST', {
        role: 'driver',
        ownerId,
        driverId,
        name: 'محمود عبد الرحمن',
        identifier: '01000000001',
        password: 'driver-pass-1',
      }),
    );
    assert.equal(driverLogin.status, 201, JSON.stringify(driverLogin.body));

    const ownerSession = await login('ahmed.saber', 'owner-pass-1');
    const driverSession = await login('01000000001', 'driver-pass-1');
    assert.equal(ownerSession.account.role, 'owner_admin');
    assert.equal(driverSession.account.role, 'driver');

    // Two devices against the provisioned deployment: the driver records a trip
    // with no connection, pushes it, the owner pulls it.
    const driverPhone = new DeviceClient({
      name: 'driver phone',
      deviceId: 'dev_live_driver',
      token: driverSession.token,
      api,
    });
    const ownerPhone = new DeviceClient({
      name: 'owner phone',
      deviceId: 'dev_live_owner',
      token: ownerSession.token,
      api,
    });

    driverPhone.online = false;
    driverPhone.recordTrip({
      vehicleId,
      source: 'driver_manual',
      from: 'القاهرة',
      to: 'أسيوط',
      startTime: Date.UTC(2026, 11, 8, 5, 30),
      distanceM: 305200,
      priceMinor: 240000,
      status: 'pending_review',
    });
    driverPhone.online = true;
    const pushed = await driverPhone.sync();
    const serverId = pushed.pushed?.[0]?.serverId;
    assert.ok(serverId, `push: ${JSON.stringify(pushed)}`);

    await ownerPhone.sync();
    const onOwner = ownerPhone.trips().find((row) => row.serverId === serverId);
    assert.ok(onOwner, 'the trip reached the owner device');
    assert.equal(onOwner.priceMinor, 240000);
    assert.equal(onOwner.from, 'القاهرة');
  });

  it('an owner admin provisions inside his own tenant only', async () => {
    await setup();
    const admin = await login(ADMIN.email, ADMIN.password);
    const ownerA = await api(
      '/api/owners',
      authed(admin.token, 'POST', { company: 'شركة أ', name: 'مالك أ' }),
    );
    const ownerB = await api(
      '/api/owners',
      authed(admin.token, 'POST', { company: 'شركة ب', name: 'مالك ب' }),
    );
    await api(
      '/api/accounts',
      authed(admin.token, 'POST', {
        role: 'owner_admin',
        ownerId: ownerA.body.owner.id,
        name: 'مالك أ',
        identifier: 'owner-a@fleet.test',
        password: 'owner-pass-1',
      }),
    );
    const ownerSession = await login('owner-a@fleet.test', 'owner-pass-1');

    // His own tenant: he adds a driver and gives him a login.
    const driver = await api(
      '/api/drivers',
      authed(ownerSession.token, 'POST', { name: 'سواق جديد', phone: '01000000099' }),
    );
    assert.equal(driver.status, 201, JSON.stringify(driver.body));
    assert.equal(driver.body.driver.ownerId, ownerA.body.owner.id);

    const driverLogin = await api(
      '/api/accounts',
      authed(ownerSession.token, 'POST', {
        role: 'driver',
        driverId: driver.body.driver.id,
        name: 'سواق جديد',
        identifier: '01000000099',
        password: 'driver-pass-1',
      }),
    );
    assert.equal(driverLogin.status, 201, JSON.stringify(driverLogin.body));

    // Somebody else's tenant: no.
    const otherDriver = await api(
      '/api/drivers',
      authed(ownerSession.token, 'POST', {
        ownerId: ownerB.body.owner.id,
        name: 'سواق تاني',
        phone: '01000000098',
      }),
    );
    assert.equal(otherDriver.status, 403);
    const otherAccount = await api(
      '/api/accounts',
      authed(ownerSession.token, 'POST', {
        role: 'owner_admin',
        ownerId: ownerB.body.owner.id,
        name: 'أدمن تاني',
        identifier: 'b2@fleet.test',
        password: 'owner-pass-2',
      }),
    );
    assert.equal(otherAccount.status, 403);

    // And he cannot promote himself to the platform level: the only roles an
    // account endpoint makes are owner admins and drivers.
    const self = await api(
      '/api/accounts',
      authed(ownerSession.token, 'POST', {
        role: 'super_admin',
        name: 'أنا',
        identifier: 'root2@fleet.test',
        password: 'owner-pass-3',
      }),
    );
    assert.equal(self.status, 400);
    assert.equal(self.body.error.code, 'bad_role');
  });

  it('a driver account needs a driver that belongs to the named owner', async () => {
    await setup();
    const admin = await login(ADMIN.email, ADMIN.password);
    const owner = await api(
      '/api/owners',
      authed(admin.token, 'POST', { company: 'شركة', name: 'مالك' }),
    );
    const ownerId = owner.body.owner.id;

    const missing = await api(
      '/api/accounts',
      authed(admin.token, 'POST', {
        role: 'driver',
        ownerId,
        name: 'سواق',
        identifier: '01000000077',
        password: 'driver-pass-3',
      }),
    );
    assert.equal(missing.status, 400);

    const wrongDriver = await api(
      '/api/accounts',
      authed(admin.token, 'POST', {
        role: 'driver',
        ownerId,
        driverId: 'drv_does_not_exist',
        name: 'سواق',
        identifier: '01000000077',
        password: 'driver-pass-3',
      }),
    );
    assert.equal(wrongDriver.status, 400);
    assert.equal(wrongDriver.body.error.code, 'bad_driver');
  });
});
