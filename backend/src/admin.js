/**
 * The administration side, super admin only: who the owners are, exactly how much
 * hangs off one owner before anything is removed, and the guarded delete that
 * takes all of it away.
 *
 * Deleting an owner is not a soft flag. The requirement is that nothing of his is
 * left behind, so the delete walks every table that carries `owner_id` from the
 * leaves up, in one batch (one transaction), and writes a single audit row that
 * says what was removed and how much of it. The audit row itself belongs to no
 * owner, so it survives the owner it describes.
 */

import { fail, json, readJson } from './http.js';
import { writeAudit } from './repos.js';
import { ROLES } from './scope.js';

/** Every table that holds an owner's rows, children before parents. */
const OWNER_TABLES = [
  ['settlementEvents', 'statement_settlement_events'],
  ['settlements', 'statement_settlements'],
  ['transactions', 'financial_transactions'],
  ['driverAccounts', 'driver_financial_accounts'],
  ['attachments', 'attachments'],
  ['expenses', 'expenses'],
  ['tripStops', 'trip_stops'],
  ['trips', 'trips'],
  ['commissionRules', 'commission_rules'],
  ['assignments', 'vehicle_assignments'],
  ['vehicles', 'vehicles'],
  ['drivers', 'drivers'],
  ['accounts', 'accounts'],
  ['syncDevices', 'sync_devices'],
  ['syncClientIds', 'sync_client_ids'],
  ['syncChanges', 'sync_changes'],
];

function superOnly(account) {
  if (account?.role === ROLES.superAdmin) return null;
  return fail(403, 'forbidden', 'Only the super admin can do this.');
}

/** The counts behind a delete confirmation, for one owner. */
export async function ownerFootprint(env, ownerId) {
  const owner = await env.DB.prepare(
    'SELECT id, company, name, phone, email, active, created_at, max_admins, max_drivers FROM owners WHERE id = ?',
  )
    .bind(ownerId)
    .first();
  if (!owner) return null;

  const counts = {};
  for (const [key, table] of OWNER_TABLES) {
    const row = await env.DB.prepare(`SELECT count(*) AS n FROM ${table} WHERE owner_id = ?`)
      .bind(ownerId)
      .first();
    counts[key] = Number(row?.n ?? 0);
  }
  return { owner, counts };
}

/** GET /api/owners — the administration list, with the size of each owner. */
export async function listOwners(env, account) {
  const denied = superOnly(account);
  if (denied) return denied;

  const result = await env.DB.prepare(
    `SELECT o.id, o.company, o.name, o.phone, o.email, o.active, o.created_at,
            o.max_admins, o.max_drivers,
            (SELECT count(*) FROM vehicles v WHERE v.owner_id = o.id) AS vehicles,
            (SELECT count(*) FROM drivers d WHERE d.owner_id = o.id) AS drivers,
            (SELECT count(*) FROM trips t WHERE t.owner_id = o.id) AS trips,
            (SELECT count(*) FROM accounts a WHERE a.owner_id = o.id) AS accounts
       FROM owners o
      ORDER BY o.created_at DESC`,
  ).all();

  const owners = (result.results ?? []).map((row) => ({
    id: row.id,
    company: row.company,
    name: row.name,
    phone: row.phone ?? null,
    email: row.email ?? null,
    active: Number(row.active) === 1,
    createdAt: Number(row.created_at),
    maxAdmins: row.max_admins === null || row.max_admins === undefined ? null : Number(row.max_admins),
    maxDrivers: row.max_drivers === null || row.max_drivers === undefined ? null : Number(row.max_drivers),
    counts: {
      vehicles: Number(row.vehicles ?? 0),
      drivers: Number(row.drivers ?? 0),
      trips: Number(row.trips ?? 0),
      accounts: Number(row.accounts ?? 0),
    },
  }));
  return json({ owners });
}

/** GET /api/owners/:id/footprint — what a delete would remove. */
export async function getOwnerFootprint(env, account, ownerId) {
  const denied = superOnly(account);
  if (denied) return denied;

  const footprint = await ownerFootprint(env, ownerId);
  if (!footprint) return fail(404, 'not_found', 'No such owner.');
  return json({ owner: footprint.owner, counts: footprint.counts });
}

/**
 * DELETE /api/owners/:id — removes the owner and everything under him.
 *
 * The body must carry `confirm` equal to "DELETE" (or the owner id). Without it
 * the call answers 400 with the counts, so a client that skipped the dialog
 * cannot delete a business by accident.
 */
