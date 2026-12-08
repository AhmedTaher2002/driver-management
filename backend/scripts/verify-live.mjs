/**
 * Live check against a deployed Worker, over real HTTPS and real requests.
 *
 *   node scripts/verify-live.mjs https://driver-management.<subdomain>.workers.dev
 *
 * What it proves, in order:
 *   - the Worker answers /api/health;
 *   - each seeded role can sign in;
 *   - a trip recorded offline on a driver device is pushed, and the owner of that
 *     fleet pulls it while a different owner never sees it;
 *   - an expense photo is uploaded from the driver device, the owner pulls the
 *     expense with its photo URL and the URL returns the same bytes, and another
 *     owner gets 404 on that URL.
 *
 * It talks to the same endpoints the Flutter app uses. If the deployed database
 * has not been seeded, the login step says so - run `npm run seed:remote` first.
 */

import { randomUUID } from 'node:crypto';

import { DeviceClient } from '../test/helpers/client.mjs';

const BASE = (process.argv[2] ?? '').replace(/\/+$/, '');
const PASSWORD = process.argv[3] ?? '1234';
const PHOTO = new Uint8Array([
  0xff, 0xd8, 0xff, 0xe0, 0x00, 0x10, 0x4a, 0x46, 0x49, 0x46, 0x00, 0x01,
]);

if (!BASE) {
  console.error(
    'usage: node scripts/verify-live.mjs https://<worker-host> [password] [--allow-demo-accounts]',
  );
  process.exit(2);
}

// This script signs in with the demo accounts (password 1234) and writes a
// synthetic trip and a synthetic photo. That is fine on a local server or on a
// throwaway environment, and it must never happen on a real deployment.
const ALLOW_DEMO = process.argv.includes('--allow-demo-accounts');
const LOCAL = /^https?:\/\/(127\.0\.0\.1|localhost)(:\d+)?$/.test(BASE);
if (!LOCAL && !ALLOW_DEMO) {
  console.error(
    'Refusing to run: this uses the demo accounts and writes synthetic data.\n' +
      'Point it at a local server, or at a disposable environment you are about to\n' +
      'destroy, and pass --allow-demo-accounts to confirm that is what you mean.',
  );
  process.exit(2);
}

const results = [];
function check(name, ok, detail = '') {
  results.push({ name, ok, detail });
  console.log(`${ok ? '[ok]  ' : '[FAIL]'} ${name}${detail ? ` - ${detail}` : ''}`);
}

function api(path, init = {}) {
  return fetch(`${BASE}${path}`, init).then(async (response) => {
    const text = await response.text();
    let body = null;
    try {
      body = text ? JSON.parse(text) : null;
    } catch {
      body = text;
    }
    return { status: response.status, body };
  });
}

async function login(identifier) {
  const response = await api('/api/auth/login', {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ identifier, password: PASSWORD }),
  });
  if (response.status !== 200 || !response.body?.token) {
    throw new Error(
      `login ${identifier} answered ${response.status} ${JSON.stringify(response.body).slice(0, 200)}`,
    );
  }
  return { token: response.body.token, account: response.body.account };
}

async function raw(path, token) {
  const response = await fetch(`${BASE}${path}`, { headers: { authorization: `Bearer ${token}` } });
  return {
    status: response.status,
    contentType: response.headers.get('content-type'),
    bytes: new Uint8Array(await response.arrayBuffer()),
  };
}

function device(name, deviceId, token) {
  return new DeviceClient({ name, deviceId, token, api });
}

