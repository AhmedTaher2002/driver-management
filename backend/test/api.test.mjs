import assert from 'node:assert/strict';
import { beforeEach, describe, it } from 'node:test';

import worker from '../src/index.js';
import { createD1 } from './helpers/d1.mjs';
import { PASSWORD, ids, login as fixturesLogin, seedTwoTenants } from './helpers/fixtures.mjs';
import { applyMigrations } from './helpers/migrate.mjs';

/**
 * Two owners, each with his own drivers, cars, trips, expenses, ledger and
 * settlements. Every test here is about one question: can account X reach
 * account Y's rows?
 *
 * The Worker is called directly with a Request, and its D1 binding is a SQLite
 * database in this process with the real migrations applied.
 */

let env;

function freshEnv() {
  const d1 = createD1();
  applyMigrations(d1);
  env = { DB: d1, PBKDF2_ITERATIONS: '2000', SESSION_TTL_HOURS: '720' };
}

async function api(path, init) {
  const response = await worker.fetch(new Request(`https://api.test${path}`, init), env);
  return { status: response.status, body: await response.json() };
}

const login = (identifier, password) => fixturesLogin(api, identifier, password);

function authed(token) {
  return { headers: { authorization: `Bearer ${token}` } };
}

function get(path, token) {
  return api(path, authed(token));
}

function idsOf(rows) {
  return rows.map((row) => row.id).sort();
}

describe('fleet API', () => {
  beforeEach(async () => {
    freshEnv();
    await seedTwoTenants(env);
  });

  it('keeps the health check public and everything else closed', async () => {
    const health = await api('/api/health');
    assert.equal(health.status, 200);

    const closed = await api('/api/vehicles');
    assert.equal(closed.status, 401);
  });

  it('refuses a wrong password and an unknown account the same way', async () => {
    const wrong = await api('/api/auth/login', {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ identifier: 'a@nile.test', password: 'nope' }),
    });
    assert.equal(wrong.status, 401);

    const unknown = await api('/api/auth/login', {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ identifier: 'nobody@nile.test', password: PASSWORD }),
    });
    assert.equal(unknown.status, 401);

    assert.deepEqual(wrong.body, unknown.body);
  });

  it('signs a driver in by phone and reports his role from the server', async () => {
    const token = await login('01000000001');
    const me = await get('/api/auth/me', token);
    assert.equal(me.status, 200);
    assert.equal(me.body.account.role, 'driver');
    assert.equal(me.body.account.ownerId, ids.ownerA);
    assert.equal(me.body.account.driverId, ids.driverA1);
  });

  it('gives owner A his own cars and drivers only', async () => {
    const token = await login('a@nile.test');

    const vehicles = await get('/api/vehicles', token);
    assert.deepEqual(idsOf(vehicles.body.vehicles), [ids.vehicleA1, ids.vehicleA2]);

    const drivers = await get('/api/drivers', token);
    assert.deepEqual(idsOf(drivers.body.drivers), [ids.driverA1, ids.driverA2]);

    const trips = await get('/api/trips', token);
    assert.deepEqual(idsOf(trips.body.trips), [ids.tripA1, ids.tripA2]);

    const expenses = await get('/api/expenses', token);
    assert.deepEqual(idsOf(expenses.body.expenses), [ids.expenseA1]);

    const settlements = await get('/api/settlements', token);
    assert.deepEqual(idsOf(settlements.body.settlements), [ids.settlementA1]);
  });

  it("answers 404, not owner B's row, when owner A asks for it by id", async () => {
    const token = await login('a@nile.test');

    assert.equal((await get(`/api/vehicles/${ids.vehicleB1}`, token)).status, 404);
    assert.equal((await get(`/api/drivers/${ids.driverB1}`, token)).status, 404);
    assert.equal((await get(`/api/trips/${ids.tripB1}`, token)).status, 404);
    assert.equal((await get(`/api/settlements/${ids.settlementB1}`, token)).status, 404);
    assert.equal((await get(`/api/drivers/${ids.driverB1}/ledger`, token)).status, 404);
  });

  it("ignores another tenant's id in a filter instead of widening the query", async () => {
    const token = await login('a@nile.test');

    const trips = await get(`/api/trips?driverId=${ids.driverB1}`, token);
    assert.equal(trips.status, 200);
    assert.deepEqual(trips.body.trips, []);

    const injected = await get(`/api/trips?driverId=${ids.driverB1}%27%20OR%201%3D1--`, token);
    assert.equal(injected.status, 200);
    assert.deepEqual(injected.body.trips, []);

    const vehicles = await get('/api/vehicles', token);
    assert.ok(!vehicles.body.vehicles.some((row) => row.id === ids.vehicleB1));
  });

  it('narrows a driver to his own car, trips and ledger', async () => {
    const token = await login('01000000001');

    const vehicles = await get('/api/vehicles', token);
    assert.deepEqual(idsOf(vehicles.body.vehicles), [ids.vehicleA1]);

    const trips = await get('/api/trips', token);
    assert.deepEqual(idsOf(trips.body.trips), [ids.tripA1]);

    const drivers = await get('/api/drivers', token);
    assert.deepEqual(idsOf(drivers.body.drivers), [ids.driverA1]);

    const ownLedger = await get(`/api/drivers/${ids.driverA1}/ledger`, token);
    assert.equal(ownLedger.status, 200);
    assert.equal(ownLedger.body.totals.net, 18500);

    // Same owner, different driver: still not his to read.
    assert.equal((await get(`/api/drivers/${ids.driverA2}/ledger`, token)).status, 404);

    assert.equal((await get('/api/audit', token)).status, 403);
  });

  it('keeps the super admin out of every tenant\'s operational data', async () => {
    // Administration, not operations: the super admin's lane is owners, limits
    // and platform settings. An owner's cars, drivers and trips are not his to
    // read, and the API answers with nothing rather than with everyone's rows.
    const token = await login('root@fleet.test');

    const vehicles = await get('/api/vehicles', token);
    assert.equal(vehicles.status, 200);
    assert.equal(vehicles.body.vehicles.length, 0);

    const drivers = await get('/api/drivers', token);
    assert.equal(drivers.body.drivers.length, 0);

    const trips = await get('/api/trips', token);
    assert.equal(trips.body.trips.length, 0);

    // His own audit trail is still there: it is the administration record.
    assert.equal((await get('/api/audit', token)).status, 200);
  });

  it('records the login in the audit log inside the right tenant', async () => {
    const token = await login('a@nile.test');
    const audit = await get('/api/audit', token);
    assert.equal(audit.status, 200);
    assert.equal(audit.body.entries[0].action, 'auth.login');
    assert.ok(audit.body.entries.every((row) => row.ownerId === ids.ownerA));
  });

  it('stops accepting a token after logout', async () => {
    const token = await login('a@nile.test');
    assert.equal((await get('/api/vehicles', token)).status, 200);

    const out = await api('/api/auth/logout', { method: 'POST', ...authed(token) });
    assert.equal(out.status, 200);

    assert.equal((await get('/api/vehicles', token)).status, 401);
  });
});
