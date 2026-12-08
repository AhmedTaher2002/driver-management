/**
 * First-run setup, and the super admin's provisioning endpoints.
 *
 * A fresh deployment has no accounts, so there is nobody to sign in as and
 * nothing to sync into. `POST /api/setup` creates the first super admin exactly
 * once: it works only while the accounts table is empty, and only with the
 * SETUP_TOKEN secret set on the Worker (never in the repository). The insert is a
 * single statement guarded by NOT EXISTS, so two racing requests cannot both
 * create an account, and a second call after the first has nothing to insert.
 *
 * Everything else here is super-admin only and creates real records: an owner, a
 * car, a driver, and the login that belongs to an owner or a driver. There is no
 * demo data and no default password anywhere in this file.
 */

import {
  EMAIL_PATTERN,
  USERNAME_PATTERN,
  clampIterations,
  normalizeIdentifier,
  normalizeUsername,
  passwordRecord,
} from './auth.js';
import { fail, json, optionalString, readJson } from './http.js';
import { writeAudit } from './repos.js';
import { ROLES } from './scope.js';

/** Same rule as the app's first-run screen. */
const MIN_PASSWORD = 6;

/** The setup page asks for a longer one: it is typed by hand on a phone. */
export const PAGE_MIN_PASSWORD = 8;

const encoder = new TextEncoder();

export function sameSecret(given, expected) {
  const left = encoder.encode(given ?? '');
  const right = encoder.encode(expected ?? '');
  if (left.length !== right.length) return false;
  let difference = 0;
  for (let index = 0; index < left.length; index += 1) {
    difference |= left[index] ^ right[index];
  }
  return difference === 0;
}

export function iterations(env) {
  return clampIterations(env?.PBKDF2_ITERATIONS);
}

function isUniqueViolation(error) {
  return /UNIQUE constraint failed/i.test(String(error?.message ?? ''));
}

/** POST /api/setup — creates the first super admin, once. */
export async function handleSetup(env, request) {
  const configured = typeof env.SETUP_TOKEN === 'string' ? env.SETUP_TOKEN.trim() : '';
  if (!configured) {
    return fail(
      503,
      'setup_disabled',
      'Setup is switched off on this deployment. Set the SETUP_TOKEN secret to enable it.',
    );
  }
  const given = request.headers.get('x-setup-token') ?? '';
  if (!sameSecret(given, configured)) {
    return fail(403, 'setup_forbidden', 'Wrong setup token.');
  }

  const body = await readJson(request);
  const created = await createFirstSuperAdmin(env, {
    name: body?.name,
    username: body?.username,
    email: body?.email,
    phone: body?.phone,
    identifier: body?.identifier,
    password: body?.password,
  });
  if (created.error) {
    return fail(
      created.error.status,
      created.error.code,
      created.error.message,
      created.error.field ? { field: created.error.field } : null,
    );
  }
  return json({ account: created.account }, 201);
}

/** True once the first super admin exists, now or ever. */
export async function isSetupClosed(env) {
  try {
    const marked = await env.DB.prepare('SELECT 1 AS done FROM setup_state LIMIT 1').first();
    if (marked) return true;
  } catch {
    // An older database without the marker table still has the accounts check.
  }
  const account = await env.DB.prepare('SELECT 1 AS present FROM accounts LIMIT 1').first();
  return Boolean(account);
}

/**
 * Creates the first super admin. Both doors use it - the JSON endpoint and the
 * setup page - so there is one guarded insert and one set of rules.
 * Returns `{ account }` or `{ error: { status, code, message, field } }`.
 */
