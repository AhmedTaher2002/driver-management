import assert from 'node:assert/strict';
import { beforeEach, describe, it } from 'node:test';

import worker from '../src/index.js';
import { createD1 } from './helpers/d1.mjs';
import { applyMigrations } from './helpers/migrate.mjs';

/**
 * The administration side: the owners list, adding an owner who can sign in the
 * moment he is created, and the guarded delete that takes an owner's whole
 * footprint away without leaving rows behind or touching anybody else's.
 */

const SETUP_TOKEN = 'admin-secret-123';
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

async function superAdmin() {
  const created = await api('/api/setup', jsonInit('POST', ADMIN, { 'x-setup-token': SETUP_TOKEN }));
  assert.equal(created.status, 201, JSON.stringify(created.body));
  const login = await api('/api/auth/login', jsonInit('POST', { identifier: ADMIN.username, password: ADMIN.password }));
  assert.equal(login.status, 200);
  return login.body.token;
}

async function addOwner(token, company, username) {
  const response = await api(
    '/api/owners',
    authed(token, 'POST', {
      company,
      name: 'أحمد صابر',
      phone: '01001112233',
      email: `${username}@nile.test`,
      admin: {
        name: 'أحمد صابر',
        username,
        email: `${username}@nile.test`,
        password: 'owner-pass-1',
      },
    }),
  );
  assert.equal(response.status, 201, JSON.stringify(response.body));
  return response.body;
}

/** Rows in every table an owner touches, so the cascade has something to remove. */
async function seedOwnerData(ownerId, loginId, username) {
  const now = Date.UTC(2026, 11, 8, 6, 0);
  const driverId = `drv_${username}`;
  const vehicleId = `veh_${username}`;
  const tripId = `trp_${username}`;
  const settlementId = `stl_${username}`;

  await env.DB.prepare(
    `INSERT INTO drivers (id, owner_id, name, phone, active, created_at, updated_at)
     VALUES (?, ?, 'سيد حسن', '01000000002', 1, ?, ?)`,
  ).bind(driverId, ownerId, now, now).run();
  await env.DB.prepare(
    `INSERT INTO vehicles (id, owner_id, plate, name, driver_id, active, created_at, updated_at)
     VALUES (?, ?, 'أ ب ج 1234', 'نقل 128', ?, 1, ?, ?)`,
  ).bind(vehicleId, ownerId, driverId, now, now).run();
  await env.DB.prepare(
    `INSERT INTO vehicle_assignments (id, owner_id, vehicle_id, driver_id, from_date, created_at)
     VALUES (?, ?, ?, ?, ?, ?)`,
  ).bind(`asg_${username}`, ownerId, vehicleId, driverId, now, now).run();
  await env.DB.prepare(
    `INSERT INTO commission_rules (id, owner_id, vehicle_id, basis, value_bp, effective_from, created_at)
     VALUES (?, ?, ?, 'percent', 1000, ?, ?)`,
  ).bind(`cmr_${username}`, ownerId, vehicleId, now, now).run();
  await env.DB.prepare(
    `INSERT INTO trips (id, owner_id, vehicle_id, driver_id, number, source, start_time,
                        distance_m, price_minor, status, created_at, updated_at)
     VALUES (?, ?, ?, ?, ?, 'driver_manual', ?, 305200, 240000, 'approved', ?, ?)`,
  ).bind(tripId, ownerId, vehicleId, driverId, `T-${username}`, now, now, now).run();
  await env.DB.prepare(
    `INSERT INTO trip_stops (id, owner_id, trip_id, seq, kind, created_at)
     VALUES (?, ?, ?, 1, 'loading', ?)`,
  ).bind(`stp_${username}`, ownerId, tripId, now).run();
  await env.DB.prepare(
    `INSERT INTO expenses (id, owner_id, trip_id, driver_id, vehicle_id, category, amount_minor,
                           expense_date, approval_status, created_at, updated_at)
     VALUES (?, ?, ?, ?, ?, 'fuel', 120000, ?, 'approved', ?, ?)`,
  ).bind(`exp_${username}`, ownerId, tripId, driverId, vehicleId, now, now, now).run();
  await env.DB.prepare(
    `INSERT INTO attachments (id, owner_id, entity_type, entity_id, r2_key, filename, mime_type, byte_size, uploaded_by, created_at)
     VALUES (?, ?, 'expense', ?, ?, 'receipt.jpg', 'image/jpeg', 1200, ?, ?)`,
  ).bind(`att_${username}`, ownerId, `exp_${username}`, `r2/${username}.jpg`, loginId, now).run();
  await env.DB.prepare(
    `INSERT INTO driver_financial_accounts (id, owner_id, driver_id, created_at)
     VALUES (?, ?, ?, ?)`,
  ).bind(`dfa_${username}`, ownerId, driverId, now).run();
  await env.DB.prepare(
    `INSERT INTO financial_transactions (id, owner_id, driver_id, trip_id, type, amount_minor,
                                         status, occurred_at, created_at)
     VALUES (?, ?, ?, ?, 'commission', 24000, 'approved', ?, ?)`,
  ).bind(`ftr_${username}`, ownerId, driverId, tripId, now, now).run();
  await env.DB.prepare(
    `INSERT INTO statement_settlements (id, owner_id, driver_id, vehicle_id, period_start, period_end,
                                        net_minor, status, created_at, updated_at)
     VALUES (?, ?, ?, ?, ?, ?, 100000, 'open', ?, ?)`,
  ).bind(settlementId, ownerId, driverId, vehicleId, now, now, now, now).run();
  await env.DB.prepare(
    `INSERT INTO statement_settlement_events (id, owner_id, settlement_id, action, occurred_at)
     VALUES (?, ?, ?, 'created', ?)`,
  ).bind(`sev_${username}`, ownerId, settlementId, now).run();
  await env.DB.prepare(
    `INSERT INTO sync_devices (id, owner_id, account_id, label, first_seen_at, last_seen_at)
     VALUES (?, ?, ?, 'phone', ?, ?)`,
  ).bind(`dev_${username}`, ownerId, loginId, now, now).run();
  await env.DB.prepare(
    `INSERT INTO sync_client_ids (device_id, client_id, owner_id, entity, server_id, created_at)
     VALUES (?, 'c1', ?, 'trip', ?, ?)`,
  ).bind(`dev_${username}`, ownerId, tripId, now).run();
  await env.DB.prepare(
    `INSERT INTO sync_changes (owner_id, entity, row_id, op, changed_at) VALUES (?, 'trip', ?, 'upsert', ?)`,
  ).bind(ownerId, tripId, now).run();
  return { driverId, vehicleId, tripId };
}

