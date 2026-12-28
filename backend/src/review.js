/**
 * The approval path: the only place a trip or an expense changes state after it
 * was recorded.
 *
 * A driver records a trip or an expense and it waits in `pending_review` /
 * `pending`. Only the owner admin of that tenant can move it, and approving a
 * trip is what earns the driver his commission: the commission row in the
 * append-only ledger is written here, once, and never by the sync route. A
 * rejected trip earns nothing, and an approved trip stays approved — a second
 * approve returns the same row instead of paying the commission twice.
 *
 * The decision is scoped in SQL by owner_id, so an owner can never review a row
 * that belongs to somebody else, and a driver cannot reach this file at all.
 */

import { fail, json, optionalString, readJson } from './http.js';
import { ROLES } from './scope.js';
import { expenseRow, tripRow, writeAudit } from './repos.js';

/** The commission the product ships with when an owner has set no rule: 20%. */
const DEFAULT_PERCENT_BP = 2000;

const DECISIONS = {
  approve: 'approve',
  reject: 'reject',
};

function decisionOf(body) {
  const value = optionalString(body?.decision, 20)?.toLowerCase();
  if (value === 'approve' || value === 'approved') return DECISIONS.approve;
  if (value === 'reject' || value === 'rejected') return DECISIONS.reject;
  return null;
}

/**
 * The commission rule that applies to a trip: a rule for the car wins over a
 * rule for the whole owner, and the newest one wins inside that. No rule means
 * the default percentage.
 */
async function commissionFor(env, trip) {
  const row = await env.DB.prepare(
    `SELECT basis, value_bp, fixed_minor FROM commission_rules
      WHERE owner_id = ?
        AND (vehicle_id IS NULL OR vehicle_id = ?)
        AND effective_from <= ?
        AND (effective_to IS NULL OR effective_to > ?)
      ORDER BY (vehicle_id IS NOT NULL) DESC, effective_from DESC
      LIMIT 1`,
  )
    .bind(trip.owner_id, trip.vehicle_id, trip.start_time, trip.start_time)
    .first();

  const basis = row?.basis ?? 'percent';
  if (basis === 'fixed') return Math.max(0, Math.trunc(row?.fixed_minor ?? 0));
  const bp = row?.value_bp ?? DEFAULT_PERCENT_BP;
  return Math.max(0, Math.round((trip.price_minor * bp) / 10000));
}

/** The one row that says "the driver earned this on that trip". */
async function writeCommission(env, account, trip, amountMinor) {
  if (!trip.driver_id || amountMinor <= 0) return false;
  const now = Date.now();
  // The partial unique index on (trip_id) WHERE type = 'commission' is the real
  // guard: a second approve can never create a second commission row.
  const result = await env.DB.prepare(
    `INSERT OR IGNORE INTO financial_transactions
       (id, owner_id, driver_id, trip_id, type, amount_minor, currency, note,
        status, occurred_at, created_by, created_at)
     VALUES (?, ?, ?, ?, 'commission', ?, ?, ?, 'approved', ?, ?, ?)`,
  )
    .bind(
      `fin_${crypto.randomUUID()}`,
      trip.owner_id,
      trip.driver_id,
      trip.id,
      amountMinor,
      trip.currency ?? 'EGP',
      `عمولة رحلة ${trip.number}`,
      now,
      account.id,
      now,
    )
    .run();
  return (result?.meta?.changes ?? 0) > 0;
}

async function loadTrip(env, account, id) {
  const row = await env.DB.prepare(
    'SELECT * FROM trips WHERE id = ? AND owner_id = ? AND deleted_at IS NULL',
  )
    .bind(id, account.owner_id)
    .first();
  return row ?? null;
}

async function loadExpense(env, account, id) {
  const row = await env.DB.prepare(
    'SELECT * FROM expenses WHERE id = ? AND owner_id = ? AND deleted_at IS NULL',
  )
    .bind(id, account.owner_id)
    .first();
  return row ?? null;
}

function forbidden() {
  return fail(403, 'forbidden', 'Only the owner admin can approve or reject.');
}

/**
 * POST /api/trips/:id/review  { decision: 'approve' | 'reject', reason? }
 *
 * Approving writes the driver's commission for that trip and nothing else.
 * Rejecting leaves the trip in the books as rejected so the owner keeps a
 * record of what he refused; a rejected trip can be approved later, because
 * people do change their mind about a trip.
 */