export async function createFirstSuperAdmin(
  env,
  { name, username, email, phone, identifier, password },
  { minPassword = MIN_PASSWORD } = {},
) {
  const cleanName = optionalString(name, 120);
  const cleanUsername = normalizeUsername(username);
  // The email is the second identifier, and it is required for the first super
  // admin so there is always one way in that is not a phone number.
  const cleanEmail = (optionalString(email, 160) ?? optionalString(
    typeof identifier === 'string' && identifier.includes('@') ? identifier : null,
    160,
  ) ?? '').toLowerCase();
  const rawPhone = optionalString(phone, 40);
  const cleanPhone = rawPhone ? normalizeIdentifier(rawPhone) : null;
  const secret = typeof password === 'string' ? password : '';

  if (!cleanName) {
    return { error: { status: 400, code: 'missing_fields', message: 'A name is required.', field: 'name' } };
  }
  if (!cleanUsername) {
    return { error: { status: 400, code: 'missing_fields', message: 'A username is required.', field: 'username' } };
  }
  if (!USERNAME_PATTERN.test(cleanUsername)) {
    return {
      error: {
        status: 400,
        code: 'bad_username',
        message: 'The username must be 3 to 40 characters: letters, digits, dot or underscore.',
        field: 'username',
      },
    };
  }
  if (!cleanEmail) {
    return { error: { status: 400, code: 'missing_fields', message: 'An email is required.', field: 'email' } };
  }
  if (!EMAIL_PATTERN.test(cleanEmail)) {
    return { error: { status: 400, code: 'bad_email', message: 'That email does not look right.', field: 'email' } };
  }
  if (secret.length < minPassword) {
    return {
      error: {
        status: 400,
        code: 'password_too_short',
        message: `The password must be at least ${minPassword} characters.`,
        field: 'password',
      },
    };
  }
  if (await isSetupClosed(env)) {
    return {
      error: {
        status: 409,
        code: 'already_set_up',
        message: 'This deployment already has an account. Setup cannot run a second time.',
      },
    };
  }

  const takenUsername = await env.DB.prepare('SELECT 1 AS taken FROM accounts WHERE username = ?1')
    .bind(cleanUsername)
    .first();
  if (takenUsername) {
    return {
      error: {
        status: 409,
        code: 'duplicate_username',
        message: 'That username is already taken.',
        field: 'username',
      },
    };
  }
  const takenEmail = await env.DB.prepare('SELECT 1 AS taken FROM accounts WHERE email = ?1')
    .bind(cleanEmail)
    .first();
  if (takenEmail) {
    return {
      error: {
        status: 409,
        code: 'duplicate_email',
        message: 'That email already has an account.',
        field: 'email',
      },
    };
  }

  const now = Date.now();
  const record = await passwordRecord(secret, iterations(env));
  const id = `acc_${crypto.randomUUID()}`;

  try {
    const result = await env.DB.prepare(
      `INSERT INTO accounts (id, username, email, phone, name, role, owner_id, driver_id,
                             password_hash, password_salt, password_iterations,
                             active, created_at, updated_at)
       SELECT ?1, ?2, ?3, ?4, ?5, 'super_admin', NULL, NULL, ?6, ?7, ?8, 1, ?9, ?9
        WHERE NOT EXISTS (SELECT 1 FROM accounts)`,
    )
      .bind(
        id,
        cleanUsername,
        cleanEmail,
        cleanPhone,
        cleanName,
        record.hash,
        record.salt,
        record.iterations,
        now,
      )
      .run();

    if ((result?.meta?.changes ?? 0) === 0) {
      return {
        error: {
          status: 409,
          code: 'already_set_up',
          message: 'This deployment already has an account. Setup cannot run a second time.',
        },
      };
    }
  } catch (error) {
    // A racing request took the username or the email between the check and the
    // insert: the unique index is the real guard, so answer with its reason.
    const text = String(error?.message ?? '');
    if (/UNIQUE constraint failed: accounts.username/i.test(text)) {
      return {
        error: { status: 409, code: 'duplicate_username', message: 'That username is already taken.', field: 'username' },
      };
    }
    if (/UNIQUE constraint failed: accounts.email/i.test(text)) {
      return {
        error: { status: 409, code: 'duplicate_email', message: 'That email already has an account.', field: 'email' },
      };
    }
    if (/UNIQUE constraint failed: accounts.phone/i.test(text)) {
      return {
        error: { status: 409, code: 'duplicate_phone', message: 'That phone already has an account.', field: 'phone' },
      };
    }
    throw error;
  }

  // The marker is written after the account: from here on setup is closed even
  // if the accounts table is emptied later.
  await env.DB.prepare(
    'INSERT OR IGNORE INTO setup_state (id, completed_at) VALUES (?, ?)',
  )
    .bind('super_admin', now)
    .run();

  await writeAudit(env, {
    id: `aud_${crypto.randomUUID()}`,
    ownerId: null,
    actorAccountId: id,
    action: 'setup.super_admin_created',
    entityType: 'account',
    entityId: id,
  });

  return {
    account: {
      id,
      name: cleanName,
      username: cleanUsername,
      email: cleanEmail,
      phone: cleanPhone,
      role: ROLES.superAdmin,
    },
  };
}

