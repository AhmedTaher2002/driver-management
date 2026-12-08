import assert from 'node:assert/strict';
import { beforeEach, describe, it } from 'node:test';

import worker from '../src/index.js';
import { createD1 } from './helpers/d1.mjs';
import { applyMigrations } from './helpers/migrate.mjs';

/**
 * Who may see what, decided by the server for every request and never by a menu.
 *
 *   - the super admin is platform level: owners, limits, settings, and nothing
 *     of an owner's operational data;
 *   - an owner admin sees only his own tenant;
 *   - a driver sees only what is his inside that tenant.
 *
 * Two throwaway owners with their own admins, drivers and trips prove it from
 * every side, including the by-id reads that a leaked id would otherwise open.
 */

const SETUP_TOKEN = 'isolation-secret';
const ADMIN = {
  name: 'أحمد طاهر',
  username: 'ahmed.taher',
  email: 'owner@fleet.test',
  password: 'fleet-pass-1',
};

let env;

function freshEnv() {
  const d1 = createD1();
  applyMigrations(d1);
  env = { DB: d1, PBKDF2_ITERATIONS: '2000', SESSION_TTL_HOURS: '720', SETUP_TOKEN };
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

function authed(token, method, body) {
  return {
    method,
    headers: { 'content-type': 'application/json', authorization: `Bearer ${token}` },
    body: body === undefined ? undefined : JSON.stringify(body),
  };
}

function bearer(token) {
  return { headers: { authorization: `Bearer ${token}` } };
}

async function login(identifier, password) {
  const response = await api('/api/auth/login', jsonInit('POST', { identifier, password }));
  assert.equal(response.status, 200, `login ${identifier}: ${JSON.stringify(response.body)}`);
  return response.body.token;
}

async function addOwner(superToken, company, username) {
  const response = await api(
    '/api/owners',
    authed(superToken, 'POST', {
      company,
      name: company,
      admin: { name: company, username, password: 'owner-pass-1' },
    }),
  );
  assert.equal(response.status, 201, JSON.stringify(response.body));
  return response.body;
}

async function addDriver(superToken, ownerId, name, phone) {
  const response = await api(
    '/api/drivers',
    authed(superToken, 'POST', { ownerId, name, phone }),
  );
  assert.equal(response.status, 201, JSON.stringify(response.body));
  return response.body.driver;
}

async function addVehicle(superToken, ownerId, plate, name, driverId) {
  const response = await api(
    '/api/vehicles',
    authed(superToken, 'POST', { ownerId, plate, name, driverId }),
  );
  assert.equal(response.status, 201, JSON.stringify(response.body));
  return response.body.vehicle;
}

async function addDriverLogin(superToken, ownerId, driverId, name, phone) {
  const response = await api(
    '/api/accounts',
    authed(superToken, 'POST', {
      role: 'driver',
      ownerId,
      driverId,
      name,
      identifier: phone,
      password: 'driver-pass-1',
    }),
  );
  assert.equal(response.status, 201, JSON.stringify(response.body));
}

async function addTrip(ownerId, vehicleId, driverId, number) {
  const now = Date.UTC(2026, 11, 8, 6, 0);
  await env.DB.prepare(
    `INSERT INTO trips (id, owner_id, vehicle_id, driver_id, number, source, start_time,
                        distance_m, price_minor, status, created_at, updated_at)
     VALUES (?, ?, ?, ?, ?, 'driver_manual', ?, 120000, 90000, 'approved', ?, ?)`,
  )
    .bind(`trp_${number}`, ownerId, vehicleId, driverId, number, now, now, now)
    .run();
  return `trp_${number}`;
}

describe('who sees what', () => {
  let superToken;
  let tenantA;
  let tenantB;

  beforeEach(async () => {
    freshEnv();
    const created = await api('/api/setup', jsonInit('POST', ADMIN, { 'x-setup-token': SETUP_TOKEN }));
    assert.equal(created.status, 201, JSON.stringify(created.body));
    superToken = await login(ADMIN.username, ADMIN.password);

    const a = await addOwner(superToken, 'شركة النيل للنقل', 'nile.admin');
    const b = await addOwner(superToken, 'مؤسسة الدلتا', 'delta.admin');

    const driverA1 = await addDriver(superToken, a.owner.id, 'سيد حسن', '01000000001');
    const driverA2 = await addDriver(superToken, a.owner.id, 'محمود عبد الرحمن', '01000000002');
    const driverB1 = await addDriver(superToken, b.owner.id, 'سواق الدلتا', '01000000003');
    const vehicleA1 = await addVehicle(superToken, a.owner.id, 'أ ب ج 1234', 'نقل 128', driverA1.id);
    const vehicleB1 = await addVehicle(superToken, b.owner.id, 'د هـ و 5678', 'قلاب 45', driverB1.id);

    await addDriverLogin(superToken, a.owner.id, driverA1.id, 'سيد حسن', '01000000001');
    await addDriverLogin(superToken, b.owner.id, driverB1.id, 'سواق الدلتا', '01000000003');

    const tripA1 = await addTrip(a.owner.id, vehicleA1.id, driverA1.id, 'A1');
    const tripA2 = await addTrip(a.owner.id, vehicleA1.id, driverA2.id, 'A2');
    const tripB1 = await addTrip(b.owner.id, vehicleB1.id, driverB1.id, 'B1');

    tenantA = { ...a, driverA1, driverA2, vehicleA1, tripA1, tripA2, token: await login('nile.admin', 'owner-pass-1') };
    tenantB = { ...b, driverB1, vehicleB1, tripB1, token: await login('delta.admin', 'owner-pass-1') };
  });

  it('gives an owner admin his own tenant and nothing of the other one', async () => {
    const trips = await api('/api/trips', bearer(tenantA.token));
    assert.equal(trips.status, 200);
    assert.deepEqual(
      trips.body.trips.map((trip) => trip.id).sort(),
      [tenantA.tripA1, tenantA.tripA2].sort(),
    );

    const vehicles = await api('/api/vehicles', bearer(tenantA.token));
    assert.deepEqual(vehicles.body.vehicles.map((car) => car.id), [tenantA.vehicleA1.id]);

    const drivers = await api('/api/drivers', bearer(tenantA.token));
    assert.deepEqual(
      drivers.body.drivers.map((driver) => driver.id).sort(),
      [tenantA.driverA1.id, tenantA.driverA2.id].sort(),
    );

    // By id: knowing the other tenant's id does not open it.
    assert.equal((await api(`/api/trips/${tenantB.tripB1}`, bearer(tenantA.token))).status, 404);
    assert.equal((await api(`/api/vehicles/${tenantB.vehicleB1.id}`, bearer(tenantA.token))).status, 404);
    assert.equal((await api(`/api/drivers/${tenantB.driverB1.id}`, bearer(tenantA.token))).status, 404);

    // And it is symmetric.
    const otherTrips = await api('/api/trips', bearer(tenantB.token));
    assert.deepEqual(otherTrips.body.trips.map((trip) => trip.id), [tenantB.tripB1]);
    assert.equal((await api(`/api/trips/${tenantA.tripA1}`, bearer(tenantA.token))).status, 200);
    assert.equal((await api(`/api/trips/${tenantA.tripA1}`, bearer(tenantB.token))).status, 404);
  });

  it('gives a driver only his own rows', async () => {
    const driverToken = await login('01000000001', 'driver-pass-1');

    const trips = await api('/api/trips', bearer(driverToken));
    assert.equal(trips.status, 200);
    assert.deepEqual(trips.body.trips.map((trip) => trip.id), [tenantA.tripA1]);

    // The other driver in the same tenant, and the other tenant: both closed.
    assert.equal((await api(`/api/trips/${tenantA.tripA2}`, bearer(driverToken))).status, 404);
    assert.equal((await api(`/api/trips/${tenantB.tripB1}`, bearer(driverToken))).status, 404);

    const vehicles = await api('/api/vehicles', bearer(driverToken));
    assert.deepEqual(vehicles.body.vehicles.map((car) => car.id), [tenantA.vehicleA1.id]);

    // A driver provisions nobody and reads no other driver's ledger.
    const attempt = await api(
      '/api/drivers',
      authed(driverToken, 'POST', { name: 'سواق جديد', phone: '01000000009' }),
    );
    assert.equal(attempt.status, 403);
    assert.equal(
      (await api(`/api/drivers/${tenantA.driverA2.id}/ledger`, bearer(driverToken))).status,
      404,
    );
  });

  it('keeps the super admin at the platform level', async () => {
    const trips = await api('/api/trips', bearer(superToken));
    assert.equal(trips.status, 200);
    assert.equal(trips.body.trips.length, 0);
    assert.equal((await api('/api/vehicles', bearer(superToken))).body.vehicles.length, 0);
    assert.equal((await api('/api/drivers', bearer(superToken))).body.drivers.length, 0);
    assert.equal((await api(`/api/trips/${tenantA.tripA1}`, bearer(superToken))).status, 404);

    // What he does own: the owners list, their limits, and the platform settings.
    const owners = await api('/api/owners', bearer(superToken));
    assert.equal(owners.body.owners.length, 2);
    const limits = await api(
      `/api/owners/${tenantA.owner.id}`,
      authed(superToken, 'PATCH', { maxAdmins: 2, maxDrivers: 5 }),
    );
    assert.equal(limits.status, 200);
  });
});