async function main() {
  const health = await api('/api/health');
  check('health', health.status === 200 && health.body?.ok === true, `${health.status} ${health.body?.service ?? ''}`);

  const roles = {};
  for (const [role, identifier] of [
    ['super', 'root@fleet.test'],
    ['ownerA', 'a@nile.test'],
    ['ownerB', 'b@delta.test'],
    ['driverA', '01000000001'],
  ]) {
    try {
      roles[role] = await login(identifier);
      check(`login ${role} (${identifier})`, roles[role].account?.role != null, roles[role].account?.role ?? '');
    } catch (error) {
      check(`login ${role} (${identifier})`, false, String(error.message).slice(0, 160));
    }
  }
  if (Object.keys(roles).length < 4) {
    finish();
    return;
  }

  const vehicles = await api('/api/vehicles', {
    headers: { authorization: `Bearer ${roles.driverA.token}` },
  });
  const vehicleId = vehicles.body?.vehicles?.[0]?.id ?? vehicles.body?.rows?.[0]?.id ?? null;
  check('driver sees a vehicle to record against', Boolean(vehicleId), vehicleId ?? JSON.stringify(vehicles.body).slice(0, 120));
  if (!vehicleId) {
    finish();
    return;
  }

  const driver = device('driver phone (live)', `dev_live_${randomUUID().slice(0, 8)}`, roles.driverA.token);
  const ownerA = device('owner A phone (live)', `dev_live_${randomUUID().slice(0, 8)}`, roles.ownerA.token);
  const ownerB = device('owner B phone (live)', `dev_live_${randomUUID().slice(0, 8)}`, roles.ownerB.token);

  // A trip recorded with no connection, then pushed when it comes back.
  driver.online = false;
  driver.recordTrip({
    vehicleId,
    source: 'driver_manual',
    from: 'القاهرة',
    to: 'أسيوط',
    startTime: Date.now(),
    distanceM: 305200,
    priceMinor: 240000,
    status: 'pending_review',
  });
  driver.online = true;
  const pushed = await driver.sync();
  const tripServerId = pushed.pushed?.[0]?.serverId ?? null;
  check('driver pushed an offline trip', Boolean(tripServerId), tripServerId ?? JSON.stringify(pushed).slice(0, 160));

  const pulledA = await ownerA.sync();
  const onOwnerA = ownerA.trips().find((row) => row.serverId === tripServerId);
  check('owner A pulled the trip', Boolean(onOwnerA), `${pulledA.pulled?.length ?? 0} changes`);

  const pulledB = await ownerB.sync();
  const onOwnerB = ownerB.trips().find((row) => row.serverId === tripServerId);
  check('owner B does not see it', !onOwnerB, `${pulledB.pulled?.length ?? 0} changes`);

  // A photo for an expense recorded on the driver device.
  driver.online = false;
  driver.recordExpense({
    vehicleId,
    category: 'fuel',
    amountMinor: 310000,
    description: 'فاتورة تموين (اختبار حقيقي)',
    expenseDate: Date.now(),
  });
  driver.online = true;
  const expensePush = await driver.sync();
  const expenseServerId = expensePush.pushed?.[0]?.serverId ?? null;
  check('driver pushed an offline expense', Boolean(expenseServerId), expenseServerId ?? '');

  let photoUrl = null;
  if (expenseServerId) {
    const upload = await driver.request(
      `/api/attachments?entityType=expense&entityId=${expenseServerId}&filename=receipt.jpg&mimeType=image/jpeg`,
      { method: 'POST', body: PHOTO },
    );
    photoUrl = upload.body?.attachment?.url ?? null;
    check('photo uploaded', upload.status === 201 && Boolean(photoUrl), `${upload.status} ${photoUrl ?? ''}`);
  }

  if (photoUrl) {
    await ownerA.sync();
    const expenseOnOwner = ownerA.expenses().find((row) => row.serverId === expenseServerId);
    const photoOnOwner = expenseOnOwner?.photos?.[0];
    check('owner A pulled the expense with its photo', photoOnOwner?.url === photoUrl, photoOnOwner?.url ?? 'no photo');

    const download = await raw(photoUrl, roles.ownerA.token);
    const same =
      download.status === 200 &&
      download.contentType?.startsWith('image/jpeg') &&
      download.bytes.length === PHOTO.length &&
      PHOTO.every((byte, index) => download.bytes[index] === byte);
    check('owner A fetched the photo bytes', same, `${download.status} ${download.contentType} ${download.bytes.length}b`);

    const stranger = await raw(photoUrl, roles.ownerB.token);
    check('owner B gets 404 on the photo', stranger.status === 404, String(stranger.status));
  }

  finish();
}

function finish() {
  const failed = results.filter((row) => !row.ok);
  console.log(`\n${results.length - failed.length}/${results.length} checks passed`);
  process.exit(failed.length ? 1 : 0);
}

await main();