function superAdminOnly(account) {
  if (account?.role === ROLES.superAdmin) return null;
  return fail(403, 'forbidden', 'Only the super admin can do this.');
}

/**
 * Provisioning inside a tenant: the super admin may provision any owner, an
 * owner admin only his own tenant, a driver nothing at all. A supplied ownerId
 * never widens this: an owner admin's own owner_id is the one that counts.
 */
function provisioningDenied(account, ownerId) {
  if (account?.role === ROLES.superAdmin) return null;
  if (account?.role === ROLES.ownerAdmin && ownerId && account.owner_id === ownerId) return null;
  return fail(403, 'forbidden', 'This account can only manage its own tenant.');
}

/** POST /api/owners — a real owner (the person whose cars these are). */
export async function createOwner(env, account, request) {
  const denied = superAdminOnly(account);
  if (denied) return denied;

  const body = await readJson(request);
  const company = optionalString(body?.company, 160);
  const name = optionalString(body?.name, 120);
  if (!company || !name) {
    return fail(400, 'missing_fields', 'A company name and a contact name are required.');
  }
  const id = `own_${crypto.randomUUID()}`;
  const now = Date.now();
  const phone = optionalString(body?.phone, 40);
  const email = optionalString(body?.email, 160)?.toLowerCase() ?? null;

  // The owner can arrive with his own login in the same call: a business nobody
  // can sign in to has not really been added.
  const adminInput = body?.admin && typeof body.admin === 'object' ? body.admin : null;
  let plan = null;
  if (adminInput) {
    const adminName = optionalString(adminInput.name, 120) ?? name;
    const adminUsername = normalizeUsername(adminInput.username);
    const adminEmail = optionalString(adminInput.email, 160)?.toLowerCase() ?? null;
    const adminPhoneRaw = optionalString(adminInput.phone, 40);
    const adminPassword = typeof adminInput.password === 'string' ? adminInput.password : '';

    if (!adminUsername && !adminEmail && !adminPhoneRaw) {
      return fail(400, 'missing_fields', 'The owner login needs a username, an email or a phone.', {
        field: 'username',
      });
    }
    if (adminUsername && !USERNAME_PATTERN.test(adminUsername)) {
      return fail(
        400,
        'bad_username',
        'The username must be 3 to 40 characters: letters, digits, dot or underscore.',
        { field: 'username' },
      );
    }
    if (adminEmail && !EMAIL_PATTERN.test(adminEmail)) {
      return fail(400, 'bad_email', 'That email does not look right.', { field: 'email' });
    }
    if (adminPassword.length < MIN_PASSWORD) {
      return fail(400, 'password_too_short', `The password must be at least ${MIN_PASSWORD} characters.`);
    }
    plan = {
      id: `acc_${crypto.randomUUID()}`,
      name: adminName,
      username: adminUsername || null,
      email: adminEmail,
      phone: adminPhoneRaw ? normalizeIdentifier(adminPhoneRaw) : null,
      record: await passwordRecord(adminPassword, iterations(env)),
    };
  }

  // The super admin can set the two limits on the way in; empty means no limit.
  const limit = (value, label) => {
    if (value === null || value === undefined || value === '') return { value: null };
    const number = Number(value);
    if (!Number.isInteger(number) || number < 0 || number > 1000) {
      return { error: `${label} must be a whole number from 0 to 1000, or empty for no limit.` };
    }
    return { value: number };
  };
  const maxAdmins = limit(body?.maxAdmins, 'maxAdmins');
  const maxDrivers = limit(body?.maxDrivers, 'maxDrivers');
  if (maxAdmins.error) return fail(400, 'bad_limit', maxAdmins.error, { field: 'maxAdmins' });
  if (maxDrivers.error) return fail(400, 'bad_limit', maxDrivers.error, { field: 'maxDrivers' });

  const ownerStatement = env.DB.prepare(
    `INSERT INTO owners (id, company, name, phone, email, max_admins, max_drivers, active, created_at, updated_at)
     VALUES (?, ?, ?, ?, ?, ?, ?, 1, ?, ?)`,
  ).bind(id, company, name, phone, email, maxAdmins.value, maxDrivers.value, now, now);

  try {
    if (plan) {
      await env.DB.batch([
        ownerStatement,
        env.DB.prepare(
          `INSERT INTO accounts (id, username, email, phone, name, role, owner_id, driver_id,
                                 password_hash, password_salt, password_iterations,
                                 active, created_at, updated_at)
           VALUES (?, ?, ?, ?, ?, 'owner_admin', ?, NULL, ?, ?, ?, 1, ?, ?)`,
        ).bind(
          plan.id,
          plan.username,
          plan.email,
          plan.phone,
          plan.name,
          id,
          plan.record.hash,
          plan.record.salt,
          plan.record.iterations,
          now,
          now,
        ),
      ]);
    } else {
      await ownerStatement.run();
    }
  } catch (error) {
    const text = String(error?.message ?? '');
    if (/UNIQUE constraint failed: accounts.username/i.test(text)) {
      return fail(409, 'duplicate_username', 'That username is already taken.', { field: 'username' });
    }
    if (/UNIQUE constraint failed: accounts.email/i.test(text)) {
      return fail(409, 'duplicate_email', 'That email already has an account.', { field: 'email' });
    }
    if (/UNIQUE constraint failed: accounts.phone/i.test(text)) {
      return fail(409, 'duplicate_phone', 'That phone already has an account.', { field: 'phone' });
    }
    if (isUniqueViolation(error)) return fail(409, 'duplicate', 'That owner already exists.');
    throw error;
  }

  await writeAudit(env, {
    id: `aud_${crypto.randomUUID()}`,
    ownerId: id,
    actorAccountId: account.id,
    action: 'owner.created',
    entityType: 'owner',
    entityId: id,
    detail: plan ? { login: plan.id } : null,
  });

  return json(
    {
      owner: {
        id,
        company,
        name,
        phone: phone ?? null,
        email,
        maxAdmins: maxAdmins.value,
        maxDrivers: maxDrivers.value,
      },
      account: plan
        ? {
            id: plan.id,
            name: plan.name,
            username: plan.username,
            email: plan.email,
            phone: plan.phone,
            role: ROLES.ownerAdmin,
          }
        : null,
    },
    201,
  );
}

