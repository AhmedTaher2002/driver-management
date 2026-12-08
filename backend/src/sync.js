/**
 * Sync. The phone's SQLite stays the primary store: a device records a trip or
 * an expense locally, queues it in an outbox, and pushes that outbox when it has
 * a connection. Nothing here is on the path of saving a screen.
 *
 * Push  — `POST /api/sync/push` takes a batch of outbox entries. Each one is
 *         applied once and only once: the (deviceId, clientId) pair is the
 *         idempotency key, and its row in sync_client_ids remembers which server
 *         row the entry became, so a retry after a lost response cannot duplicate
 *         it.
 * Pull  — `GET /api/sync/changes?since=<seq>` returns what changed in the
 *         account's scope after that cursor. `since=0` is the first pull and
 *         returns a snapshot of everything in scope.
 *
 * Two rules this file keeps:
 *   - the tenant is decided by the signed-in account, never by the payload;
 *   - sync captures data, it does not approve it. Approving a trip is what
 *     creates a commission, and that stays out of the sync path.
 */

import { randomHex } from './auth.js';
import { optionalString, toMillis } from './http.js';
import { photosFor } from './attachments.js';
import { expenseRow, tripRow } from './repos.js';
import { ROLES, buildWhere, tenantScope } from './scope.js';

const MAX_ENTRIES = 200;
// About 150 KB of JPEG once base64-decoded. A receipt thumbnail, not a photo.
const MAX_THUMBNAIL_CHARS = 220000;
const MAX_PAGE = 500;
const ENTITIES = new Set(['trip', 'expense']);
const TRIP_SOURCES = new Set(['automatic_gps', 'driver_manual', 'admin_manual']);
const TRIP_STATUSES = new Set(['draft', 'pending_review', 'cancelled']);
const EXPENSE_CATEGORIES = new Set([
  'fuel',
  'road_card',
  'tolls',
  'maintenance',
  'food',
  'accommodation',
  'other',
]);

/** A problem with one entry: rejected on its own, the rest of the batch runs. */
export class EntryError extends Error {}

function requireInt(value, field, { min = 0, max = Number.MAX_SAFE_INTEGER } = {}) {
  const number = toMillis(value);
  if (number === null || number < min || number > max) {
    throw new EntryError(`${field} must be a whole number${min > 0 ? ` of at least ${min}` : ''}.`);
  }
  return number;
}

function optionalInt(value, field) {
  if (value === null || value === undefined || value === '') return null;
  return requireInt(value, field);
}

/**
 * The receipt thumbnail the phone sends inside an expense. Optional: a phone with
 * no picture, or one that still uploads full-size photos to a bucket, sends
 * nothing here.
 */
function optionalThumbnail(value) {
  if (value === null || value === undefined || value === '') return null;
  if (typeof value !== 'string') throw new EntryError('thumbnail must be a base64 string.');
  const text = value.trim();
  if (text.length > MAX_THUMBNAIL_CHARS) {
    throw new EntryError(`thumbnail must be at most ${MAX_THUMBNAIL_CHARS} base64 characters.`);
  }
  if (!/^[A-Za-z0-9+/=]+$/.test(text)) throw new EntryError('thumbnail must be base64.');
  return text;
}

function requireOneOf(value, field, allowed) {
  const text = optionalString(value, 60);
  if (!text || !allowed.has(text)) {
    throw new EntryError(`${field} must be one of: ${[...allowed].join(', ')}.`);
  }
  return text;
}

function tripNumber(now) {
  const date = new Date(now).toISOString().slice(0, 10).replaceAll('-', '');
  return `TRP-${date}-${randomHex(3).toUpperCase()}`;
}

/**
 * The owner and driver an entry belongs to, from the account first. A driver is
 * always himself; an owner admin names a driver in his own fleet; a super admin
 * has to name the owner.
 */
function ownership(account, payload) {
  if (account.role === ROLES.superAdmin) {
    const ownerId = optionalString(payload.ownerId, 60);
    if (!ownerId) throw new EntryError('A super admin push has to name payload.ownerId.');
    return { ownerId, driverId: optionalString(payload.driverId, 60) };
  }
  if (!account.owner_id) throw new EntryError('This account has no tenant.');
  if (account.role === ROLES.driver) {
    const claimed = optionalString(payload.driverId, 60);
    if (claimed && claimed !== account.driver_id) {
      throw new EntryError('A driver can only sync his own rows.');
    }
  }
  return {
    ownerId: account.owner_id,
    driverId:
      account.role === ROLES.driver
        ? account.driver_id
        : optionalString(payload.driverId, 60),
  };
}

