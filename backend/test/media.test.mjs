import assert from 'node:assert/strict';
import { beforeEach, describe, it } from 'node:test';

import worker from '../src/index.js';
import { createD1 } from './helpers/d1.mjs';
import { applyMigrations } from './helpers/migrate.mjs';
import { authed, ids, login, seedTwoTenants } from './helpers/fixtures.mjs';

/**
 * Vehicle photos and the one PATCH a car has: which driver holds it.
 *
 * The bytes live in D1 (no R2 on this account), so what matters here is who may
 * upload, who may look, and that a driver outside the car's tenant sees nothing.
 */

// A one-pixel PNG, enough to prove the bytes make the round trip.
const PNG = Buffer.from(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
  'base64',
);

let env;

function freshEnv() {
  const d1 = createD1();
  applyMigrations(d1);
  env = { DB: d1, PBKDF2_ITERATIONS: '2000', SESSION_TTL_HOURS: '720', SETUP_TOKEN: 's' };
}

async function api(path, init = {}) {
  const raw = await worker.fetch(new Request(`https://api.test${path}`, init), env);
  const response = raw.clone();
  const text = await raw.text();
  let body = null;
  try {
    body = text ? JSON.parse(text) : null;
  } catch {
    body = text;
  }
  return { status: response.status, body, response };
}

function upload(token, vehicleId, bytes = PNG, type = 'image/png') {
  return api(`/api/vehicles/${vehicleId}/photos?filename=car.png`, {
    method: 'POST',
    headers: { 'content-type': type, authorization: `Bearer ${token}` },
    body: bytes,
  });
}

beforeEach(async () => {
  freshEnv();
  await seedTwoTenants(env);
});

describe('vehicle photos', () => {
  it('the owner uploads a photo and reads the same bytes back', async () => {
    const token = await login(api, 'a@nile.test');

    const created = await upload(token, ids.vehicleA1);
    assert.equal(created.status, 201, JSON.stringify(created.body));
    assert.equal(created.body.photo.mimeType, 'image/png');
    assert.equal(created.body.photo.byteSize, PNG.length);

    const listed = await api(`/api/vehicles/${ids.vehicleA1}/photos`, authed(token));
    assert.equal(listed.status, 200);
    assert.equal(listed.body.photos.length, 1);

    const content = await api(`/api/vehicle-photos/${created.body.photo.id}/content`, authed(token));
    assert.equal(content.status, 200);
    assert.equal(Buffer.from(await content.response.arrayBuffer()).length, PNG.length);
  });

  it('the driver of that car sees its photos', async () => {
    const owner = await login(api, 'a@nile.test');
    const created = await upload(owner, ids.vehicleA1);

    const driver = await login(api, '01000000001');
    const listed = await api(`/api/vehicles/${ids.vehicleA1}/photos`, authed(driver));
    assert.equal(listed.status, 200);
    assert.equal(listed.body.photos.length, 1);

    const content = await api(`/api/vehicle-photos/${created.body.photo.id}/content`, authed(driver));
    assert.equal(content.status, 200);
  });

  it('a car with no driver assigned is not the driver\'s to see', async () => {
    const owner = await login(api, 'a@nile.test');
    await upload(owner, ids.vehicleA2);

    const driver = await login(api, '01000000001');
    const listed = await api(`/api/vehicles/${ids.vehicleA2}/photos`, authed(driver));
    assert.equal(listed.status, 404);
  });

  it('another owner sees neither the photo list nor the bytes', async () => {
    const owner = await login(api, 'a@nile.test');
    const created = await upload(owner, ids.vehicleA1);

    const other = await login(api, 'b@delta.test');
    const listed = await api(`/api/vehicles/${ids.vehicleA1}/photos`, authed(other));
    assert.equal(listed.status, 404);

    const content = await api(`/api/vehicle-photos/${created.body.photo.id}/content`, authed(other));
    assert.equal(content.status, 404);
  });

  it('a driver cannot upload, and a PDF is refused', async () => {
    const driver = await login(api, '01000000001');
    const byDriver = await upload(driver, ids.vehicleA1);
    assert.equal(byDriver.status, 404, 'a driver is not told the car exists');

    const owner = await login(api, 'a@nile.test');
    const pdf = await upload(owner, ids.vehicleA1, Buffer.from('%PDF-1.4'), 'application/pdf');
    assert.equal(pdf.status, 400);
    assert.equal(pdf.body.error.code, 'bad_type');
  });
});

describe('assigning a car to a driver', () => {
  it('the owner moves a car to one of his drivers and back', async () => {
    const token = await login(api, 'a@nile.test');

    const assigned = await api(`/api/vehicles/${ids.vehicleA2}`, {
      method: 'PATCH',
      headers: { 'content-type': 'application/json', authorization: `Bearer ${token}` },
      body: JSON.stringify({ driverId: ids.driverA2 }),
    });
    assert.equal(assigned.status, 200, JSON.stringify(assigned.body));
    assert.equal(assigned.body.vehicle.driverId, ids.driverA2);

    const cleared = await api(`/api/vehicles/${ids.vehicleA2}`, {
      method: 'PATCH',
      headers: { 'content-type': 'application/json', authorization: `Bearer ${token}` },
      body: JSON.stringify({ driverId: null }),
    });
    assert.equal(cleared.body.vehicle.driverId, null);
  });

  it('a driver from another owner cannot be put on the car', async () => {
    const token = await login(api, 'a@nile.test');
    const result = await api(`/api/vehicles/${ids.vehicleA2}`, {
      method: 'PATCH',
      headers: { 'content-type': 'application/json', authorization: `Bearer ${token}` },
      body: JSON.stringify({ driverId: ids.driverB1 }),
    });

    assert.equal(result.status, 400);
    assert.equal(result.body.error.code, 'bad_driver');
  });

  it('a driver cannot reassign a car, and neither owner can touch the other\'s', async () => {
    const driver = await login(api, '01000000001');
    const byDriver = await api(`/api/vehicles/${ids.vehicleA1}`, {
      method: 'PATCH',
      headers: { 'content-type': 'application/json', authorization: `Bearer ${driver}` },
      body: JSON.stringify({ driverId: ids.driverA2 }),
    });
    assert.equal(byDriver.status, 403);

    const other = await login(api, 'b@delta.test');
    const byOtherOwner = await api(`/api/vehicles/${ids.vehicleA1}`, {
      method: 'PATCH',
      headers: { 'content-type': 'application/json', authorization: `Bearer ${other}` },
      body: JSON.stringify({ driverId: ids.driverB1 }),
    });
    assert.equal(byOtherOwner.status, 404);
  });
});