async function ownerExists(env, ownerId) {
  const row = await env.DB.prepare('SELECT id FROM owners WHERE id = ?').bind(ownerId).first();
  return Boolean(row);
}

/** POST /api/drivers — a driver row under an owner. */
/**
 * The super admin's per-owner limits, enforced here and not only in a screen.
 * A missing column (an older database) or a NULL limit means no limit.
 */
async function ownerLimitDenied(env, ownerId, kind) {
  let owner = null;
  try {
    owner = await env.DB.prepare('SELECT max_admins, max_drivers FROM owners WHERE id = ?')
      .bind(ownerId)
      .first();
  } catch {
    return null;
  }
  if (!owner) return null;

  if (kind === 'admins') {
    const limit = owner.max_admins;
    if (limit === null || limit === undefined) return null;
    const row = await env.DB.prepare(
      "SELECT count(*) AS n FROM accounts WHERE owner_id = ? AND role = 'owner_admin' AND active = 1",
    )
      .bind(ownerId)
      .first();
    if (Number(row?.n ?? 0) >= Number(limit)) {
      return fail(
        409,
        'limit_reached',
        `This owner is limited to ${limit} admin account(s). Raise the limit first.`,
        { field: 'role', limit: Number(limit) },
      );
    }
    return null;
  }

  const limit = owner.max_drivers;
  if (limit === null || limit === undefined) return null;
  const row = await env.DB.prepare(
    'SELECT count(*) AS n FROM drivers WHERE owner_id = ? AND active = 1',
  )
    .bind(ownerId)
    .first();
  if (Number(row?.n ?? 0) >= Number(limit)) {
    return fail(
      409,
      'limit_reached',
      `This owner is limited to ${limit} driver(s). Raise the limit first.`,
      { field: 'ownerId', limit: Number(limit) },
    );
  }
  return null;
}

