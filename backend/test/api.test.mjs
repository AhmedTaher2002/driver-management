import assert from 'node:assert/strict';
import { beforeEach, describe, it } from 'node:test';

import { passwordRecord } from '../src/auth.js';
import worker from '../src/index.js';
import { createD1 } from './helpers/d1.mjs';
import { applyMigrations } from './helpers/migrate.mjs';

/**
 * Two owners, each with his own drivers, cars, trips, expenses, ledger and
 * settlements. Every test here is about one question: can account X reach
 * account Y's rows?
 *
 * The Worker is called directly with a Request, and its D1 binding is a SQLite
 * database in this process with the real migrations applied.
 */

const PASSWORD = 'test-pass-123';
const ITERATIONS = 2000;

const ids = {
  ownerA: 'own_a',
  ownerB: 'own_b',
  driverA1: 'drv_a1',
  driverA2: 'drv_a2',
  driverB1: 'drv_b1',
  vehicleA1: 'veh_a1',
  vehicleA2: 'veh_a2',
  vehicleB1: 'veh_b1',
  tripA1: 'trp_a1',
  tripA2: 'trp_a2',
  tripB1: 'trp_b1',
  expenseA1: 'exp_a1',
  expenseB1: 'exp_b1',
  settlementA1: 'set_a1',
  settlementB1: 'set_b1',
};

const now = Date.UTC(2026, 11, 1, 8, 0, 0);

let env;

function freshEnv() {
  const d1 = createD1();
  applyMigrations(d1);
  env = { DB: d1, PBKDF2_ITERATIONS: String(ITERATIONS), SESSION_TTL_HOURS: '720' };
}

async function api(path, init) {
  const response = await worker.fetch(new Request(`https://api.test${path}`, init), env);
  return { status: response.status, body: await response.json() };
}

async function insertAccount({ id, email, phone, name, role, ownerId, driverId }) {
  const record = await passwordRecord(PASSWORD, ITERATIONS);
  await env.DB.prepare(
    `INSERT INTO accounts (id, email, phone, name, role, owner_id, driver_id,
                           password_hash, password_salt, password_iterations,
                           active, created_at, updated_at)
     VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 1, ?, ?)`,
  )
    .bind(
      id,
      email ?? null,
      phone ?? null,
      name,
      role,
      ownerId ?? null,
      driverId ?? null,
      record.hash,
      record.salt,
      record.iterations,
      now,
      now,
    )
    .run();
}

