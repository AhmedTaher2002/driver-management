import assert from 'node:assert/strict';
import { beforeEach, describe, it } from 'node:test';

import worker from '../src/index.js';
import { DeviceClient } from './helpers/client.mjs';
import { createD1 } from './helpers/d1.mjs';
import { ids, login, seedTwoTenants } from './helpers/fixtures.mjs';
import { applyMigrations } from './helpers/migrate.mjs';

/**
 * Two clients against one server, over real requests.
 *
 * The driver's phone records a trip or an expense into its own SQLite database
 * with no connection. The owner's phone opens and syncs and must not see it yet.
 * The driver comes back online, pushes its outbox, the owner pulls, and the entry
 * appears on the owner's device with the same server id the driver's row now
 * carries.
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

async function devices() {
  const driverToken = await login(api, '01000000001');
  const ownerToken = await login(api, 'a@nile.test');
  return {
    driver: new DeviceClient({
      name: 'driver phone',
      deviceId: 'dev_driver_a1',
      token: driverToken,
      api,
    }),
    owner: new DeviceClient({
      name: 'owner phone',
      deviceId: 'dev_owner_a',
      token: ownerToken,
      api,
    }),
  };
}

async function serverTrips() {
  const { results } = await env.DB.prepare('SELECT * FROM trips ORDER BY created_at').all();
  return results;
}

async function serverExpenses() {
  const { results } = await env.DB.prepare('SELECT * FROM expenses ORDER BY created_at').all();
  return results;
}

describe('sync between a driver phone and an owner phone', () => {
  beforeEach(async () => {
    freshEnv();
    await seedTwoTenants(env);
  });

  it('carries a trip recorded offline on the driver phone to the owner phone', async () => {
    const { driver, owner } = await devices();

    driver.online = false;
    const clientId = driver.recordTrip({
      vehicleId: ids.vehicleA1,
      source: 'driver_manual',
      from: 'القاهرة',
      to: 'أسيوط',
      startTime: Date.UTC(2026, 11, 8, 5, 30),
      distanceM: 305200,
      priceMinor: 240000,
      status: 'pending_review',
    });

    assert.equal(driver.pendingCount(), 1, 'the trip is waiting in the outbox');
    assert.equal(driver.trips().length, 1, 'and it is already in the local database');
    assert.equal(driver.trips()[0].serverId, null);

    // The owner's phone opens and syncs: nothing new, because nothing was sent.
    await owner.sync();
    assert.equal(owner.trips().some((trip) => trip.clientId === clientId), false);

    // The driver gets a connection.
    driver.online = true;
    const first = await driver.sync();
    assert.equal(driver.pendingCount(), 0, 'the outbox is empty after the push');
    const pushed = first.pushed.find((result) => result.clientId === clientId);
    assert.equal(pushed.status, 'applied');
    assert.ok(pushed.serverId.startsWith('trp_'));

    // The driver's local row now points at the server row: identity kept.
    const local = driver.trips().find((trip) => trip.clientId === clientId);
    assert.equal(local.serverId, pushed.serverId);

    // The owner pulls and sees the same trip under the same server id.
    await owner.sync();
    const seen = owner.trips().find((trip) => trip.serverId === pushed.serverId);
    assert.ok(seen, 'the trip is on the owner device');
    assert.equal(seen.from, 'القاهرة');
    assert.equal(seen.to, 'أسيوط');
    assert.equal(seen.priceMinor, 240000);
    assert.equal(seen.driverId, ids.driverA1);
    assert.equal(seen.ownerId, ids.ownerA);
    assert.equal(seen.status, 'pending_review');
  });

  it('uploads an expense made with no connection when the connection returns', async () => {
    const { driver, owner } = await devices();

    driver.online = false;
    driver.recordExpense({
      vehicleId: ids.vehicleA1,
      category: 'fuel',
      amountMinor: 125000,
      description: 'تموين من كارت',
      expenseDate: Date.UTC(2026, 11, 8, 6, 0),
    });
    driver.recordExpense({
      vehicleId: ids.vehicleA1,
      category: 'tolls',
      amountMinor: 3500,
      expenseDate: Date.UTC(2026, 11, 8, 7, 0),
    });
    assert.equal(driver.pendingCount(), 2);

    await owner.sync();
    assert.deepEqual(
      owner.expenses().map((expense) => expense.amountMinor),
      [450000],
      'only the expense that was already on the server',
    );

    driver.online = true;
    await driver.sync();
    assert.equal(driver.pendingCount(), 0);

    await owner.sync();
    const uploaded = owner.expenses().filter((expense) => expense.amountMinor !== 450000);
    assert.equal(uploaded.length, 2);
    assert.deepEqual(
      uploaded.map((expense) => expense.amountMinor).sort((a, b) => a - b),
      [3500, 125000],
    );
    assert.ok(uploaded.every((expense) => expense.approvalStatus === 'pending'));
    assert.ok(uploaded.every((expense) => expense.driverId === ids.driverA1));
  });

  it('pushes the same outbox entry twice without creating a second trip', async () => {
    const { driver } = await devices();
    driver.online = false;
    const clientId = driver.recordTrip({
      vehicleId: ids.vehicleA1,
      startTime: Date.UTC(2026, 11, 8, 8, 0),
      priceMinor: 100000,
    });

    const before = (await serverTrips()).length;
    const body = JSON.stringify({
      deviceId: 'dev_driver_a1',
      entries: [
        {
          clientId,
          entity: 'trip',
          op: 'upsert',
          clientUpdatedAt: Date.now(),
          payload: { vehicleId: ids.vehicleA1, startTime: Date.UTC(2026, 11, 8, 8, 0), priceMinor: 100000 },
        },
      ],
    });

    const first = await driver.request('/api/sync/push', { method: 'POST', body });
    assert.equal(first.status, 200);
    assert.equal(first.body.results[0].status, 'applied');

    const again = await driver.request('/api/sync/push', { method: 'POST', body });
    assert.equal(again.status, 200);
    assert.equal(again.body.results[0].status, 'duplicate');
    assert.equal(again.body.results[0].serverId, first.body.results[0].serverId);

    assert.equal((await serverTrips()).length, before + 1, 'exactly one new trip');
  });

  it('refuses a trip pushed onto another driver\'s car', async () => {
    const { driver } = await devices();
    const before = (await serverTrips()).length;

    const response = await driver.request('/api/sync/push', {
      method: 'POST',
      body: JSON.stringify({
        deviceId: 'dev_driver_a1',
        entries: [
          {
            clientId: 'c_wrong_car',
            entity: 'trip',
            op: 'upsert',
            clientUpdatedAt: Date.now(),
            payload: { vehicleId: ids.vehicleB1, startTime: Date.now(), priceMinor: 5000 },
          },
          {
            clientId: 'c_other_driver',
            entity: 'trip',
            op: 'upsert',
            clientUpdatedAt: Date.now(),
            payload: {
              vehicleId: ids.vehicleA1,
              driverId: ids.driverA2,
              startTime: Date.now(),
              priceMinor: 5000,
            },
          },
        ],
      }),
    });

    assert.equal(response.status, 200);
    assert.equal(response.body.results[0].status, 'rejected');
    assert.equal(response.body.results[1].status, 'rejected');
    assert.equal((await serverTrips()).length, before, 'nothing was stored');
  });

  it('does not let sync approve a trip or create a commission', async () => {
    const { driver } = await devices();
    const response = await driver.request('/api/sync/push', {
      method: 'POST',
      body: JSON.stringify({
        deviceId: 'dev_driver_a1',
        entries: [
          {
            clientId: 'c_approve',
            entity: 'trip',
            op: 'upsert',
            clientUpdatedAt: Date.now(),
            payload: { vehicleId: ids.vehicleA1, startTime: Date.now(), status: 'approved' },
          },
        ],
      }),
    });
    assert.equal(response.body.results[0].status, 'rejected');

    const { results } = await env.DB.prepare(
      "SELECT count(*) AS n FROM financial_transactions WHERE type = 'commission'",
    ).all();
    assert.equal(Number(results[0].n), 2, 'the two seeded commissions and nothing more');
  });

  it('carries an owner edit back to the driver phone', async () => {
    const { driver, owner } = await devices();

    driver.online = false;
    driver.recordTrip({
      vehicleId: ids.vehicleA1,
      startTime: Date.UTC(2026, 11, 8, 9, 0),
      priceMinor: 150000,
      from: 'القاهرة',
      to: 'طنطا',
    });
    driver.online = true;
    const pushed = await driver.sync();
    const serverId = pushed.pushed[0].serverId;

    await owner.sync();
    assert.equal(owner.trips().find((trip) => trip.serverId === serverId).priceMinor, 150000);

    // The owner corrects the price on his phone.
    owner.recordTrip({ serverId, priceMinor: 165000, from: 'القاهرة', to: 'طنطا' });
    await owner.sync();

    await driver.sync();
    const corrected = driver.trips().find((trip) => trip.serverId === serverId);
    assert.equal(corrected.priceMinor, 165000, 'the correction reached the driver phone');

    const results = await serverTrips();
    assert.equal(results.find((row) => row.id === serverId).price_minor, 165000);
  });

  it('keeps each driver to his own rows in the pull', async () => {
    const { driver, owner } = await devices();

    // Owner records an expense for the other driver.
    owner.recordExpense({ driverId: ids.driverA2, vehicleId: ids.vehicleA2, category: 'maintenance', amountMinor: 90000 });
    await owner.sync();

    // The first driver pulls from his own cursor and must not see it.
    await driver.sync();
    assert.equal(
      driver.expenses().some((expense) => expense.amountMinor === 90000),
      false,
      "another driver's expense never reaches this phone",
    );
    assert.ok(driver.expenses().every((expense) => expense.driverId === ids.driverA1));
    assert.ok(driver.trips().every((trip) => trip.driverId === ids.driverA1));
  });

  it('gives a fresh device a snapshot of everything in scope on its first pull', async () => {
    const { driver, owner } = await devices();

    await owner.sync();
    assert.equal(owner.trips().length, 2, 'the two seeded trips of owner A');
    assert.equal(owner.expenses().length, 1);

    await driver.sync();
    assert.equal(driver.trips().length, 1, 'only his own trip');
    assert.equal(driver.trips()[0].serverId, ids.tripA1);
    assert.equal(driver.expenses().length, 1);
  });

  it('pulls only what changed after the stored cursor', async () => {
    const { driver, owner } = await devices();

    // One entry first, so the feed has a cursor to start from.
    driver.online = false;
    driver.recordExpense({ vehicleId: ids.vehicleA1, category: 'tolls', amountMinor: 1500 });
    driver.online = true;
    await driver.sync();

    await owner.sync();
    const cursor = owner.state('cursor');
    assert.ok(cursor > 0);

    const again = await owner.request(`/api/sync/changes?since=${cursor}`);
    assert.equal(again.status, 200);
    assert.deepEqual(again.body.changes, []);
    assert.equal(again.body.cursor, cursor);

    driver.online = false;
    driver.recordExpense({ vehicleId: ids.vehicleA1, category: 'food', amountMinor: 8000 });
    driver.online = true;
    await driver.sync();

    const after = await owner.request(`/api/sync/changes?since=${cursor}`);
    assert.equal(after.body.changes.length, 1);
    assert.equal(after.body.changes[0].entity, 'expense');
    assert.equal(after.body.changes[0].row.amountMinor, 8000);
    assert.ok(after.body.cursor > cursor);
  });

  it('deletes a row on the other device through the feed', async () => {
    const { driver, owner } = await devices();

    driver.online = false;
    driver.recordExpense({ vehicleId: ids.vehicleA1, category: 'other', amountMinor: 1000 });
    driver.online = true;
    const pushed = await driver.sync();
    const serverId = pushed.pushed[0].serverId;

    await owner.sync();
    assert.ok(owner.expenses().some((expense) => expense.serverId === serverId));

    const removed = await owner.request('/api/sync/push', {
      method: 'POST',
      body: JSON.stringify({
        deviceId: 'dev_owner_a',
        entries: [
          {
            clientId: 'c_delete_1',
            entity: 'expense',
            op: 'delete',
            clientUpdatedAt: Date.now(),
            payload: { serverId },
          },
        ],
      }),
    });
    assert.equal(removed.body.results[0].status, 'applied');

    await driver.sync();
    assert.equal(
      driver.expenses().some((expense) => expense.serverId === serverId),
      false,
      'the deleted expense is gone from the driver phone too',
    );
  });

  it('rejects a push with no device id and leaves the batch alone', async () => {
    const { driver } = await devices();
    const response = await driver.request('/api/sync/push', {
      method: 'POST',
      body: JSON.stringify({ entries: [] }),
    });
    assert.equal(response.status, 400);
    assert.equal(response.body.error.code, 'missing_device');
  });

  it('closes the sync endpoints to a request with no token', async () => {
    const push = await api('/api/sync/push', { method: 'POST', body: '{}' });
    assert.equal(push.status, 401);
    const pull = await api('/api/sync/changes?since=0');
    assert.equal(pull.status, 401);
  });
});