export async function reviewTrip(env, account, tripId, request) {
  if (account.role !== ROLES.ownerAdmin) return forbidden();

  const body = await readJson(request);
  const decision = decisionOf(body);
  if (!decision) return fail(400, 'bad_decision', 'decision must be approve or reject.');

  const row = await loadTrip(env, account, tripId);
  if (!row) return fail(404, 'not_found', 'No such trip.');

  if (row.status === 'cancelled') {
    return fail(409, 'cancelled_trip', 'A cancelled trip cannot be reviewed.');
  }
  if (decision === DECISIONS.approve && row.status === 'approved') {
    // Idempotent: the same approve twice is the same state, and one commission.
    return json({ trip: tripRow(row), changed: false });
  }
  if (decision === DECISIONS.reject && row.status === 'rejected') {
    return json({ trip: tripRow(row), changed: false });
  }

  const now = Date.now();

  if (decision === DECISIONS.reject) {
    const reason = optionalString(body?.reason, 500);
    await env.DB.prepare(
      `UPDATE trips SET status = 'rejected', commission_minor = NULL, updated_at = ?,
                        version = version + 1
        WHERE id = ? AND owner_id = ?`,
    )
      .bind(now, row.id, row.owner_id)
      .run();
    await writeAudit(env, {
      id: `aud_${crypto.randomUUID()}`,
      ownerId: row.owner_id,
      actorAccountId: account.id,
      action: 'trip.reject',
      entityType: 'trip',
      entityId: row.id,
      detail: { reason, from: row.status },
      occurredAt: now,
    });
    const fresh = await loadTrip(env, account, tripId);
    return json({ trip: tripRow(fresh), changed: true });
  }

  const commissionMinor = await commissionFor(env, row);
  await env.DB.prepare(
    `UPDATE trips SET status = 'approved', commission_minor = ?, updated_at = ?,
                      version = version + 1
      WHERE id = ? AND owner_id = ?`,
  )
    .bind(commissionMinor, now, row.id, row.owner_id)
    .run();
  const paid = await writeCommission(env, account, row, commissionMinor);
  await writeAudit(env, {
    id: `aud_${crypto.randomUUID()}`,
    ownerId: row.owner_id,
    actorAccountId: account.id,
    action: 'trip.approve',
    entityType: 'trip',
    entityId: row.id,
    detail: { commissionMinor, commissionWritten: paid, from: row.status },
    occurredAt: now,
  });

  const fresh = await loadTrip(env, account, tripId);
  return json({ trip: tripRow(fresh), changed: true });
}

/**
 * POST /api/expenses/:id/review  { decision: 'approve' | 'reject', reason? }
 *
 * An approved expense counts against the owner; a rejected one stays visible
 * with the reason the owner gave, so the driver is not left guessing.
 */
export async function reviewExpense(env, account, expenseId, request) {
  if (account.role !== ROLES.ownerAdmin) return forbidden();

  const body = await readJson(request);
  const decision = decisionOf(body);
  if (!decision) return fail(400, 'bad_decision', 'decision must be approve or reject.');

  const row = await loadExpense(env, account, expenseId);
  if (!row) return fail(404, 'not_found', 'No such expense.');

  const next = decision === DECISIONS.approve ? 'approved' : 'rejected';
  if (row.approval_status === next) {
    return json({ expense: expenseRow(row), changed: false });
  }

  const reason = optionalString(body?.reason, 500);
  if (next === 'rejected' && !reason) {
    return fail(400, 'reason_required', 'Say why the expense was rejected.');
  }

  const now = Date.now();
  await env.DB.prepare(
    `UPDATE expenses SET approval_status = ?, rejection_reason = ?, reviewed_by = ?,
                         reviewed_at = ?, updated_at = ?, version = version + 1
      WHERE id = ? AND owner_id = ?`,
  )
    .bind(next, next === 'rejected' ? reason : null, account.id, now, now, row.id, row.owner_id)
    .run();

  await writeAudit(env, {
    id: `aud_${crypto.randomUUID()}`,
    ownerId: row.owner_id,
    actorAccountId: account.id,
    action: `expense.${decision}`,
    entityType: 'expense',
    entityId: row.id,
    detail: { reason: next === 'rejected' ? reason : null, from: row.approval_status },
    occurredAt: now,
  });

  const fresh = await loadExpense(env, account, expenseId);
  return json({ expense: expenseRow(fresh), changed: true });
}
