/**
 * The two-owner sample both test files use: owners A and B, two drivers for A,
 * one for B, cars, trips, expenses, a commission row and settlements.
 */

import { passwordRecord } from '../../src/auth.js';

export const PASSWORD = 'test-pass-123';
export const ITERATIONS = 2000;
export const now = Date.UTC(2026, 11, 1, 8, 0, 0);

export const ids = {
  ownerA: 'own_a',
  ownerB: 'own_b',
  driverA1: 'drv_a1',
  driverA2: 'drv_a2',
  driverB1: 'drv_b1',
  vehicleA1: 'veh_a1',
  vehicleA2: 'veh_a2',
  vehicleB1: 'veh_b1',
  tripA1: 'trp_a1',
  tripA2: 'trp_a2',
  tripB1: 'trp_b1',
  expenseA1: 'exp_a1',
  expenseB1: 'exp_b1',
  settlementA1: 'set_a1',
  settlementB1: 'set_b1',
};

export async function insertAccount(env, { id, email, phone, name, role, ownerId, driverId }) {
  const record = await passwordRecord(PASSWORD, ITERATIONS);
  await env.DB.prepare(
    `INSERT INTO accounts (id, email, phone, name, role, owner_id, driver_id,
                           password_hash, password_salt, password_iterations,
                           active, created_at, updated_at)
     VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 1, ?, ?)`,
  )
    .bind(
      id,
      email ?? null,
      phone ?? null,
      name,
      role,
      ownerId ?? null,
      driverId ?? null,
      record.hash,
      record.salt,
      record.iterations,
      now,
      now,
    )
    .run();
}

export async function seedTwoTenants(env) {
  await env.DB.batch([
    env.DB.prepare(
      `INSERT INTO owners (id, company, name, phone, email, active, created_at, updated_at)
       VALUES ('own_a', 'شركة النيل', 'أحمد صابر', '01001112233', 'a@nile.test', 1, ?, ?),
              ('own_b', 'مؤسسة الدلتا', 'منى عبد الله', '01225558899', 'b@delta.test', 1, ?, ?)`,
    ).bind(now, now, now, now),
    env.DB.prepare(
      `INSERT INTO drivers (id, owner_id, name, phone, licence, active, created_at, updated_at)
       VALUES ('drv_a1', 'own_a', 'محمود', '01000000001', 'LIC-1', 1, ?, ?),
              ('drv_a2', 'own_a', 'كريم', '01000000002', 'LIC-2', 1, ?, ?),
              ('drv_b1', 'own_b', 'سيد', '01000000003', 'LIC-3', 1, ?, ?)`,
    ).bind(now, now, now, now, now, now),
    env.DB.prepare(
      `INSERT INTO vehicles (id, owner_id, plate, name, brand, model, driver_id, active, created_at, updated_at)
       VALUES ('veh_a1', 'own_a', 'أ ب ج 1234', 'نقل 128', 'مرسيدس', 'أكتروس', 'drv_a1', 1, ?, ?),
              ('veh_a2', 'own_a', 'ز ح ط 9012', 'ثلاجة 12', 'إيسوزو', 'NPR', NULL, 1, ?, ?),
              ('veh_b1', 'own_b', 'د هـ و 5678', 'قلاب 45', 'مان', 'TGS', 'drv_b1', 1, ?, ?)`,
    ).bind(now, now, now, now, now, now),
    env.DB.prepare(
      `INSERT INTO trips (id, owner_id, vehicle_id, driver_id, number, source,
                          loading_location, unloading_location, start_time, distance_m,
                          price_minor, commission_minor, status, created_at, updated_at)
       VALUES ('trp_a1', 'own_a', 'veh_a1', 'drv_a1', 'TRP-A-1', 'automatic_gps', 'القاهرة', 'الإسكندرية', ?, 214500, 185000, 18500, 'approved', ?, ?),
              ('trp_a2', 'own_a', 'veh_a2', 'drv_a2', 'TRP-A-2', 'driver_manual', 'الجيزة', 'بنها', ?, 96000, 120000, 12000, 'pending_review', ?, ?),
              ('trp_b1', 'own_b', 'veh_b1', 'drv_b1', 'TRP-B-1', 'automatic_gps', 'طنطا', 'بورسعيد', ?, 268000, 220000, 22000, 'approved', ?, ?)`,
    ).bind(now, now, now, now, now, now, now, now, now),
    env.DB.prepare(
      `INSERT INTO expenses (id, owner_id, trip_id, driver_id, vehicle_id, category,
                             amount_minor, description, expense_date, approval_status, created_at, updated_at)
       VALUES ('exp_a1', 'own_a', 'trp_a1', 'drv_a1', 'veh_a1', 'fuel', 450000, 'تموين كامل', ?, 'approved', ?, ?),
              ('exp_b1', 'own_b', 'trp_b1', 'drv_b1', 'veh_b1', 'tolls', 15000, 'رسوم طريق', ?, 'approved', ?, ?)`,
    ).bind(now, now, now, now, now, now),
    env.DB.prepare(
      `INSERT INTO financial_transactions (id, owner_id, driver_id, trip_id, type, amount_minor,
                                           note, status, occurred_at, created_at)
       VALUES ('fin_a1', 'own_a', 'drv_a1', 'trp_a1', 'commission', 18500, 'عمولة رحلة', 'approved', ?, ?),
              ('fin_b1', 'own_b', 'drv_b1', 'trp_b1', 'commission', 22000, 'عمولة رحلة', 'approved', ?, ?)`,
    ).bind(now, now, now, now),
    env.DB.prepare(
      `INSERT INTO statement_settlements (id, owner_id, driver_id, vehicle_id, period_start, period_end,
                                          net_minor, status, created_at, updated_at)
       VALUES ('set_a1', 'own_a', 'drv_a1', 'veh_a1', ?, ?, 18500, 'settled', ?, ?),
              ('set_b1', 'own_b', 'drv_b1', 'veh_b1', ?, ?, 22000, 'open', ?, ?)`,
    ).bind(now, now, now, now, now, now, now, now),
  ]);

  await insertAccount(env, {
    id: 'acc_super',
    email: 'root@fleet.test',
    name: 'سوبر أدمن',
    role: 'super_admin',
  });
  await insertAccount(env, {
    id: 'acc_owner_a',
    email: 'a@nile.test',
    name: 'أحمد صابر',
    role: 'owner_admin',
    ownerId: ids.ownerA,
  });
  await insertAccount(env, {
    id: 'acc_owner_b',
    email: 'b@delta.test',
    name: 'منى عبد الله',
    role: 'owner_admin',
    ownerId: ids.ownerB,
  });
  await insertAccount(env, {
    id: 'acc_driver_a1',
    phone: '01000000001',
    name: 'محمود',
    role: 'driver',
    ownerId: ids.ownerA,
    driverId: ids.driverA1,
  });
  await insertAccount(env, {
    id: 'acc_driver_b1',
    phone: '01000000003',
    name: 'سيد',
    role: 'driver',
    ownerId: ids.ownerB,
    driverId: ids.driverB1,
  });
}

export function authed(token) {
  return { headers: { authorization: `Bearer ${token}` } };
}

export async function login(api, identifier, password = PASSWORD) {
  const response = await api('/api/auth/login', {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ identifier, password }),
  });
  if (response.status !== 200) throw new Error(`login failed for ${identifier}: ${response.status}`);
  return response.body.token;
}