async function assertDriverInFleet(env, ownerId, driverId) {
  if (!driverId) return;
  const row = await env.DB.prepare('SELECT id FROM drivers WHERE id = ? AND owner_id = ?')
    .bind(driverId, ownerId)
    .first();
  if (!row) throw new EntryError("That driver is not in this owner's fleet.");
}

async function assertVehicleInFleet(env, ownerId, vehicleId, driverId) {
  const row = await env.DB.prepare(
    'SELECT id, driver_id FROM vehicles WHERE id = ? AND owner_id = ?',
  )
    .bind(vehicleId, ownerId)
    .first();
  if (!row) throw new EntryError("That car is not in this owner's fleet.");
  if (driverId && row.driver_id && row.driver_id !== driverId) {
    throw new EntryError('That car is assigned to another driver.');
  }
}

async function logChange(env, { ownerId, entity, rowId, op, deviceId, now }) {
  await env.DB.prepare(
    `INSERT INTO sync_changes (owner_id, entity, row_id, op, origin_device_id, changed_at)
     VALUES (?, ?, ?, ?, ?, ?)`,
  )
    .bind(ownerId, entity, rowId, op, deviceId ?? null, now)
    .run();
}

export async function registerDevice(env, account, deviceId, label) {
  const now = Date.now();
  await env.DB.prepare(
    `INSERT INTO sync_devices (id, owner_id, account_id, label, first_seen_at, last_seen_at)
     VALUES (?, ?, ?, ?, ?, ?)
     ON CONFLICT (id) DO UPDATE SET
       last_seen_at = excluded.last_seen_at,
       account_id = excluded.account_id,
       label = COALESCE(excluded.label, sync_devices.label)`,
  )
    .bind(deviceId, account.owner_id ?? null, account.id, optionalString(label, 80), now, now)
    .run();
}

async function scopedTrip(env, account, id) {
  const where = buildWhere(tenantScope(account, 'trips'), [{ sql: 'id = ?', params: [id] }]);
  const row = await env.DB.prepare(`SELECT * FROM trips WHERE ${where.sql} AND deleted_at IS NULL`)
    .bind(...where.params)
    .first();
  return row ? tripRow(row) : null;
}

async function scopedExpense(env, account, id) {
  const where = buildWhere(tenantScope(account, 'expenses'), [{ sql: 'id = ?', params: [id] }]);
  const row = await env.DB.prepare(
    `SELECT * FROM expenses WHERE ${where.sql} AND deleted_at IS NULL`,
  )
    .bind(...where.params)
    .first();
  return row ? expenseRow(row) : null;
}

/** Is this row in the account's scope at all, deleted or not? */
async function inScope(env, account, entity, id) {
  const table = entity === 'trip' ? 'trips' : 'expenses';
  const where = buildWhere(tenantScope(account, table), [{ sql: 'id = ?', params: [id] }]);
  const row = await env.DB.prepare(`SELECT id FROM ${table} WHERE ${where.sql}`)
    .bind(...where.params)
    .first();
  return Boolean(row);
}

