/**
 * End-to-end check of first-run setup and provisioning against a running Worker.
 *
 *   node scripts/verify-setup.mjs http://127.0.0.1:8787 setup-secret-123
 *   node scripts/verify-setup.mjs https://api.example.workers.dev --admin-identifier you@example.com \
 *        --admin-password-file /tmp/admin-pass.txt --allow-synthetic
 *
 * With --admin-identifier the setup checks are skipped and the run starts from
 * that existing super admin (for a deployment that is already set up).
 * It walks the only path a fresh deployment has: setup refuses without the right
 * token, creates the super admin once, refuses a second time; then the super
 * admin creates an owner, a car, a driver and both logins; then the driver pushes
 * a trip from one device and the owner pulls it on another.
 *
 * This writes a real owner, car, driver and accounts, so it belongs to a local
 * server or a throwaway environment - never to the database behind a real
 * deployment. Pass --allow-synthetic to say you mean a throwaway one.
 */

import { randomUUID } from 'node:crypto';

import { DeviceClient } from '../test/helpers/client.mjs';

const BASE = (process.argv[2] ?? '').replace(/\/+$/, '');
const positional = process.argv.slice(3).filter((value) => !value.startsWith('--'));
const SETUP_TOKEN = positional[0] ?? '';
const ALLOW_SYNTHETIC = process.argv.includes('--allow-synthetic');
const LOCAL = /^https?:\/\/(127\.0\.0\.1|localhost)(:\d+)?$/.test(BASE);

function flag(name) {
  const prefix = `--${name}=`;
  const hit = process.argv.find((value) => value.startsWith(prefix));
  if (hit) return hit.slice(prefix.length);
  const index = process.argv.indexOf(`--${name}`);
  return index >= 0 ? process.argv[index + 1] : '';
}

const EXISTING_ADMIN = flag('admin-identifier');
const ADMIN_PASSWORD_FILE = flag('admin-password-file');

if (!BASE || (!SETUP_TOKEN && !EXISTING_ADMIN)) {
  console.error(
    'usage: node scripts/verify-setup.mjs <base-url> <setup-token> [--allow-synthetic]\n' +
      '   or: node scripts/verify-setup.mjs <base-url> --admin-identifier <id> --admin-password-file <path> [--allow-synthetic]',
  );
  process.exit(2);
}
if (!LOCAL && !ALLOW_SYNTHETIC) {
  console.error(
    'Refusing to run: this creates a real owner, car, driver and accounts.\n' +
      'Point it at a local server, or at a disposable environment you are about to\n' +
      'destroy, and pass --allow-synthetic to confirm that is what you mean.',
  );
  process.exit(2);
}

const results = [];
function check(name, ok, detail = '') {
  results.push({ name, ok });
  console.log(`${ok ? '[ok]  ' : '[FAIL]'} ${name}${detail ? ` - ${detail}` : ''}`);
}

async function api(path, init = {}) {
  const response = await fetch(`${BASE}${path}`, init);
  const text = await response.text();
  let body = null;
  try {
    body = text ? JSON.parse(text) : null;
  } catch {
    body = text;
  }
  return { status: response.status, body };
}

function post(body, token, headers = {}) {
  return {
    method: 'POST',
    headers: { 'content-type': 'application/json', ...(token ? { authorization: `Bearer ${token}` } : {}), ...headers },
    body: JSON.stringify(body),
  };
}

function finish() {
  const failed = results.filter((row) => !row.ok).length;
  console.log(`\n${results.length - failed}/${results.length} checks passed`);
  process.exit(failed ? 1 : 0);
}

