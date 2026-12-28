import assert from 'node:assert/strict';
import { beforeEach, describe, it } from 'node:test';

import worker from '../src/index.js';
import { createD1 } from './helpers/d1.mjs';
import { applyMigrations } from './helpers/migrate.mjs';
import { PASSWORD, authed, ids, login, seedTwoTenants } from './helpers/fixtures.mjs';

/**
 * The approval path. A trip or an expense waits in pending until the owner
 * admin of that tenant moves it: approving a trip is what earns the driver's
 * commission, and nothing else in the API is allowed to approve anything.
 *
 * Every case below is about who may decide, and what the money does afterwards.
 */

let env;

function freshEnv() {
  const d1 = createD1();
  applyMigrations(d1);
  env = { DB: d1, PBKDF2_ITERATIONS: '2000', SESSION_TTL_HOURS: '720', SETUP_TOKEN: 's' };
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

function post(token, body) {
  return {
    method: 'POST',
    headers: { 'content-type': 'application/json', authorization: `Bearer ${token}` },
    body: JSON.stringify(body),
  };
}

async function commissionRows(tripId) {
  const { results } = await env.DB.prepare(
    "SELECT * FROM financial_transactions WHERE trip_id = ? AND type = 'commission'",
  )
    .bind(tripId)
    .all();
  return results;
}

beforeEach(async () => {
  freshEnv();
  await seedTwoTenants(env);
});

describe('reviewing a trip', () => {
  it('an owner approves his pending trip and the driver earns 20%', async () => {
    const token = await login(api, 'a@nile.test');

    const before = await commissionRows(ids.tripA2);
    assert.equal(before.length, 0, 'a pending trip has earned nothing yet');

    const result = await api(`/api/trips/${ids.tripA2}/review`, post(token, { decision: 'approve' }));

    assert.equal(result.status, 200, JSON.stringify(result.body));
    assert.equal(result.body.changed, true);
    assert.equal(result.body.trip.status, 'approved');
    assert.equal(result.body.trip.commissionMinor, 24000, '20% of 120000');

    const after = await commissionRows(ids.tripA2);
    assert.equal(after.length, 1);
    assert.equal(after[0].amount_minor, 24000);
    assert.equal(after[0].status, 'approved');
    assert.equal(after[0].driver_id, ids.driverA2);
  });

  it('the statement shows the commission only after the approval', async () => {
    const token = await login(api, 'a@nile.test');

    const pending = await api(`/api/drivers/${ids.driverA2}/ledger`, authed(token));
    assert.equal(pending.status, 200);
    assert.equal(pending.body.totals.commission, 0);

    await api(`/api/trips/${ids.tripA2}/review`, post(token, { decision: 'approve' }));

    const approved = await api(`/api/drivers/${ids.driverA2}/ledger`, authed(token));
    assert.equal(approved.body.totals.commission, 24000);
    assert.equal(approved.body.totals.net, 24000);
  });

  it('approving twice pays the commission once', async () => {
    const token = await login(api, 'a@nile.test');

    const first = await api(`/api/trips/${ids.tripA2}/review`, post(token, { decision: 'approve' }));
    const second = await api(`/api/trips/${ids.tripA2}/review`, post(token, { decision: 'approve' }));

    assert.equal(first.status, 200);
    assert.equal(second.status, 200);
    assert.equal(second.body.changed, false, 'the second approve is a no-op');
    assert.equal((await commissionRows(ids.tripA2)).length, 1);
  });

  it('a rejected trip earns nothing and can still be approved afterwards', async () => {
    const token = await login(api, 'a@nile.test');

    const rejected = await api(`/api/trips/${ids.tripA2}/review`, post(token, {
      decision: 'reject',
      reason: 'العداد مش مطابق',
    }));
    assert.equal(rejected.status, 200);
    assert.equal(rejected.body.trip.status, 'rejected');
    assert.equal(rejected.body.trip.commissionMinor, null);
    assert.equal((await commissionRows(ids.tripA2)).length, 0);

    const approved = await api(`/api/trips/${ids.tripA2}/review`, post(token, { decision: 'approve' }));
    assert.equal(approved.body.trip.status, 'approved');
    assert.equal((await commissionRows(ids.tripA2)).length, 1);
  });

  it('an owner cannot review another owner\'s trip', async () => {
    const token = await login(api, 'b@delta.test');
    const result = await api(`/api/trips/${ids.tripA2}/review`, post(token, { decision: 'approve' }));

    assert.equal(result.status, 404);
    assert.equal(result.body.error.code, 'not_found');
    assert.equal((await commissionRows(ids.tripA2)).length, 0);
  });

  it('a driver cannot approve his own trip', async () => {
    const token = await login(api, '01000000001');
    const result = await api(`/api/trips/${ids.tripA2}/review`, post(token, { decision: 'approve' }));

    assert.equal(result.status, 403);
    assert.equal(result.body.error.code, 'forbidden');
    assert.equal((await commissionRows(ids.tripA2)).length, 0);
  });

  it('the super admin cannot touch an owner\'s operations', async () => {
    const token = await login(api, 'root@fleet.test');
    const result = await api(`/api/trips/${ids.tripA2}/review`, post(token, { decision: 'approve' }));

    assert.equal(result.status, 403);
  });

  it('a decision that is not approve or reject is refused', async () => {
    const token = await login(api, 'a@nile.test');
    const result = await api(`/api/trips/${ids.tripA2}/review`, post(token, { decision: 'maybe' }));

    assert.equal(result.status, 400);
    assert.equal(result.body.error.code, 'bad_decision');
  });

  it('a cancelled trip cannot be approved', async () => {
    await env.DB.prepare("UPDATE trips SET status = 'cancelled' WHERE id = ?").bind(ids.tripA2).run();
    const token = await login(api, 'a@nile.test');
    const result = await api(`/api/trips/${ids.tripA2}/review`, post(token, { decision: 'approve' }));

    assert.equal(result.status, 409);
    assert.equal((await commissionRows(ids.tripA2)).length, 0);
  });
});

describe('reviewing an expense', () => {
  async function pendingExpense(id = 'exp_a2') {
    await env.DB.prepare(
      `INSERT INTO expenses (id, owner_id, trip_id, driver_id, vehicle_id, category,
                             amount_minor, description, expense_date, approval_status,
                             created_at, updated_at)
       VALUES (?, 'own_a', 'trp_a2', 'drv_a2', 'veh_a2', 'fuel', 80000, 'تعبئة', ?, 'pending', ?, ?)`,
    )
      .bind(id, Date.now(), Date.now(), Date.now())
      .run();
    return id;
  }

  it('the owner approves a pending expense and it is stamped with who did it', async () => {
    const id = await pendingExpense();
    const token = await login(api, 'a@nile.test');

    const result = await api(`/api/expenses/${id}/review`, post(token, { decision: 'approve' }));

    assert.equal(result.status, 200, JSON.stringify(result.body));
    assert.equal(result.body.expense.approvalStatus, 'approved');
    assert.equal(result.body.expense.reviewedBy, 'acc_owner_a');
    assert.ok(result.body.expense.reviewedAt > 0);
  });

  it('a rejection needs a reason, and keeps it on the row', async () => {
    const id = await pendingExpense();
    const token = await login(api, 'a@nile.test');

    const bare = await api(`/api/expenses/${id}/review`, post(token, { decision: 'reject' }));
    assert.equal(bare.status, 400);
    assert.equal(bare.body.error.code, 'reason_required');

    const withReason = await api(`/api/expenses/${id}/review`, post(token, {
      decision: 'reject',
      reason: 'الإيصال مش واضح',
    }));
    assert.equal(withReason.status, 200);
    assert.equal(withReason.body.expense.approvalStatus, 'rejected');
    assert.equal(withReason.body.expense.rejectionReason, 'الإيصال مش واضح');
  });

  it('a driver cannot approve an expense, not even his own', async () => {
    const id = await pendingExpense();
    const token = await login(api, '01000000001');
    const result = await api(`/api/expenses/${id}/review`, post(token, { decision: 'approve' }));

    assert.equal(result.status, 403);
  });

  it('an owner cannot approve another owner\'s expense', async () => {
    const id = await pendingExpense();
    const token = await login(api, 'b@delta.test');
    const result = await api(`/api/expenses/${id}/review`, post(token, { decision: 'approve' }));

    assert.equal(result.status, 404);
  });
});
