/**
 * The fleet API. Cloudflare Worker + D1.
 *
 * Everything except /api/health and /api/auth/login needs a bearer token. The
 * account that token belongs to is resolved once per request and handed to every
 * read, which applies the tenant scope in scope.js.
 */

import {
  deleteOwner,
  getOwnerFootprint,
  getSettings,
  listOwners,
  saveSettings,
  updateOwnerLimits,
} from './admin.js';
import {
  accountFromRequest,
  createSession,
  findAccountByIdentifier,
  normalizeIdentifier,
  publicAccount,
  revokeSession,
  verifyPassword,
} from './auth.js';
import { fail, json, optionalString, readJson, toMillis } from './http.js';
import { writeAudit } from './repos.js';
import { reviewExpense, reviewTrip } from './review.js';
import {
  getDriver,
  getDriverLedger,
  getSettlement,
  getTrip,
  getVehicle,
  listAudit,
  listDrivers,
  listExpenses,
  listSettlements,
  listTrips,
  listVehicles,
} from './repos.js';
import { canReadAudit } from './scope.js';
import { downloadAttachment, uploadAttachment } from './attachments.js';
import {
  assignVehicleDriver,
  downloadVehiclePhoto,
  listVehiclePhotos,
  uploadVehiclePhoto,
} from './media.js';
import {
  createAccount,
  createDriver,
  createOwner,
  createVehicle,
  handleSetup,
} from './setup.js';
import { handleResetPage } from './password_reset.js';
import { handleSetupPage } from './setup_page.js';
import { pullChanges, pushEntries } from './sync.js';

const CORS = {
  'access-control-allow-origin': '*',
  'access-control-allow-headers': 'authorization, content-type, x-setup-token',
  'access-control-allow-methods': 'GET, POST, PATCH, DELETE, OPTIONS',
};

function cors(response) {
  const headers = new Headers(response.headers);
  for (const [key, value] of Object.entries(CORS)) headers.set(key, value);
  return new Response(response.body, { status: response.status, headers });
}

function query(request) {
  return new URL(request.url).searchParams;
}

async function handleLogin(env, request) {
  const body = await readJson(request);
  const identifier = normalizeIdentifier(body?.identifier);
  const password = typeof body?.password === 'string' ? body.password : '';
  if (!identifier || !password) {
    return fail(400, 'missing_credentials', 'Email or phone and password are required.');
  }
  const account = await findAccountByIdentifier(env, identifier);
  // Same answer for an unknown account and a wrong password.
  if (!account || !(await verifyPassword(password, account))) {
    return fail(401, 'invalid_credentials', 'Wrong username, email, phone or password.');
  }
  const session = await createSession(env, account, request.headers.get('user-agent'));
  await writeAudit(env, {
    id: `aud_${crypto.randomUUID()}`,
    ownerId: account.owner_id,
    actorAccountId: account.id,
    action: 'auth.login',
    entityType: 'account',
    entityId: account.id,
  });
  return json({
    token: session.token,
    expiresAt: session.expiresAt,
    account: publicAccount(account),
  });
}

/** Signs in the configured demo account for the public demo entry. Off unless both the
 *  username and the password for the requested role are set as Worker secrets. */
async function handleDemoSession(env, request) {
  const want = new URL(request.url).searchParams.get('as') === 'owner' ? 'OWNER' : 'SUPER';
  const identifier = normalizeIdentifier(env[`DEMO_${want}_USER`]);
  const password = typeof env[`DEMO_${want}_PASSWORD`] === 'string' ? env[`DEMO_${want}_PASSWORD`] : '';
  if (!identifier || !password) {
    return fail(404, 'demo_unavailable', 'No demo account is configured.');
  }
  const account = await findAccountByIdentifier(env, identifier);
  if (!account || !(await verifyPassword(password, account))) {
    return fail(503, 'demo_unavailable', 'The demo account is unavailable.');
  }
  const session = await createSession(env, account, request.headers.get('user-agent'));
  await writeAudit(env, {
    id: `aud_${crypto.randomUUID()}`,
    ownerId: account.owner_id,
    actorAccountId: account.id,
    action: 'auth.demo_session',
    entityType: 'account',
    entityId: account.id,
  });
  return json({
    token: session.token,
    expiresAt: session.expiresAt,
    account: publicAccount(account),
  });
}

