import assert from 'node:assert/strict';
import { beforeEach, describe, it } from 'node:test';

import worker from '../src/index.js';
import { DeviceClient } from './helpers/client.mjs';
import { createD1 } from './helpers/d1.mjs';
import { ids, login, seedTwoTenants } from './helpers/fixtures.mjs';
import { applyMigrations } from './helpers/migrate.mjs';

/**
 * A receipt thumbnail that rides inside the expense row.
 *
 * The full-size photo stays on the driver's phone. The phone shrinks the picture
 * at save time and sends it with the expense, so the owner sees the receipt on a
 * deployment with no photo bucket at all. These tests cover the row round trip,
 * the size limit, and the endpoints that need a bucket saying so plainly instead
 * of failing in a confusing way.
 */

const THUMBNAIL = Buffer.from('fake jpeg bytes for a receipt').toString('base64');

let env;

function freshEnv() {
  const d1 = createD1();
  applyMigrations(d1);
  env = { DB: d1, PBKDF2_ITERATIONS: '2000', SESSION_TTL_HOURS: '720' };
}

async function api(path, init) {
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
  };
}

describe('receipt thumbnails inside the expense row', () => {
  beforeEach(async () => {
    freshEnv();
    await seedTwoTenants(env);
  });

  it('carries a thumbnail from the driver phone to the owner phone', async () => {
    const { driver, owner } = await devices();

    driver.online = false;
    driver.recordExpense({
      vehicleId: ids.vehicleA1,
      category: 'fuel',
      amountMinor: 310000,
      description: 'فاتورة تموين',
      expenseDate: Date.UTC(2026, 11, 8, 6, 0),
      thumbnail: THUMBNAIL,
    });
    driver.online = true;
    const pushed = await driver.sync();
    const serverId = pushed.pushed?.[0]?.serverId;
    assert.ok(serverId, `push: ${JSON.stringify(pushed)}`);

    // The driver's own row comes back with it too.
    assert.equal(pushed.pushed[0].row.thumbnail, THUMBNAIL);

    await owner.sync();
    const expense = owner.expenses().find((row) => row.serverId === serverId);
    assert.ok(expense, 'the expense is on the owner device');
    assert.equal(expense.thumbnail, THUMBNAIL);
  });

  it('leaves the thumbnail empty when the phone has no picture', async () => {
    const { driver, owner } = await devices();
    driver.online = false;
    driver.recordExpense({
      vehicleId: ids.vehicleA1,
      category: 'tolls',
      amountMinor: 3500,
      description: 'كارت الطريق',
      expenseDate: Date.UTC(2026, 11, 8, 7, 0),
    });
    driver.online = true;
    const pushed = await driver.sync();
    const serverId = pushed.pushed?.[0]?.serverId;

    await owner.sync();
    const expense = owner.expenses().find((row) => row.serverId === serverId);
    assert.equal(expense.thumbnail, null);
  });

  it('refuses a thumbnail that is bigger than a receipt', async () => {
    const { driver } = await devices();
    driver.online = false;
    driver.recordExpense({
      vehicleId: ids.vehicleA1,
      category: 'fuel',
      amountMinor: 100000,
      description: 'صورة كبيرة',
      expenseDate: Date.UTC(2026, 11, 8, 8, 0),
      thumbnail: 'A'.repeat(230000),
    });
    driver.online = true;
    const pushed = await driver.sync();
    const result = pushed.pushed?.[0];
    assert.equal(result.status, 'rejected');
    assert.match(String(result.error), /base64 characters/);
  });

  it('says plainly that photo storage is not configured', async () => {
    const { driver } = await devices();
    const upload = await driver.request(
      `/api/attachments?entityType=expense&entityId=${ids.expenseA1}&filename=receipt.jpg&mimeType=image/jpeg`,
      { method: 'POST', body: new Uint8Array([0xff, 0xd8, 0xff]) },
    );
    assert.equal(upload.status, 503);
    assert.equal(upload.body.error.code, 'attachment_rejected');
    assert.match(upload.body.error.message, /not configured/i);
  });
});