export async function createDriver(env, account, request) {
  const body = await readJson(request);
  const requestedOwner = optionalString(body?.ownerId, 60);
  const ownerId =
    account?.role === ROLES.ownerAdmin ? (requestedOwner ?? account.owner_id) : requestedOwner;
  const name = optionalString(body?.name, 120);
  const denied = provisioningDenied(account, ownerId);
  if (denied) return denied;
  if (!ownerId || !name) {
    return fail(400, 'missing_fields', 'ownerId and name are required.');
  }
  if (!(await ownerExists(env, ownerId))) {
    return fail(404, 'not_found', 'No such owner.');
  }
  const overLimit = await ownerLimitDenied(env, ownerId, 'drivers');
  if (overLimit) return overLimit;

  const id = `drv_${crypto.randomUUID()}`;
  const now = Date.now();
  await env.DB.prepare(
    `INSERT INTO drivers (id, owner_id, name, phone, licence, active, created_at, updated_at)
     VALUES (?, ?, ?, ?, ?, 1, ?, ?)`,
  )
    .bind(id, ownerId, name, optionalString(body?.phone, 40), optionalString(body?.licence, 60), now, now)
    .run();

  await writeAudit(env, {
    id: `aud_${crypto.randomUUID()}`,
    ownerId,
    actorAccountId: account.id,
    action: 'driver.created',
    entityType: 'driver',
    entityId: id,
  });
  return json({ driver: { id, ownerId, name } }, 201);
}

/** POST /api/vehicles — a car under an owner, optionally assigned to a driver. */
export async function createVehicle(env, account, request) {
  const body = await readJson(request);
  const requestedOwner = optionalString(body?.ownerId, 60);
  const ownerId =
    account?.role === ROLES.ownerAdmin ? (requestedOwner ?? account.owner_id) : requestedOwner;
  const plate = optionalString(body?.plate, 40);
  const name = optionalString(body?.name, 120);
  const driverId = optionalString(body?.driverId, 60);
  const denied = provisioningDenied(account, ownerId);
  if (denied) return denied;
  if (!ownerId || !plate || !name) {
    return fail(400, 'missing_fields', 'ownerId, plate and name are required.');
  }
  if (!(await ownerExists(env, ownerId))) {
    return fail(404, 'not_found', 'No such owner.');
  }
  if (driverId) {
    const driver = await env.DB.prepare('SELECT id, owner_id FROM drivers WHERE id = ?')
      .bind(driverId)
      .first();
    if (!driver || driver.owner_id !== ownerId) {
      return fail(400, 'bad_driver', 'That driver does not belong to this owner.');
    }
  }

  const id = `veh_${crypto.randomUUID()}`;
  const now = Date.now();
  try {
    await env.DB.prepare(
      `INSERT INTO vehicles (id, owner_id, plate, name, brand, model, driver_id, active, created_at, updated_at)
       VALUES (?, ?, ?, ?, ?, ?, ?, 1, ?, ?)`,
    )
      .bind(
        id,
        ownerId,
        plate,
        name,
        optionalString(body?.brand, 60),
        optionalString(body?.model, 60),
        driverId,
        now,
        now,
      )
      .run();
  } catch (error) {
    if (isUniqueViolation(error)) {
      return fail(409, 'duplicate_plate', 'This owner already has a car with that plate.');
    }
    throw error;
  }

  await writeAudit(env, {
    id: `aud_${crypto.randomUUID()}`,
    ownerId,
    actorAccountId: account.id,
    action: 'vehicle.created',
    entityType: 'vehicle',
    entityId: id,
  });
  return json({ vehicle: { id, ownerId, plate, name, driverId } }, 201);
}