/** Wraps a handler that needs a signed-in account. */
function authenticated(handler) {
  return async (env, request) => {
    const account = await accountFromRequest(env, request);
    if (!account) return fail(401, 'unauthenticated', 'Sign in first.');
    return handler(env, request, account);
  };
}

async function route(env, request) {
  const url = new URL(request.url);
  const path = url.pathname.replace(/\/+$/, '') || '/';

  if (request.method === 'OPTIONS') return new Response(null, { status: 204, headers: CORS });

  if (path === '/api/health') {
    return json({ ok: true, service: 'fleet-api', time: Date.now() });
  }

  // First-run only: creates the first super admin while the accounts table is
  // empty. Needs the SETUP_TOKEN secret and an x-setup-token header.
  if (path === '/api/setup' && request.method === 'POST') {
    return handleSetup(env, request);
  }

  // The first-run page a person opens in a phone browser. Same token and the
  // same one-time rule as /api/setup.
  if (path === '/setup') {
    return handleSetupPage(env, request);
  }

  // A one-time link for setting a password, typed by the person on his phone.
  // Only a live, unused token in `password_resets` opens it.
  if (path === '/reset') {
    return handleResetPage(env, request);
  }

  if (path === '/api/auth/login' && request.method === 'POST') {
    return handleLogin(env, request);
  }

  // The public demo entry: the demo accounts' passwords live in Worker secrets
  // (DEMO_SUPER_USER / DEMO_SUPER_PASSWORD and DEMO_OWNER_USER / DEMO_OWNER_PASSWORD),
  // so the page that calls this carries no credential. ?as=owner picks the owner demo.
  if (path === '/api/auth/demo-session' && request.method === 'POST') {
    return handleDemoSession(env, request);
  }

  if (path === '/api/auth/logout' && request.method === 'POST') {
    return authenticated(async (env2, request2) => {
      await revokeSession(env2, request2);
      return json({ ok: true });
    })(env, request);
  }

  if (path === '/api/auth/me') {
    return authenticated(async (env2, _request, account) =>
      json({ account: publicAccount(account) }),
    )(env, request);
  }

  if (path === '/api/vehicles') {
    if (request.method === 'POST') {
      return authenticated(async (env2, request2, account) =>
        createVehicle(env2, account, request2),
      )(env, request);
    }
    return authenticated(async (env2, _request, account) =>
      json({ vehicles: await listVehicles(env2, account) }),
    )(env, request);
  }

  const photosMatch = /^\/api\/vehicles\/([^/]+)\/photos$/.exec(path);
  if (photosMatch) {
    return authenticated(async (env2, request2, account) =>
      request2.method === 'POST'
        ? uploadVehiclePhoto(env2, account, request2, photosMatch[1])
        : listVehiclePhotos(env2, account, photosMatch[1]),
    )(env, request);
  }

  const vehiclePhotoMatch = /^\/api\/vehicle-photos\/([^/]+)\/content$/.exec(path);
  if (vehiclePhotoMatch) {
    return authenticated(async (env2, _request, account) =>
      downloadVehiclePhoto(env2, account, vehiclePhotoMatch[1]),
    )(env, request);
  }

  const vehicleMatch = /^\/api\/vehicles\/([^/]+)$/.exec(path);
  if (vehicleMatch) {
    if (request.method === 'PATCH') {
      return authenticated(async (env2, request2, account) =>
        assignVehicleDriver(env2, account, request2, vehicleMatch[1]),
      )(env, request);
    }
    return authenticated(async (env2, _request, account) => {
      const vehicle = await getVehicle(env2, account, vehicleMatch[1]);
      if (!vehicle) return fail(404, 'not_found', 'No such car.');
      return json({ vehicle });
    })(env, request);
  }

  if (path === '/api/drivers') {
    if (request.method === 'POST') {
      return authenticated(async (env2, request2, account) =>
        createDriver(env2, account, request2),
      )(env, request);
    }
    return authenticated(async (env2, _request, account) =>
      json({ drivers: await listDrivers(env2, account) }),
    )(env, request);
  }

  if (path === '/api/owners') {
    if (request.method === 'POST') {
      return authenticated(async (env2, request2, account) =>
        createOwner(env2, account, request2),
      )(env, request);
    }
    return authenticated(async (env2, _request, account) => listOwners(env2, account))(env, request);
  }

  const ownerFootprintMatch = /^\/api\/owners\/([^/]+)\/footprint$/.exec(path);
  if (ownerFootprintMatch) {
    return authenticated(async (env2, _request, account) =>
      getOwnerFootprint(env2, account, ownerFootprintMatch[1]),
    )(env, request);
  }

  const ownerMatch = /^\/api\/owners\/([^/]+)$/.exec(path);
  if (ownerMatch && request.method === 'DELETE') {
    return authenticated(async (env2, request2, account) =>
      deleteOwner(env2, account, ownerMatch[1], request2),
    )(env, request);
  }
  if (ownerMatch && request.method === 'PATCH') {
    return authenticated(async (env2, request2, account) =>
      updateOwnerLimits(env2, account, ownerMatch[1], request2),
    )(env, request);
  }

  if (path === '/api/settings') {
    if (request.method === 'PUT' || request.method === 'POST') {
      return authenticated(async (env2, request2, account) => saveSettings(env2, account, request2))(
        env,
        request,
      );
    }
    return authenticated(async (env2, _request, account) => getSettings(env2, account))(env, request);
  }

  if (path === '/api/accounts' && request.method === 'POST') {
    return authenticated(async (env2, request2, account) =>
      createAccount(env2, account, request2),
    )(env, request);
  }

  const ledgerMatch = /^\/api\/drivers\/([^/]+)\/ledger$/.exec(path);
  if (ledgerMatch) {
    return authenticated(async (env2, request2, account) => {
      const params = query(request2);
      const ledger = await getDriverLedger(env2, account, ledgerMatch[1], {
        from: toMillis(params.get('from')),
        to: toMillis(params.get('to')),
      });
      if (!ledger) return fail(404, 'not_found', 'No such driver.');
      return json(ledger);
    })(env, request);
  }

  const driverMatch = /^\/api\/drivers\/([^/]+)$/.exec(path);
  if (driverMatch) {
    return authenticated(async (env2, _request, account) => {
      const driver = await getDriver(env2, account, driverMatch[1]);
      if (!driver) return fail(404, 'not_found', 'No such driver.');
      return json({ driver });
    })(env, request);
  }

  if (path === '/api/trips') {
    return authenticated(async (env2, request2, account) => {
      const params = query(request2);
      const trips = await listTrips(env2, account, {
        from: toMillis(params.get('from')),
        to: toMillis(params.get('to')),
        status: optionalString(params.get('status'), 40),
        vehicleId: optionalString(params.get('vehicleId'), 60),
        driverId: optionalString(params.get('driverId'), 60),
        limit: params.get('limit'),
      });
      return json({ trips });
    })(env, request);
  }

  const tripMatch = /^\/api\/trips\/([^/]+)$/.exec(path);
  if (tripMatch) {
    return authenticated(async (env2, _request, account) => {
      const trip = await getTrip(env2, account, tripMatch[1]);
      if (!trip) return fail(404, 'not_found', 'No such trip.');
      return json({ trip });
    })(env, request);
  }

  const tripReviewMatch = /^\/api\/trips\/([^/]+)\/review$/.exec(path);
  if (tripReviewMatch && request.method === 'POST') {
    return authenticated(async (env2, request2, account) =>
      reviewTrip(env2, account, tripReviewMatch[1], request2),
    )(env, request);
  }

  if (path === '/api/expenses') {
    return authenticated(async (env2, request2, account) => {
      const params = query(request2);
      const expenses = await listExpenses(env2, account, {
        from: toMillis(params.get('from')),
        to: toMillis(params.get('to')),
        status: optionalString(params.get('status'), 40),
        vehicleId: optionalString(params.get('vehicleId'), 60),
        driverId: optionalString(params.get('driverId'), 60),
        limit: params.get('limit'),
      });
      return json({ expenses });
    })(env, request);
  }

  const expenseReviewMatch = /^\/api\/expenses\/([^/]+)\/review$/.exec(path);
  if (expenseReviewMatch && request.method === 'POST') {
    return authenticated(async (env2, request2, account) =>
      reviewExpense(env2, account, expenseReviewMatch[1], request2),
    )(env, request);
  }

  if (path === '/api/attachments' && request.method === 'POST') {
    return authenticated(async (env2, request2, account) => {
      try {
        return json(await uploadAttachment(env2, account, request2), 201);
      } catch (error) {
        if (error?.status) return fail(error.status, 'attachment_rejected', error.message);
        throw error;
      }
    })(env, request);
  }

  const attachmentMatch = /^\/api\/attachments\/([^/]+)\/content$/.exec(path);
  if (attachmentMatch) {
    return authenticated(async (env2, _request, account) => {
      try {
        return await downloadAttachment(env2, account, attachmentMatch[1]);
      } catch (error) {
        if (error?.status) return fail(error.status, 'attachment_missing', error.message);
        throw error;
      }
    })(env, request);
  }

  if (path === '/api/sync/push' && request.method === 'POST') {
    return authenticated(async (env2, request2, account) => {
      const body = await readJson(request2);
      try {
        return json(await pushEntries(env2, account, body));
      } catch (error) {
        if (error?.status === 400) return fail(400, error.code ?? 'bad_request', error.message);
        throw error;
      }
    })(env, request);
  }

  if (path === '/api/sync/changes') {
    return authenticated(async (env2, request2, account) => {
      const params = query(request2);
      return json(
        await pullChanges(env2, account, {
          since: toMillis(params.get('since')),
          limit: params.get('limit'),
        }),
      );
    })(env, request);
  }

  if (path === '/api/settlements') {
    return authenticated(async (env2, request2, account) => {
      const params = query(request2);
      const settlements = await listSettlements(env2, account, {
        driverId: optionalString(params.get('driverId'), 60),
        status: optionalString(params.get('status'), 40),
      });
      return json({ settlements });
    })(env, request);
  }

  const settlementMatch = /^\/api\/settlements\/([^/]+)$/.exec(path);
  if (settlementMatch) {
    return authenticated(async (env2, _request, account) => {
      const settlement = await getSettlement(env2, account, settlementMatch[1]);
      if (!settlement) return fail(404, 'not_found', 'No such settlement.');
      return json({ settlement });
    })(env, request);
  }

  if (path === '/api/audit') {
    return authenticated(async (env2, request2, account) => {
      if (!canReadAudit(account)) {
        return fail(403, 'forbidden', 'The audit log is for the owner and the super admin.');
      }
      return json({ entries: await listAudit(env2, account, { limit: query(request2).get('limit') }) });
    })(env, request);
  }

  return fail(404, 'not_found', `No route for ${request.method} ${path}.`);
}

export default {
  async fetch(request, env) {
    try {
      return cors(await route(env, request));
    } catch (error) {
      console.error('unhandled', error?.stack ?? error);
      return cors(fail(500, 'internal_error', 'Something broke on the server.'));
    }
  },
};