async function createTrip(env, account, deviceId, payload) {
  const { ownerId, driverId } = ownership(account, payload);
  await assertDriverInFleet(env, ownerId, driverId);

  const vehicleId = optionalString(payload.vehicleId, 60);
  if (!vehicleId) throw new EntryError('A trip needs vehicleId.');
  await assertVehicleInFleet(env, ownerId, vehicleId, driverId);

  const startTime = requireInt(payload.startTime, 'startTime');
  const id = `trp_${randomHex(10)}`;
  const now = Date.now();

  for (let attempt = 0; attempt < 3; attempt += 1) {
    const number = optionalString(payload.number, 60) ?? tripNumber(startTime);
    try {
      await env.DB.prepare(
        `INSERT INTO trips (id, owner_id, vehicle_id, driver_id, number, source,
                            loading_location, unloading_location, start_time, end_time,
                            distance_m, price_minor, currency, status, notes,
                            created_at, updated_at, version)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 1)`,
      )
        .bind(
          id,
          ownerId,
          vehicleId,
          driverId,
          number,
          requireOneOf(payload.source ?? 'driver_manual', 'source', TRIP_SOURCES),
          optionalString(payload.from, 200),
          optionalString(payload.to, 200),
          startTime,
          optionalInt(payload.endTime, 'endTime'),
          optionalInt(payload.distanceM, 'distanceM') ?? 0,
          optionalInt(payload.priceMinor, 'priceMinor') ?? 0,
          optionalString(payload.currency, 8) ?? 'EGP',
          requireOneOf(payload.status ?? 'pending_review', 'status', TRIP_STATUSES),
          optionalString(payload.notes, 1000),
          now,
          now,
        )
        .run();
      await logChange(env, {
        ownerId,
        entity: 'trip',
        rowId: id,
        op: 'upsert',
        deviceId,
        now,
      });
      return { serverId: id, row: await scopedTrip(env, account, id) };
    } catch (error) {
      const duplicateNumber = /UNIQUE constraint failed: trips/i.test(error?.message ?? '');
      if (!duplicateNumber || optionalString(payload.number, 60)) {
        if (duplicateNumber) throw new EntryError('That trip number is already used.');
        throw error;
      }
    }
  }
  throw new EntryError('Could not allocate a trip number, try again.');
}

async function updateTrip(env, account, deviceId, payload, clientUpdatedAt) {
  const id = optionalString(payload.serverId, 60);
  const existing = await scopedTrip(env, account, id);
  if (!existing) throw new EntryError('That trip is not on this account.');
  const now = Date.now();
  if (clientUpdatedAt !== null && clientUpdatedAt < existing.updatedAt) {
    return { serverId: id, status: 'stale', row: existing };
  }

  const next = {
    from: payload.from === undefined ? existing.from : optionalString(payload.from, 200),
    to: payload.to === undefined ? existing.to : optionalString(payload.to, 200),
    priceMinor:
      payload.priceMinor === undefined
        ? existing.priceMinor
        : optionalInt(payload.priceMinor, 'priceMinor'),
    distanceM:
      payload.distanceM === undefined
        ? existing.distanceM
        : optionalInt(payload.distanceM, 'distanceM'),
    status:
      payload.status === undefined
        ? existing.status
        : requireOneOf(payload.status, 'status', TRIP_STATUSES),
    notes: payload.notes === undefined ? undefined : optionalString(payload.notes, 1000),
  };

  await env.DB.prepare(
    `UPDATE trips
        SET loading_location = ?, unloading_location = ?, price_minor = ?, distance_m = ?,
            status = ?, notes = COALESCE(?, notes), updated_at = ?, version = version + 1
      WHERE id = ?`,
  )
    .bind(next.from, next.to, next.priceMinor, next.distanceM, next.status, next.notes ?? null, now, id)
    .run();
  await logChange(env, {
    ownerId: existing.ownerId,
    entity: 'trip',
    rowId: id,
    op: 'upsert',
    deviceId,
    now,
  });
  return { serverId: id, status: 'applied', row: await scopedTrip(env, account, id) };
}

async function createExpense(env, account, deviceId, payload) {
  const { ownerId, driverId } = ownership(account, payload);
  await assertDriverInFleet(env, ownerId, driverId);

  const category = requireOneOf(payload.category, 'category', EXPENSE_CATEGORIES);
  const amountMinor = requireInt(payload.amountMinor, 'amountMinor', { min: 1 });

  const vehicleId = optionalString(payload.vehicleId, 60);
  if (vehicleId) await assertVehicleInFleet(env, ownerId, vehicleId, driverId);

  const tripId = optionalString(payload.tripId, 60);
  if (tripId) {
    const trip = await env.DB.prepare('SELECT id, owner_id, driver_id FROM trips WHERE id = ?')
      .bind(tripId)
      .first();
    if (!trip || trip.owner_id !== ownerId) throw new EntryError('That trip is not in this fleet.');
    if (account.role === ROLES.driver && trip.driver_id !== account.driver_id) {
      throw new EntryError('That trip belongs to another driver.');
    }
  }

  const id = `exp_${randomHex(10)}`;
  const now = Date.now();
  await env.DB.prepare(
    `INSERT INTO expenses (id, owner_id, trip_id, driver_id, vehicle_id, category, amount_minor,
                           currency, description, expense_date, thumbnail_b64, approval_status,
                           created_at, updated_at, version)
     VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'pending', ?, ?, 1)`,
  )
    .bind(
      id,
      ownerId,
      tripId,
      driverId,
      vehicleId,
      category,
      amountMinor,
      optionalString(payload.currency, 8) ?? 'EGP',
      optionalString(payload.description, 500),
      optionalInt(payload.expenseDate, 'expenseDate') ?? now,
      optionalThumbnail(payload.thumbnail),
      now,
      now,
    )
    .run();
  await logChange(env, {
    ownerId,
    entity: 'expense',
    rowId: id,
    op: 'upsert',
    deviceId,
    now,
  });
  return { serverId: id, row: await scopedExpense(env, account, id) };
}