async function seedTwoTenants() {
  await env.DB.batch([
    env.DB.prepare(
      `INSERT INTO owners (id, company, name, phone, email, active, created_at, updated_at)
       VALUES ('own_a', 'شركة النيل', 'أحمد صابر', '01001112233', 'a@nile.test', 1, ?, ?),
              ('own_b', 'مؤسسة الدلتا', 'منى عبد الله', '01225558899', 'b@delta.test', 1, ?, ?)`,
    ).bind(now, now, now, now),
    env.DB.prepare(
      `INSERT INTO drivers (id, owner_id, name, phone, licence, active, created_at, updated_at)
       VALUES ('drv_a1', 'own_a', 'محمود', '01000000001', 'LIC-1', 1, ?, ?),
              ('drv_a2', 'own_a', 'كريم', '01000000002', 'LIC-2', 1, ?, ?),
              ('drv_b1', 'own_b', 'سيد', '01000000003', 'LIC-3', 1, ?, ?)`,
    ).bind(now, now, now, now, now, now),
    env.DB.prepare(
      `INSERT INTO vehicles (id, owner_id, plate, name, brand, model, driver_id, active, created_at, updated_at)
       VALUES ('veh_a1', 'own_a', 'أ ب ج 1234', 'نقل 128', 'مرسيدس', 'أكتروس', 'drv_a1', 1, ?, ?),
              ('veh_a2', 'own_a', 'ز ح ط 9012', 'ثلاجة 12', 'إيسوزو', 'NPR', NULL, 1, ?, ?),
              ('veh_b1', 'own_b', 'د هـ و 5678', 'قلاب 45', 'مان', 'TGS', 'drv_b1', 1, ?, ?)`,
    ).bind(now, now, now, now, now, now),
    env.DB.prepare(
      `INSERT INTO trips (id, owner_id, vehicle_id, driver_id, number, source,
                          loading_location, unloading_location, start_time, distance_m,
                          price_minor, commission_minor, status, created_at, updated_at)
       VALUES ('trp_a1', 'own_a', 'veh_a1', 'drv_a1', 'TRP-A-1', 'automatic_gps', 'القاهرة', 'الإسكندرية', ?, 214500, 185000, 18500, 'approved', ?, ?),
              ('trp_a2', 'own_a', 'veh_a2', 'drv_a2', 'TRP-A-2', 'driver_manual', 'الجيزة', 'بنها', ?, 96000, 120000, 12000, 'pending_review', ?, ?),
              ('trp_b1', 'own_b', 'veh_b1', 'drv_b1', 'TRP-B-1', 'automatic_gps', 'طنطا', 'بورسعيد', ?, 268000, 220000, 22000, 'approved', ?, ?)`,
    ).bind(now, now, now, now, now, now, now, now, now),
    env.DB.prepare(
      `INSERT INTO expenses (id, owner_id, trip_id, driver_id, vehicle_id, category,
                             amount_minor, description, expense_date, approval_status, created_at, updated_at)
       VALUES ('exp_a1', 'own_a', 'trp_a1', 'drv_a1', 'veh_a1', 'fuel', 450000, 'تموين كامل', ?, 'approved', ?, ?),
              ('exp_b1', 'own_b', 'trp_b1', 'drv_b1', 'veh_b1', 'tolls', 15000, 'رسوم طريق', ?, 'approved', ?, ?)`,
    ).bind(now, now, now, now, now, now),
    env.DB.prepare(
      `INSERT INTO financial_transactions (id, owner_id, driver_id, trip_id, type, amount_minor,
                                           note, status, occurred_at, created_at)
       VALUES ('fin_a1', 'own_a', 'drv_a1', 'trp_a1', 'commission', 18500, 'عمولة رحلة', 'approved', ?, ?),
              ('fin_b1', 'own_b', 'drv_b1', 'trp_b1', 'commission', 22000, 'عمولة رحلة', 'approved', ?, ?)`,
    ).bind(now, now, now, now),
    env.DB.prepare(
      `INSERT INTO statement_settlements (id, owner_id, driver_id, vehicle_id, period_start, period_end,
                                          net_minor, status, created_at, updated_at)
       VALUES ('set_a1', 'own_a', 'drv_a1', 'veh_a1', ?, ?, 18500, 'settled', ?, ?),
              ('set_b1', 'own_b', 'drv_b1', 'veh_b1', ?, ?, 22000, 'open', ?, ?)`,
    ).bind(now, now, now, now, now, now, now, now),
  ]);

  await insertAccount({
    id: 'acc_super',
    email: 'root@fleet.test',
    name: 'سوبر أدمن',
    role: 'super_admin',
  });
  await insertAccount({
    id: 'acc_owner_a',
    email: 'a@nile.test',
    name: 'أحمد صابر',
    role: 'owner_admin',
    ownerId: ids.ownerA,
  });
  await insertAccount({
    id: 'acc_owner_b',
    email: 'b@delta.test',
    name: 'منى عبد الله',
    role: 'owner_admin',
    ownerId: ids.ownerB,
  });
  await insertAccount({
    id: 'acc_driver_a1',
    phone: '01000000001',
    name: 'محمود',
    role: 'driver',
    ownerId: ids.ownerA,
    driverId: ids.driverA1,
  });
  await insertAccount({
    id: 'acc_driver_b1',
    phone: '01000000003',
    name: 'سيد',
    role: 'driver',
    ownerId: ids.ownerB,
    driverId: ids.driverB1,
  });
}

async function login(identifier, password = PASSWORD) {
  const response = await api('/api/auth/login', {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ identifier, password }),
  });
  assert.equal(response.status, 200, `login failed for ${identifier}`);
  return response.body.token;
}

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
    await seedTwoTenants();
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

  it('shows the super admin every tenant', async () => {
    const token = await login('root@fleet.test');

    const vehicles = await get('/api/vehicles', token);
    assert.equal(vehicles.body.vehicles.length, 3);

    const drivers = await get('/api/drivers', token);
    assert.equal(drivers.body.drivers.length, 3);

    const trips = await get('/api/trips', token);
    assert.equal(trips.body.trips.length, 3);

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
