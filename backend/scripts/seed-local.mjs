/**
 * Seeds D1 with the same two-owner sample the tests use, so `wrangler dev` (or a
 * fresh deployment) has something to answer with.
 *
 *   npm run migrate:local
 *   npm run seed:local
 *
 * Against a deployed database, pass --remote explicitly (npm run seed:remote).
 * It writes the demo owners, drivers, vehicles, trips and the five demo logins
 * into that database, so only run it on a database you mean to fill.
 */

import { execFileSync } from 'node:child_process';
import { mkdtempSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

import { passwordRecord } from '../src/auth.js';

const DB_NAME = 'fleet-db';
const PASSWORD = '1234';
const ITERATIONS = 120000;
const now = Date.UTC(2026, 11, 1, 8, 0, 0);

const quote = (value) =>
  value === null || value === undefined ? 'NULL' : `'${String(value).replaceAll("'", "''")}'`;

const accounts = [
  { id: 'acc_super', email: 'root@fleet.test', phone: null, name: 'سوبر أدمن', role: 'super_admin' },
  { id: 'acc_owner_a', email: 'a@nile.test', phone: null, name: 'أحمد صابر', role: 'owner_admin', ownerId: 'own_a' },
  { id: 'acc_owner_b', email: 'b@delta.test', phone: null, name: 'منى عبد الله', role: 'owner_admin', ownerId: 'own_b' },
  { id: 'acc_driver_a1', email: null, phone: '01000000001', name: 'محمود عبد الرحمن', role: 'driver', ownerId: 'own_a', driverId: 'drv_a1' },
  { id: 'acc_driver_b1', email: null, phone: '01000000003', name: 'سيد حسن', role: 'driver', ownerId: 'own_b', driverId: 'drv_b1' },
];

// Hashed accounts, built first so the inserts land before anything that names
// an actor account (settlement events do).
const accountLines = [];
for (const account of accounts) {
  const record = await passwordRecord(PASSWORD, ITERATIONS);
  accountLines.push(`
INSERT INTO accounts (id, email, phone, name, role, owner_id, driver_id, password_hash, password_salt, password_iterations, active, created_at, updated_at) VALUES
  (${quote(account.id)}, ${quote(account.email)}, ${quote(account.phone)}, ${quote(account.name)}, ${quote(account.role)},
   ${quote(account.ownerId)}, ${quote(account.driverId)}, ${quote(record.hash)}, ${quote(record.salt)}, ${record.iterations}, 1, ${now}, ${now});
`);
}


const lines = ['PRAGMA foreign_keys = ON;'];

lines.push(`
INSERT INTO owners (id, company, name, phone, email, active, created_at, updated_at) VALUES
  ('own_a', 'شركة النيل للنقل', 'أحمد صابر', '01001112233', 'a@nile.test', 1, ${now}, ${now}),
  ('own_b', 'مؤسسة الدلتا للتوزيع', 'منى عبد الله', '01225558899', 'b@delta.test', 1, ${now}, ${now});
`);

lines.push(`
INSERT INTO drivers (id, owner_id, name, phone, licence, active, created_at, updated_at) VALUES
  ('drv_a1', 'own_a', 'محمود عبد الرحمن', '01000000001', 'LIC-88421', 1, ${now}, ${now}),
  ('drv_a2', 'own_a', 'كريم فتحي', '01000000002', 'LIC-65008', 1, ${now}, ${now}),
  ('drv_b1', 'own_b', 'سيد حسن', '01000000003', 'LIC-77120', 1, ${now}, ${now});
`);

lines.push(`
INSERT INTO vehicles (id, owner_id, plate, name, brand, model, driver_id, active, created_at, updated_at) VALUES
  ('veh_a1', 'own_a', 'أ ب ج 1234', 'نقل 128', 'مرسيدس', 'أكتروس', 'drv_a1', 1, ${now}, ${now}),
  ('veh_a2', 'own_a', 'ز ح ط 9012', 'ثلاجة 12', 'إيسوزو', 'NPR', 'drv_a2', 1, ${now}, ${now}),
  ('veh_b1', 'own_b', 'د هـ و 5678', 'قلاب 45', 'مان', 'TGS', 'drv_b1', 1, ${now}, ${now});
`);

lines.push(...accountLines);

lines.push(`
INSERT INTO vehicle_assignments (id, owner_id, vehicle_id, driver_id, from_date, created_at) VALUES
  ('asg_a1', 'own_a', 'veh_a1', 'drv_a1', ${now}, ${now}),
  ('asg_a2', 'own_a', 'veh_a2', 'drv_a2', ${now}, ${now}),
  ('asg_b1', 'own_b', 'veh_b1', 'drv_b1', ${now}, ${now});
`);

lines.push(`
INSERT INTO commission_rules (id, owner_id, vehicle_id, basis, value_bp, effective_from, created_at) VALUES
  ('rule_a', 'own_a', NULL, 'percent', 1000, ${now}, ${now}),
  ('rule_b', 'own_b', NULL, 'percent', 1000, ${now}, ${now});
`);

lines.push(`
INSERT INTO trips (id, owner_id, vehicle_id, driver_id, number, source, loading_location, unloading_location,
                   start_time, distance_m, price_minor, commission_minor, status, created_at, updated_at) VALUES
  ('trp_a1', 'own_a', 'veh_a1', 'drv_a1', 'TRP-20261201-0001', 'automatic_gps', 'القاهرة', 'الإسكندرية', ${now}, 214500, 185000, 18500, 'approved', ${now}, ${now}),
  ('trp_a2', 'own_a', 'veh_a1', 'drv_a1', 'TRP-20261202-0001', 'automatic_gps', 'القاهرة', 'أسيوط', ${now + 86400000}, 305200, 240000, 24000, 'approved', ${now}, ${now}),
  ('trp_a3', 'own_a', 'veh_a2', 'drv_a2', 'TRP-20261203-0001', 'driver_manual', 'الجيزة', 'بنها', ${now + 172800000}, 96400, 120000, 12000, 'pending_review', ${now}, ${now}),
  ('trp_b1', 'own_b', 'veh_b1', 'drv_b1', 'TRP-20261204-0001', 'automatic_gps', 'طنطا', 'بورسعيد', ${now + 259200000}, 268300, 220000, 22000, 'approved', ${now}, ${now});
`);

lines.push(`
INSERT INTO expenses (id, owner_id, trip_id, driver_id, vehicle_id, category, amount_minor, description,
                      expense_date, approval_status, created_at, updated_at) VALUES
  ('exp_a1', 'own_a', 'trp_a1', 'drv_a1', 'veh_a1', 'fuel', 450000, 'تموين كامل', ${now}, 'approved', ${now}, ${now}),
  ('exp_a2', 'own_a', 'trp_a1', 'drv_a1', 'veh_a1', 'tolls', 3500, 'كارت الطريق', ${now}, 'approved', ${now}, ${now}),
  ('exp_a3', 'own_a', 'trp_a3', 'drv_a2', 'veh_a2', 'maintenance', 120000, 'تغيير زيت', ${now + 172800000}, 'pending', ${now}, ${now}),
  ('exp_b1', 'own_b', 'trp_b1', 'drv_b1', 'veh_b1', 'fuel', 390000, 'تموين بورسعيد', ${now + 259200000}, 'approved', ${now}, ${now});
`);

lines.push(`
INSERT INTO financial_transactions (id, owner_id, driver_id, trip_id, type, amount_minor, note, status, occurred_at, created_at) VALUES
  ('fin_a1', 'own_a', 'drv_a1', 'trp_a1', 'commission', 18500, 'عمولة رحلة TRP-20261201-0001', 'approved', ${now}, ${now}),
  ('fin_a2', 'own_a', 'drv_a1', 'trp_a2', 'commission', 24000, 'عمولة رحلة TRP-20261202-0001', 'approved', ${now + 86400000}, ${now}),
  ('fin_a3', 'own_a', 'drv_a1', NULL, 'payment', 20000, 'دفعة نقدية', 'approved', ${now + 172800000}, ${now}),
  ('fin_b1', 'own_b', 'drv_b1', 'trp_b1', 'commission', 22000, 'عمولة رحلة TRP-20261204-0001', 'approved', ${now + 259200000}, ${now});
`);

lines.push(`
INSERT INTO statement_settlements (id, owner_id, driver_id, vehicle_id, period_start, period_end, net_minor, status, created_at, updated_at) VALUES
  ('set_a1', 'own_a', 'drv_a1', 'veh_a1', ${now}, ${now + 2592000000}, 22500, 'open', ${now}, ${now}),
  ('set_b1', 'own_b', 'drv_b1', 'veh_b1', ${now}, ${now + 2592000000}, 22000, 'settled', ${now}, ${now});
`);

lines.push(`
INSERT INTO statement_settlement_events (id, owner_id, settlement_id, action, note, actor_account_id, occurred_at) VALUES
  ('evt_a1', 'own_a', 'set_a1', 'created', 'بداية الشهر', 'acc_owner_a', ${now}),
  ('evt_b1', 'own_b', 'set_b1', 'settled', 'تم الحساب مع السواق', 'acc_owner_b', ${now + 86400000});
`);

const file = join(mkdtempSync(join(tmpdir(), 'fleet-seed-')), 'seed.sql');
// INSERT OR IGNORE so the same seed can be applied again without duplicating rows
writeFileSync(file, lines.join('\n').replaceAll('INSERT INTO', 'INSERT OR IGNORE INTO'), 'utf8');

const remote = process.argv.includes('--remote');

execFileSync(
  'npx',
  ['wrangler', 'd1', 'execute', DB_NAME, remote ? '--remote' : '--local', `--file=${file}`],
  { stdio: 'inherit' },
);

console.log(remote ? '\nSeeded the deployed D1. Logins (password 1234):' : '\nSeeded local D1. Logins (password 1234):');
for (const account of accounts) {
  console.log(`  ${account.role.padEnd(12)} ${account.email ?? account.phone}`);
}