async function deleteRow(env, account, deviceId, entity, payload) {
  const id = optionalString(payload.serverId, 60);
  if (!id) throw new EntryError('A delete needs payload.serverId.');
  const existing = entity === 'trip' ? await scopedTrip(env, account, id) : await scopedExpense(env, account, id);
  if (!existing) throw new EntryError('That row is not on this account.');

  const now = Date.now();
  const table = entity === 'trip' ? 'trips' : 'expenses';
  await env.DB.prepare(`UPDATE ${table} SET deleted_at = ?, updated_at = ? WHERE id = ?`)
    .bind(now, now, id)
    .run();
  await logChange(env, {
    ownerId: existing.ownerId,
    entity,
    rowId: id,
    op: 'delete',
    deviceId,
    now,
  });
  return { serverId: id, status: 'applied', row: null };
}

async function applyEntry(env, account, deviceId, entry) {
  const clientId = optionalString(entry?.clientId, 120);
  if (!clientId) throw new EntryError('clientId is required.');
  const entity = optionalString(entry?.entity, 20);
  if (!entity || !ENTITIES.has(entity)) {
    throw new EntryError('entity must be trip or expense.');
  }
  const op = optionalString(entry?.op, 10) ?? 'upsert';
  if (op !== 'upsert' && op !== 'delete') throw new EntryError('op must be upsert or delete.');

  const seen = await env.DB.prepare(
    'SELECT * FROM sync_client_ids WHERE device_id = ? AND client_id = ?',
  )
    .bind(deviceId, clientId)
    .first();
  if (seen) {
    const row =
      seen.entity === 'trip'
        ? await scopedTrip(env, account, seen.server_id)
        : await scopedExpense(env, account, seen.server_id);
    return {
      clientId,
      entity: seen.entity,
      status: 'duplicate',
      serverId: seen.server_id,
      row,
    };
  }

  const payload = entry?.payload ?? {};
  const clientUpdatedAt = toMillis(entry?.clientUpdatedAt);
  const result =
    op === 'delete'
      ? await deleteRow(env, account, deviceId, entity, payload)
      : entity === 'trip'
        ? optionalString(payload.serverId, 60)
          ? await updateTrip(env, account, deviceId, payload, clientUpdatedAt)
          : await createTrip(env, account, deviceId, payload)
        : await createExpense(env, account, deviceId, payload);

  await env.DB.prepare(
    `INSERT INTO sync_client_ids (device_id, client_id, owner_id, entity, server_id, created_at)
     VALUES (?, ?, ?, ?, ?, ?)`,
  )
    .bind(deviceId, clientId, account.owner_id ?? null, entity, result.serverId, Date.now())
    .run();

  return { clientId, entity, status: 'applied', ...result };
}

export async function pushEntries(env, account, body) {
  const deviceId = optionalString(body?.deviceId, 80);
  if (!deviceId) {
    const error = new Error('deviceId is required.');
    error.status = 400;
    error.code = 'missing_device';
    throw error;
  }
  const entries = Array.isArray(body?.entries) ? body.entries.slice(0, MAX_ENTRIES) : [];
  await registerDevice(env, account, deviceId, body?.deviceLabel);

  const results = [];
  for (const entry of entries) {
    try {
      results.push(await applyEntry(env, account, deviceId, entry));
    } catch (error) {
      if (error instanceof EntryError) {
        results.push({
          clientId: optionalString(entry?.clientId, 120),
          entity: optionalString(entry?.entity, 20),
          status: 'rejected',
          error: error.message,
        });
        continue;
      }
      console.error('sync entry failed', error?.stack ?? error);
      results.push({
        clientId: optionalString(entry?.clientId, 120),
        entity: optionalString(entry?.entity, 20),
        status: 'rejected',
        error: 'The server could not store this entry.',
      });
    }
  }

  await attachPhotos(env, results);
  return { results, cursor: await currentSeq(env, account), serverTime: Date.now() };
}