async function main() {
  const suffix = randomUUID().slice(0, 8);
  // Random logins, never a fixed password: this can run against a live
  // deployment, and a predictable demo login must not exist anywhere reachable.
  const admin = {
    name: 'مشرف النظام',
    identifier: EXISTING_ADMIN || `admin-${suffix}@fleet.test`,
    password: EXISTING_ADMIN ? '' : randomUUID().replace(/-/g, ''),
  };
  const ownerPassword = randomUUID().replace(/-/g, '');
  const driverPassword = randomUUID().replace(/-/g, '');

  if (EXISTING_ADMIN) {
    if (!ADMIN_PASSWORD_FILE) {
      console.error('--admin-password-file is required with --admin-identifier');
      process.exit(2);
    }
    const { readFileSync } = await import('node:fs');
    admin.password = readFileSync(ADMIN_PASSWORD_FILE, 'utf8').trim();
    check('skipping setup checks: this deployment is already set up', true);
  } else {
    const noToken = await api('/api/setup', post(admin, null, { 'x-setup-token': 'wrong' }));
    check('setup refuses a wrong token', noToken.status === 403, String(noToken.status));

    const created = await api('/api/setup', post(admin, null, { 'x-setup-token': SETUP_TOKEN }));
    check('setup creates the super admin', created.status === 201, String(created.status));
    if (created.status !== 201) {
      finish();
      return;
    }

    const again = await api('/api/setup', post(admin, null, { 'x-setup-token': SETUP_TOKEN }));
    check('setup cannot run twice', again.status === 409, String(again.status));
  }

  const session = await api('/api/auth/login', post({ identifier: admin.identifier, password: admin.password }));
  check('the super admin can sign in', session.status === 200, String(session.status));
  const adminToken = session.body?.token;
  if (!adminToken) {
    finish();
    return;
  }

  const owner = await api(
    '/api/owners',
    post({ company: `شركة فحص ${suffix}`, name: 'مالك الفحص' }, adminToken),
  );
  const ownerId = owner.body?.owner?.id;
  check('owner created', owner.status === 201 && Boolean(ownerId), String(owner.status));

  const driver = await api(
    '/api/drivers',
    post({ ownerId, name: 'سواق الفحص', phone: `010${suffix.replace(/\D/g, '0').padEnd(8, '0').slice(0, 8)}` }, adminToken),
  );
  const driverId = driver.body?.driver?.id;
  check('driver created', driver.status === 201 && Boolean(driverId), String(driver.status));

  const vehicle = await api(
    '/api/vehicles',
    post({ ownerId, plate: `فحص ${suffix}`, name: 'عربية الفحص', driverId }, adminToken),
  );
  const vehicleId = vehicle.body?.vehicle?.id;
  check('car created', vehicle.status === 201 && Boolean(vehicleId), String(vehicle.status));

  const ownerLogin = await api(
    '/api/accounts',
    post(
      {
        role: 'owner_admin',
        ownerId,
        name: 'مالك الفحص',
        identifier: `owner-${suffix}@fleet.test`,
        password: ownerPassword,
      },
      adminToken,
    ),
  );
  check('owner login created', ownerLogin.status === 201, String(ownerLogin.status));

  const driverLogin = await api(
    '/api/accounts',
    post(
      {
        role: 'driver',
        ownerId,
        driverId,
        name: 'سواق الفحص',
        identifier: `driver-${suffix}@fleet.test`,
        password: driverPassword,
      },
      adminToken,
    ),
  );
  check('driver login created', driverLogin.status === 201, String(driverLogin.status));

  const ownerSession = await api(
    '/api/auth/login',
    post({ identifier: `owner-${suffix}@fleet.test`, password: ownerPassword }),
  );
  const driverSession = await api(
    '/api/auth/login',
    post({ identifier: `driver-${suffix}@fleet.test`, password: driverPassword }),
  );
  check(
    'both new logins sign in',
    ownerSession.status === 200 && driverSession.status === 200,
    `${ownerSession.status}/${driverSession.status}`,
  );
  if (!ownerSession.body?.token || !driverSession.body?.token) {
    finish();
    return;
  }

  const driverPhone = new DeviceClient({
    name: 'driver phone',
    deviceId: `dev_setup_${suffix}`,
    token: driverSession.body.token,
    api,
  });
  const ownerPhone = new DeviceClient({
    name: 'owner phone',
    deviceId: `dev_setup_owner_${suffix}`,
    token: ownerSession.body.token,
    api,
  });

  driverPhone.online = false;
  driverPhone.recordTrip({
    vehicleId,
    source: 'driver_manual',
    from: 'القاهرة',
    to: 'أسيوط',
    startTime: Date.now(),
    distanceM: 305200,
    priceMinor: 240000,
    status: 'pending_review',
  });
  driverPhone.online = true;
  const pushed = await driverPhone.sync();
  const serverId = pushed.pushed?.[0]?.serverId;
  check('driver pushed a trip', Boolean(serverId), serverId ?? JSON.stringify(pushed).slice(0, 140));

  await ownerPhone.sync();
  const onOwner = ownerPhone.trips().find((row) => row.serverId === serverId);
  check('owner pulled the same trip', Boolean(onOwner), onOwner?.from ?? 'not found');

  // The receipt thumbnail rides inside the expense row, so the owner sees the
  // photo on a deployment with no photo bucket.
  const thumbnail = Buffer.from(`receipt ${suffix}`.repeat(40)).toString('base64');
  driverPhone.online = false;
  driverPhone.recordExpense({
    vehicleId,
    category: 'fuel',
    amountMinor: 310000,
    description: 'فاتورة تموين',
    expenseDate: Date.now(),
    thumbnail,
  });
  driverPhone.online = true;
  const expensePush = await driverPhone.sync();
  const expenseId = expensePush.pushed?.[0]?.serverId;
  check('driver pushed an expense with a thumbnail', Boolean(expenseId), String(expensePush.pushed?.length ?? 0));

  await ownerPhone.sync();
  const onOwnerExpense = ownerPhone.expenses().find((row) => row.serverId === expenseId);
  check(
    'owner pulled the expense with its thumbnail',
    Boolean(onOwnerExpense) && onOwnerExpense.thumbnail === thumbnail,
    onOwnerExpense?.thumbnail ? `${onOwnerExpense.thumbnail.length} chars` : 'no thumbnail',
  );

  finish();
}

await main();
