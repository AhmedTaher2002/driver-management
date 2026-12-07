import assert from 'node:assert/strict';
import { beforeEach, describe, it } from 'node:test';

import worker from '../src/index.js';
import { DeviceClient } from './helpers/client.mjs';
import { createD1 } from './helpers/d1.mjs';
import { ids, login, seedTwoTenants } from './helpers/fixtures.mjs';
import { applyMigrations } from './helpers/migrate.mjs';
import { createR2 } from './helpers/r2.mjs';

/**
 * A photo taken on the driver's phone with no connection, uploaded when the
 * connection comes back, and then visible to the owner with a working URL.
 */

const PHOTO = new Uint8Array([0xff, 0xd8, 0xff, 0xe0, 0x00, 0x10, 0x4a, 0x46, 0x49, 0x46, 0x00, 0x01]);

let env;
let bucket;

function freshEnv() {
  const d1 = createD1();
  applyMigrations(d1);
  bucket = createR2();
  env = {
    DB: d1,
    BUCKET: bucket,
    PBKDF2_ITERATIONS: '2000',
    SESSION_TTL_HOURS: '720',
  };
}

async function api(path, init) {
  const response = await worker.fetch(new Request(`https://api.test${path}`, init), env);
  return { status: response.status, body: await response.json() };
}

async function raw(path, token) {
  const response = await worker.fetch(
    new Request(`https://api.test${path}`, { headers: { authorization: `Bearer ${token}` } }),
    env,
  );
  return {
    status: response.status,
    contentType: response.headers.get('content-type'),
    bytes: new Uint8Array(await response.arrayBuffer()),
  };
}

async function devices() {
  return {
    driver: new DeviceClient({
      name: 'driver phone',
      deviceId: 'dev_driver_a1',
      token: await login(api, '01000000001'),
      api,
    }),
    owner: new DeviceClient({
      name: 'owner phone',
      deviceId: 'dev_owner_a',
      token: await login(api, 'a@nile.test'),
      api,
    }),
    otherOwner: new DeviceClient({
      name: 'other owner phone',
      deviceId: 'dev_owner_b',
      token: await login(api, 'b@delta.test'),
      api,
    }),
  };
}

async function recordExpenseOffline(driver) {
  driver.online = false;
  driver.recordExpense({
    vehicleId: ids.vehicleA1,
    category: 'fuel',
    amountMinor: 310000,
    description: 'فاتورة تموين',
    expenseDate: Date.UTC(2026, 11, 8, 6, 0),
  });
  driver.online = true;
  const pushed = await driver.sync();
  return pushed.pushed[0].serverId;
}

describe('expense photos through the outbox', () => {
  beforeEach(async () => {
    freshEnv();
    await seedTwoTenants(env);
  });

  it('uploads an offline expense photo and shows it on the owner side', async () => {
    const { driver, owner } = await devices();
    const serverId = await recordExpenseOffline(driver);

    const upload = await driver.request(
      `/api/attachments?entityType=expense&entityId=${serverId}&filename=receipt.jpg&mimeType=image/jpeg`,
      { method: 'POST', body: PHOTO },
    );
    assert.equal(upload.status, 201);
    assert.equal(upload.body.attachment.filename, 'receipt.jpg');
    assert.equal(upload.body.attachment.byteSize, PHOTO.byteLength);
    assert.equal(upload.body.attachment.url, `/api/attachments/${upload.body.attachment.id}/content`);

    // The owner pulls and the expense carries the photo URL.
    await owner.sync();
    const expense = owner.expenses().find((row) => row.serverId === serverId);
    assert.ok(expense, 'the expense is on the owner device');
    assert.equal(expense.photos.length, 1);
    assert.equal(expense.photos[0].url, upload.body.attachment.url);
    assert.equal(expense.photos[0].mimeType, 'image/jpeg');

    // And the URL really returns the bytes.
    const download = await raw(expense.photos[0].url, owner.token);
    assert.equal(download.status, 200);
    assert.equal(download.contentType, 'image/jpeg');
    assert.deepEqual([...download.bytes], [...PHOTO]);
  });

  it('keeps the photo inside the tenant that owns the expense', async () => {
    const { driver, owner, otherOwner } = await devices();
    const serverId = await recordExpenseOffline(driver);
    const upload = await driver.request(
      `/api/attachments?entityType=expense&entityId=${serverId}&filename=receipt.jpg&mimeType=image/jpeg`,
      { method: 'POST', body: PHOTO },
    );
    const url = upload.body.attachment.url;

    const stranger = await raw(url, otherOwner.token);
    assert.equal(stranger.status, 404);

    const strangerUpload = await otherOwner.request(
      `/api/attachments?entityType=expense&entityId=${serverId}&filename=x.jpg&mimeType=image/jpeg`,
      { method: 'POST', body: PHOTO },
    );
    assert.equal(strangerUpload.status, 404);

    // The owner of the fleet can read it.
    assert.equal((await raw(url, owner.token)).status, 200);
  });

  it('refuses a photo for a row that is not the driver\'s own', async () => {
    const { driver } = await devices();
    const response = await driver.request(
      `/api/attachments?entityType=expense&entityId=${ids.expenseA1}&filename=x.jpg&mimeType=image/jpeg`,
      { method: 'POST', body: PHOTO },
    );
    // exp_a1 belongs to driver A1 in the seed, so that one is allowed; the other
    // driver's expense is not.
    assert.equal(response.status, 201);

    const notMine = await driver.request(
      `/api/attachments?entityType=expense&entityId=${ids.expenseB1}&filename=x.jpg&mimeType=image/jpeg`,
      { method: 'POST', body: PHOTO },
    );
    assert.equal(notMine.status, 404);
  });

  it('rejects an empty photo and a photo with no target row', async () => {
    const { driver } = await devices();
    const empty = await driver.request(
      `/api/attachments?entityType=expense&entityId=${ids.expenseA1}&filename=x.jpg`,
      { method: 'POST', body: new Uint8Array() },
    );
    assert.equal(empty.status, 400);

    const noTarget = await driver.request(
      '/api/attachments?entityType=expense&filename=x.jpg',
      { method: 'POST', body: PHOTO },
    );
    assert.equal(noTarget.status, 400);

    const unknown = await driver.request(
      '/api/attachments?entityType=expense&entityId=exp_nope&filename=x.jpg',
      { method: 'POST', body: PHOTO },
    );
    assert.equal(unknown.status, 404);
  });

  it('answers both sync calls with the server clock for the handshake', async () => {
    const { driver } = await devices();
    const before = Date.now();
    driver.online = false;
    driver.recordExpense({ vehicleId: ids.vehicleA1, category: 'food', amountMinor: 5000 });
    driver.online = true;
    const pushed = await driver.sync();
    const after = Date.now();

    assert.ok(pushed.pushed.length === 1);
    const pushResponse = await driver.request('/api/sync/push', {
      method: 'POST',
      body: JSON.stringify({ deviceId: 'dev_driver_a1', entries: [] }),
    });
    assert.ok(pushResponse.body.serverTime >= before && pushResponse.body.serverTime <= after + 50);

    const pullResponse = await driver.request('/api/sync/changes?since=0');
    assert.ok(pullResponse.body.serverTime >= before);
    assert.ok(Number.isInteger(pullResponse.body.serverTime));
  });
});