/** POST /api/accounts — the login an owner or a driver signs in with. */
export async function createAccount(env, account, request) {
  const body = await readJson(request);
  const role = optionalString(body?.role, 40);
  const requestedOwner = optionalString(body?.ownerId, 60);
  const ownerId =
    account?.role === ROLES.ownerAdmin ? (requestedOwner ?? account.owner_id) : requestedOwner;
  const denied = provisioningDenied(account, ownerId);
  if (denied) return denied;
  const driverId = optionalString(body?.driverId, 60);
  const name = optionalString(body?.name, 120);
  const identifier = normalizeIdentifier(body?.identifier);
  const username = normalizeUsername(body?.username);
  const password = typeof body?.password === 'string' ? body.password : '';

  if (role !== ROLES.ownerAdmin && role !== ROLES.driver) {
    return fail(400, 'bad_role', 'role must be owner_admin or driver.');
  }
  if (!ownerId || !name || !identifier) {
    return fail(400, 'missing_fields', 'ownerId, name and an email or phone are required.');
  }
  if (password.length < MIN_PASSWORD) {
    return fail(400, 'password_too_short', `The password must be at least ${MIN_PASSWORD} characters.`);
  }
  if (username && !USERNAME_PATTERN.test(username)) {
    return fail(400, 'bad_username', 'The username must be 3 to 40 characters: letters, digits, dot or underscore.');
  }
  if (role === ROLES.driver && !driverId) {
    return fail(400, 'missing_fields', 'A driver account needs its driverId.');
  }
  if (role === ROLES.ownerAdmin) {
    const overLimit = await ownerLimitDenied(env, ownerId, 'admins');
    if (overLimit) return overLimit;
  }
  if (!(await ownerExists(env, ownerId))) {
    return fail(404, 'not_found', 'No such owner.');
  }
  if (role === ROLES.driver) {
    const driver = await env.DB.prepare('SELECT id, owner_id FROM drivers WHERE id = ?')
      .bind(driverId)
      .first();
    if (!driver || driver.owner_id !== ownerId) {
      return fail(400, 'bad_driver', 'That driver does not belong to this owner.');
    }
  }

  const isEmail = identifier.includes('@');
  const id = `acc_${crypto.randomUUID()}`;
  const now = Date.now();
  const record = await passwordRecord(password, iterations(env));
  try {
    await env.DB.prepare(
      `INSERT INTO accounts (id, username, email, phone, name, role, owner_id, driver_id,
                             password_hash, password_salt, password_iterations,
                             active, created_at, updated_at)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 1, ?, ?)`,
    )
      .bind(
        id,
        username || null,
        isEmail ? identifier : null,
        isEmail ? null : identifier,
        name,
        role,
        ownerId,
        role === ROLES.driver ? driverId : null,
        record.hash,
        record.salt,
        record.iterations,
        now,
        now,
      )
      .run();
  } catch (error) {
    const text = String(error?.message ?? '');
    if (/UNIQUE constraint failed: accounts.username/i.test(text)) {
      return fail(409, 'duplicate_username', 'That username is already taken.', { field: 'username' });
    }
    if (/UNIQUE constraint failed: accounts.email/i.test(text)) {
      return fail(409, 'duplicate_email', 'That email already has an account.', { field: 'email' });
    }
    if (/UNIQUE constraint failed: accounts.phone/i.test(text)) {
      return fail(409, 'duplicate_phone', 'That phone already has an account.', { field: 'phone' });
    }
    if (isUniqueViolation(error)) {
      return fail(409, 'duplicate_identifier', 'That email or phone already has an account.');
    }
    throw error;
  }

  await writeAudit(env, {
    id: `aud_${crypto.randomUUID()}`,
    ownerId,
    actorAccountId: account.id,
    action: 'account.created',
    entityType: 'account',
    entityId: id,
    detail: { role },
  });
  return json(
    {
      account: {
        id,
        name,
        username: username || null,
        role,
        email: isEmail ? identifier : null,
        phone: isEmail ? null : identifier,
        ownerId,
        driverId: role === ROLES.driver ? driverId : null,
      },
    },
    201,
  );
}