export async function deleteOwner(env, account, ownerId, request) {
  const denied = superOnly(account);
  if (denied) return denied;

  const footprint = await ownerFootprint(env, ownerId);
  if (!footprint) return fail(404, 'not_found', 'No such owner.');

  const body = await readJson(request);
  const confirm = typeof body?.confirm === 'string' ? body.confirm.trim() : '';
  if (confirm !== ownerId && confirm.toUpperCase() !== 'DELETE') {
    return fail(
      400,
      'confirm_required',
      'Send {"confirm":"DELETE"} (or the owner id) to delete this owner and everything under it.',
    );
  }

  const owner = footprint.owner;
  const counts = footprint.counts;
  const statements = [];

  // Sessions and reset links hang off the accounts, so they go first.
  statements.push(
    env.DB.prepare(
      'DELETE FROM sessions WHERE account_id IN (SELECT id FROM accounts WHERE owner_id = ?)',
    ).bind(ownerId),
    env.DB.prepare(
      'DELETE FROM password_resets WHERE account_id IN (SELECT id FROM accounts WHERE owner_id = ?)',
    ).bind(ownerId),
  );
  for (const [, table] of OWNER_TABLES) {
    if (table === 'accounts') continue;
    statements.push(env.DB.prepare(`DELETE FROM ${table} WHERE owner_id = ?`).bind(ownerId));
  }
  statements.push(env.DB.prepare('DELETE FROM accounts WHERE owner_id = ?').bind(ownerId));
  // The owner's own audit trail goes with him; the record of this deletion is
  // written below and belongs to no owner, so it stays.
  statements.push(env.DB.prepare('DELETE FROM audit_logs WHERE owner_id = ?').bind(ownerId));
  statements.push(env.DB.prepare('DELETE FROM owners WHERE id = ?').bind(ownerId));

  await env.DB.batch(statements);

  await writeAudit(env, {
    id: `aud_${crypto.randomUUID()}`,
    ownerId: null,
    actorAccountId: account.id,
    action: 'owner.deleted',
    entityType: 'owner',
    entityId: ownerId,
    detail: { company: owner.company, name: owner.name, counts },
  });

  return json({ deleted: true, owner, counts });
}

/** The platform's own details, edited by the super admin alone. */
const SETTING_KEYS = ['site_name', 'site_logo', 'site_phone', 'site_address', 'site_note'];

async function readSettings(env) {
  const settings = {};
  for (const key of SETTING_KEYS) settings[key] = '';
  try {
    const rows = await env.DB.prepare('SELECT key, value FROM platform_settings').all();
    for (const row of rows.results ?? []) {
      if (SETTING_KEYS.includes(row.key)) settings[row.key] = row.value ?? '';
    }
  } catch {
    // An older database without the table: every setting is simply empty.
  }
  return settings;
}

/** GET /api/settings — every signed-in account may read the site's own details. */
export async function getSettings(env, _account) {
  return json({ settings: await readSettings(env) });
}

/** PUT /api/settings — only the super admin changes them. */
export async function saveSettings(env, account, request) {
  const denied = superOnly(account);
  if (denied) return denied;

  const body = await readJson(request);
  const now = Date.now();
  const statements = [];
  for (const key of SETTING_KEYS) {
    if (!(key in (body ?? {}))) continue;
    const raw = body[key];
    if (raw !== null && typeof raw !== 'string') {
      return fail(400, 'bad_setting', `${key} must be text.`);
    }
    const value = (raw ?? '').trim().slice(0, 300);
    statements.push(
      env.DB.prepare(
        `INSERT INTO platform_settings (key, value, updated_at) VALUES (?, ?, ?)
         ON CONFLICT(key) DO UPDATE SET value = excluded.value, updated_at = excluded.updated_at`,
      ).bind(key, value, now),
    );
  }
  if (statements.length > 0) await env.DB.batch(statements);

  await writeAudit(env, {
    id: `aud_${crypto.randomUUID()}`,
    ownerId: null,
    actorAccountId: account.id,
    action: 'settings.updated',
    entityType: 'platform_settings',
    entityId: 'platform',
    detail: { keys: SETTING_KEYS.filter((key) => key in (body ?? {})) },
  });

  return json({ settings: await readSettings(env) });
}

/** PATCH /api/owners/:id — the two limits, and nothing else. */
export async function updateOwnerLimits(env, account, ownerId, request) {
  const denied = superOnly(account);
  if (denied) return denied;

  const owner = await env.DB.prepare('SELECT id, company, name FROM owners WHERE id = ?')
    .bind(ownerId)
    .first();
  if (!owner) return fail(404, 'not_found', 'No such owner.');

  const body = await readJson(request);
  const parse = (value, label) => {
    if (value === null || value === undefined || value === '') return { value: null };
    const number = Number(value);
    if (!Number.isInteger(number) || number < 0 || number > 1000) {
      return { error: `${label} must be a whole number from 0 to 1000, or empty for no limit.` };
    }
    return { value: number };
  };
  const admins = parse(body?.maxAdmins, 'maxAdmins');
  const drivers = parse(body?.maxDrivers, 'maxDrivers');
  if (admins.error) return fail(400, 'bad_limit', admins.error, { field: 'maxAdmins' });
  if (drivers.error) return fail(400, 'bad_limit', drivers.error, { field: 'maxDrivers' });

  await env.DB.prepare('UPDATE owners SET max_admins = ?, max_drivers = ?, updated_at = ? WHERE id = ?')
    .bind(admins.value, drivers.value, Date.now(), ownerId)
    .run();

  await writeAudit(env, {
    id: `aud_${crypto.randomUUID()}`,
    ownerId,
    actorAccountId: account.id,
    action: 'owner.limits_updated',
    entityType: 'owner',
    entityId: ownerId,
    detail: { maxAdmins: admins.value, maxDrivers: drivers.value },
  });

  return json({
    owner: {
      id: owner.id,
      company: owner.company,
      name: owner.name,
      maxAdmins: admins.value,
      maxDrivers: drivers.value,
    },
  });
}