/** Adds the photo list to every expense row in a set of results or changes. */
async function attachPhotos(env, items) {
  const expenseIds = items
    .filter((item) => item.entity === 'expense' && item.row)
    .map((item) => item.row.id);
  if (!expenseIds.length) return items;
  const photos = await photosFor(env, 'expense', expenseIds);
  for (const item of items) {
    if (item.entity === 'expense' && item.row) {
      item.row = { ...item.row, photos: photos.get(item.row.id) ?? [] };
    }
  }
  return items;
}

async function currentSeq(env, account) {
  const sql = account.owner_id
    ? 'SELECT COALESCE(MAX(seq), 0) AS seq FROM sync_changes WHERE owner_id = ?'
    : 'SELECT COALESCE(MAX(seq), 0) AS seq FROM sync_changes';
  const row = account.owner_id
    ? await env.DB.prepare(sql).bind(account.owner_id).first()
    : await env.DB.prepare(sql).first();
  return Number(row?.seq ?? 0);
}

async function snapshot(env, account) {
  const tripWhere = buildWhere(tenantScope(account, 'trips'), [
    { sql: 'deleted_at IS NULL', params: [] },
  ]);
  const expenseWhere = buildWhere(tenantScope(account, 'expenses'), [
    { sql: 'deleted_at IS NULL', params: [] },
  ]);
  const trips = await env.DB.prepare(
    `SELECT * FROM trips WHERE ${tripWhere.sql} ORDER BY updated_at`,
  )
    .bind(...tripWhere.params)
    .all();
  const expenses = await env.DB.prepare(
    `SELECT * FROM expenses WHERE ${expenseWhere.sql} ORDER BY updated_at`,
  )
    .bind(...expenseWhere.params)
    .all();

  const changes = await attachPhotos(env, [
    ...trips.results.map((row) => ({
      seq: 0,
      entity: 'trip',
      op: 'upsert',
      rowId: row.id,
      row: tripRow(row),
    })),
    ...expenses.results.map((row) => ({
      seq: 0,
      entity: 'expense',
      op: 'upsert',
      rowId: row.id,
      row: expenseRow(row),
    })),
  ]);

  return {
    cursor: await currentSeq(env, account),
    serverTime: Date.now(),
    snapshot: true,
    changes,
    hasMore: false,
  };
}

export async function pullChanges(env, account, { since, limit } = {}) {
  const sinceSeq = Number.isFinite(since) && since > 0 ? Math.trunc(since) : 0;
  if (sinceSeq === 0) return snapshot(env, account);

  const pageSize = Math.min(Math.max(Number(limit) || 200, 1), MAX_PAGE);
  const params = [sinceSeq];
  let sql = 'SELECT * FROM sync_changes WHERE seq > ?';
  if (account.owner_id) {
    sql += ' AND owner_id = ?';
    params.push(account.owner_id);
  }
  sql += ' ORDER BY seq LIMIT ?';
  params.push(pageSize);

  const { results } = await env.DB.prepare(sql).bind(...params).all();

  const changes = [];
  for (const change of results) {
    if (!(await inScope(env, account, change.entity, change.row_id))) continue;
    const row =
      change.op === 'delete'
        ? null
        : change.entity === 'trip'
          ? await scopedTrip(env, account, change.row_id)
          : await scopedExpense(env, account, change.row_id);
    changes.push({
      seq: change.seq,
      entity: change.entity,
      op: change.op,
      rowId: change.row_id,
      row,
      changedAt: change.changed_at,
    });
  }

  await attachPhotos(env, changes);

  return {
    cursor: results.length ? results[results.length - 1].seq : sinceSeq,
    serverTime: Date.now(),
    snapshot: false,
    changes,
    hasMore: results.length === pageSize,
  };
}