async function countOwnerRows(ownerId) {
  const tables = [
    'drivers',
    'vehicles',
    'vehicle_assignments',
    'commission_rules',
    'trips',
    'trip_stops',
    'expenses',
    'attachments',
    'driver_financial_accounts',
    'financial_transactions',
    'statement_settlements',
    'statement_settlement_events',
    'accounts',
    'sync_devices',
    'sync_client_ids',
    'sync_changes',
  ];
  const counts = {};
  for (const table of tables) {
    const row = await env.DB.prepare(`SELECT count(*) AS n FROM ${table} WHERE owner_id = ?`)
      .bind(ownerId)
      .first();
    counts[table] = Number(row.n);
  }
  return counts;
}

describe('the administration side', () => {
  beforeEach(() => freshEnv());

  it('adds an owner who can sign in straight away', async () => {
    const token = await superAdmin();
    const created = await addOwner(token, 'شركة النيل للنقل', 'nile.admin');

    assert.equal(created.owner.company, 'شركة النيل للنقل');
    assert.equal(created.account.username, 'nile.admin');
    assert.equal(created.account.role, 'owner_admin');

    const login = await api(
      '/api/auth/login',
      jsonInit('POST', { identifier: 'nile.admin', password: 'owner-pass-1' }),
    );
    assert.equal(login.status, 200, JSON.stringify(login.body));
    assert.equal(login.body.account.role, 'owner_admin');
    assert.equal(login.body.account.username, 'nile.admin');
  });

  it('refuses an owner login with a bad username or a taken one', async () => {
    const token = await superAdmin();
    const bad = await api(
      '/api/owners',
      authed(token, 'POST', {
        company: 'شركة',
        name: 'اسم',
        admin: { username: 'no spaces allowed', password: 'owner-pass-1' },
      }),
    );
    assert.equal(bad.status, 400);
    assert.equal(bad.body.error.code, 'bad_username');

    await addOwner(token, 'شركة النيل للنقل', 'nile.admin');
    const taken = await api(
      '/api/owners',
      authed(token, 'POST', {
        company: 'شركة تانية',
        name: 'اسم تاني',
        admin: { username: 'nile.admin', password: 'owner-pass-2' },
      }),
    );
    assert.equal(taken.status, 409);
    assert.equal(taken.body.error.code, 'duplicate_username');

    const owners = await env.DB.prepare('SELECT count(*) AS n FROM owners').first();
    assert.equal(Number(owners.n), 1, 'the refused owner was not created either');
  });

  it('lists the owners with the size of each one', async () => {
    const token = await superAdmin();
    const { owner } = await addOwner(token, 'شركة النيل للنقل', 'nile.admin');
    const listed = await api('/api/owners', {
      headers: { authorization: `Bearer ${token}` },
    });
    assert.equal(listed.status, 200);
    assert.equal(listed.body.owners.length, 1);
    const [row] = listed.body.owners;
    assert.equal(row.id, owner.id);
    assert.equal(row.company, 'شركة النيل للنقل');
    assert.deepEqual(row.counts, { vehicles: 0, drivers: 0, trips: 0, accounts: 1 });
  });

  it('shows what a delete would remove and refuses to delete without a confirmation', async () => {
    const token = await superAdmin();
    const { owner, account } = await addOwner(token, 'شركة النيل للنقل', 'nile.admin');
    await seedOwnerData(owner.id, account.id, 'nile');

    const footprint = await api(`/api/owners/${owner.id}/footprint`, {
      headers: { authorization: `Bearer ${token}` },
    });
    assert.equal(footprint.status, 200);
    assert.equal(footprint.body.counts.drivers, 1);
    assert.equal(footprint.body.counts.vehicles, 1);
    assert.equal(footprint.body.counts.trips, 1);
    assert.equal(footprint.body.counts.expenses, 1);
    assert.equal(footprint.body.counts.accounts, 1);

    const refused = await api(`/api/owners/${owner.id}`, authed(token, 'DELETE', {}));
    assert.equal(refused.status, 400);
    assert.equal(refused.body.error.code, 'confirm_required');

    const still = await env.DB.prepare('SELECT count(*) AS n FROM owners').first();
    assert.equal(Number(still.n), 1, 'nothing was deleted without the confirmation');
  });

  it('deletes the owner and everything under him, and nobody else', async () => {
    const token = await superAdmin();
    const keep = await addOwner(token, 'مؤسسة الدلتا', 'delta.admin');
    await seedOwnerData(keep.owner.id, keep.account.id, 'delta');

    const doomed = await addOwner(token, 'شركة النيل للنقل', 'nile.admin');
    await seedOwnerData(doomed.owner.id, doomed.account.id, 'nile');

    const before = await countOwnerRows(doomed.owner.id);
    for (const [table, count] of Object.entries(before)) {
      assert.ok(count > 0, `${table} had no rows to delete`);
    }

    const deleted = await api(
      `/api/owners/${doomed.owner.id}`,
      authed(token, 'DELETE', { confirm: 'DELETE' }),
    );
    assert.equal(deleted.status, 200, JSON.stringify(deleted.body));
    assert.equal(deleted.body.deleted, true);
    assert.equal(deleted.body.counts.trips, 1);

    const after = await countOwnerRows(doomed.owner.id);
    for (const [table, count] of Object.entries(after)) {
      assert.equal(count, 0, `${table} still has rows for the deleted owner`);
    }
    const ownersLeft = await env.DB.prepare('SELECT id FROM owners').all();
    assert.deepEqual(
      ownersLeft.results.map((row) => row.id),
      [keep.owner.id],
    );

    // His login is gone with him, and the other owner still works.
    const goneLogin = await api(
      '/api/auth/login',
      jsonInit('POST', { identifier: 'nile.admin', password: 'owner-pass-1' }),
    );
    assert.equal(goneLogin.status, 401);
    const keepLogin = await api(
      '/api/auth/login',
      jsonInit('POST', { identifier: 'delta.admin', password: 'owner-pass-1' }),
    );
    assert.equal(keepLogin.status, 200);

    // The other owner's data is untouched.
    const keepCounts = await countOwnerRows(keep.owner.id);
    assert.equal(keepCounts.trips, 1);
    assert.equal(keepCounts.expenses, 1);

    // One audit row records what was removed, and it survives the owner.
    const audit = await env.DB.prepare(
      "SELECT action, entity_id, detail_json FROM audit_logs WHERE action = 'owner.deleted'",
    ).all();
    assert.equal(audit.results.length, 1);
    assert.equal(audit.results[0].entity_id, doomed.owner.id);
    const detail = JSON.parse(audit.results[0].detail_json);
    assert.equal(detail.company, 'شركة النيل للنقل');
    assert.equal(detail.counts.trips, 1);
  });

  it('sets an owner\'s admin and driver limits and enforces them', async () => {
    const token = await superAdmin();
    const { owner, account } = await addOwner(token, 'شركة النيل للنقل', 'nile.admin');

    const limits = await api(
      `/api/owners/${owner.id}`,
      authed(token, 'PATCH', { maxAdmins: 1, maxDrivers: 1 }),
    );
    assert.equal(limits.status, 200, JSON.stringify(limits.body));
    assert.equal(limits.body.owner.maxAdmins, 1);
    assert.equal(limits.body.owner.maxDrivers, 1);

    // A second admin for that owner is refused by the API, not by a screen.
    const secondAdmin = await api(
      '/api/accounts',
      authed(token, 'POST', {
        role: 'owner_admin',
        ownerId: owner.id,
        name: 'أدمن تاني',
        identifier: 'second@nile.test',
        username: 'nile.second',
        password: 'owner-pass-2',
      }),
    );
    assert.equal(secondAdmin.status, 409, JSON.stringify(secondAdmin.body));
    assert.equal(secondAdmin.body.error.code, 'limit_reached');

    const firstDriver = await api(
      '/api/drivers',
      authed(token, 'POST', { ownerId: owner.id, name: 'سيد حسن', phone: '01000000002' }),
    );
    assert.equal(firstDriver.status, 201, JSON.stringify(firstDriver.body));
    const secondDriver = await api(
      '/api/drivers',
      authed(token, 'POST', { ownerId: owner.id, name: 'محمود', phone: '01000000003' }),
    );
    assert.equal(secondDriver.status, 409, JSON.stringify(secondDriver.body));
    assert.equal(secondDriver.body.error.code, 'limit_reached');

    // Raising the limit opens the door again.
    const raised = await api(
      `/api/owners/${owner.id}`,
      authed(token, 'PATCH', { maxAdmins: 2, maxDrivers: 2 }),
    );
    assert.equal(raised.status, 200);
    const thirdDriver = await api(
      '/api/drivers',
      authed(token, 'POST', { ownerId: owner.id, name: 'محمود', phone: '01000000003' }),
    );
    assert.equal(thirdDriver.status, 201, JSON.stringify(thirdDriver.body));

    const bad = await api(`/api/owners/${owner.id}`, authed(token, 'PATCH', { maxAdmins: -1 }));
    assert.equal(bad.status, 400);
    assert.equal(bad.body.error.code, 'bad_limit');

    // A driver login is not what the admin limit counts.
    const driverLogin = await api(
      '/api/accounts',
      authed(token, 'POST', {
        role: 'driver',
        ownerId: owner.id,
        driverId: firstDriver.body.driver.id,
        name: 'سيد حسن',
        identifier: '01000000002',
        password: 'driver-pass-1',
      }),
    );
    assert.equal(driverLogin.status, 201, JSON.stringify(driverLogin.body));
    assert.equal(account.username, 'nile.admin');
  });

  it('saves the platform settings and lets every account read them', async () => {
    const token = await superAdmin();
    const { owner } = await addOwner(token, 'شركة النيل للنقل', 'nile.admin');

    const saved = await api(
      '/api/settings',
      authed(token, 'PUT', {
        site_name: 'إدارة السواقين',
        site_phone: '01096318125',
        site_address: 'القاهرة',
        site_logo: '🚚',
      }),
    );
    assert.equal(saved.status, 200, JSON.stringify(saved.body));
    assert.equal(saved.body.settings.site_name, 'إدارة السواقين');
    assert.equal(saved.body.settings.site_logo, '🚚');

    const ownerLogin = await api(
      '/api/auth/login',
      jsonInit('POST', { identifier: 'nile.admin', password: 'owner-pass-1' }),
    );
    const ownerToken = ownerLogin.body.token;
    const read = await api('/api/settings', {
      headers: { authorization: `Bearer ${ownerToken}` },
    });
    assert.equal(read.status, 200);
    assert.equal(read.body.settings.site_name, 'إدارة السواقين');

    const refused = await api('/api/settings', authed(ownerToken, 'PUT', { site_name: 'x' }));
    assert.equal(refused.status, 403);
    assert.equal(owner.company, 'شركة النيل للنقل');
  });

  it('answers 404 for an owner that does not exist', async () => {
    const token = await superAdmin();
    const missing = await api(`/api/owners/own_nope`, authed(token, 'DELETE', { confirm: 'DELETE' }));
    assert.equal(missing.status, 404);
  });

  it('keeps an owner admin out of the administration side', async () => {
    const token = await superAdmin();
    await addOwner(token, 'شركة النيل للنقل', 'nile.admin');
    const ownerLogin = await api(
      '/api/auth/login',
      jsonInit('POST', { identifier: 'nile.admin', password: 'owner-pass-1' }),
    );
    const ownerToken = ownerLogin.body.token;

    const list = await api('/api/owners', { headers: { authorization: `Bearer ${ownerToken}` } });
    assert.equal(list.status, 403);
    const del = await api('/api/owners/own_x', authed(ownerToken, 'DELETE', { confirm: 'DELETE' }));
    assert.equal(del.status, 403);
  });
});
