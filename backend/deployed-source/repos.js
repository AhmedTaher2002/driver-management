
var vehicleRow = /* @__PURE__ */ __name((row) => ({
  id: row.id,
  ownerId: row.owner_id,
  plate: row.plate,
  name: row.name,
  brand: row.brand,
  model: row.model,
  driverId: row.driver_id,
  active: row.active === 1,
  updatedAt: row.updated_at,
  version: row.version
}), "vehicleRow");
var driverRow = /* @__PURE__ */ __name((row) => ({
  id: row.id,
  ownerId: row.owner_id,
  name: row.name,
  phone: row.phone,
  licence: row.licence,
  active: row.active === 1,
  updatedAt: row.updated_at,
  version: row.version
}), "driverRow");
var tripRow = /* @__PURE__ */ __name((row) => ({
  id: row.id,
  ownerId: row.owner_id,
  vehicleId: row.vehicle_id,
  driverId: row.driver_id,
  number: row.number,
  source: row.source,
  from: row.loading_location,
  to: row.unloading_location,
  startTime: row.start_time,
  endTime: row.end_time,
  distanceM: row.distance_m,
  priceMinor: row.price_minor,
  commissionMinor: row.commission_minor,
  currency: row.currency,
  status: row.status,
  settledAt: row.settled_at,
  updatedAt: row.updated_at,
  version: row.version
}), "tripRow");
var expenseRow = /* @__PURE__ */ __name((row) => ({
  id: row.id,
  ownerId: row.owner_id,
  tripId: row.trip_id,
  driverId: row.driver_id,
  vehicleId: row.vehicle_id,
  category: row.category,
  amountMinor: row.amount_minor,
  currency: row.currency,
  description: row.description,
  expenseDate: row.expense_date,
  // A small JPEG the phone sent with the row; the full-size photo stays on the phone.
  thumbnail: row.thumbnail_b64 ?? null,
  approvalStatus: row.approval_status,
  reviewedAt: row.reviewed_at,
  updatedAt: row.updated_at,
  version: row.version
}), "expenseRow");
var ledgerRow = /* @__PURE__ */ __name((row) => ({
  id: row.id,
  driverId: row.driver_id,
  tripId: row.trip_id,
  type: row.type,
  amountMinor: row.amount_minor,
  currency: row.currency,
  note: row.note,
  status: row.status,
  occurredAt: row.occurred_at
}), "ledgerRow");
var settlementRow = /* @__PURE__ */ __name((row) => ({
  id: row.id,
  ownerId: row.owner_id,
  driverId: row.driver_id,
  vehicleId: row.vehicle_id,
  periodStart: row.period_start,
  periodEnd: row.period_end,
  netMinor: row.net_minor,
  currency: row.currency,
  status: row.status,
  updatedAt: row.updated_at,
  version: row.version
}), "settlementRow");
async function listVehicles(env, account, { active } = {}) {
  const extra = [];
  if (active === true || active === false) {
    extra.push({ sql: "active = ?", params: [active ? 1 : 0] });
  }
  const where = buildWhere(tenantScope(account, "vehicles"), extra);
  const { results } = await env.DB.prepare(
    `SELECT * FROM vehicles WHERE ${where.sql} ORDER BY name, plate`
  ).bind(...where.params).all();
  return results.map(vehicleRow);
}
__name(listVehicles, "listVehicles");
async function getVehicle(env, account, id) {
  const where = buildWhere(tenantScope(account, "vehicles"), [
    { sql: "id = ?", params: [id] }
  ]);
  const row = await env.DB.prepare(
    `SELECT * FROM vehicles WHERE ${where.sql}`
  ).bind(...where.params).first();
  return row ? vehicleRow(row) : null;
}
__name(getVehicle, "getVehicle");
async function listDrivers(env, account, { active } = {}) {
  const extra = [];
  if (active === true || active === false) {
    extra.push({ sql: "active = ?", params: [active ? 1 : 0] });
  }
  const where = buildWhere(tenantScope(account, "drivers"), extra);
  const { results } = await env.DB.prepare(
    `SELECT * FROM drivers WHERE ${where.sql} ORDER BY name`
  ).bind(...where.params).all();
  return results.map(driverRow);
}
__name(listDrivers, "listDrivers");
async function getDriver(env, account, id) {
  const where = buildWhere(tenantScope(account, "drivers"), [
    { sql: "id = ?", params: [id] }
  ]);
  const row = await env.DB.prepare(`SELECT * FROM drivers WHERE ${where.sql}`).bind(...where.params).first();
  return row ? driverRow(row) : null;
}
__name(getDriver, "getDriver");
function periodFilters(from, to, column) {
  const extra = [];
  if (Number.isFinite(from)) extra.push({ sql: `${column} >= ?`, params: [from] });
  if (Number.isFinite(to)) extra.push({ sql: `${column} <= ?`, params: [to] });
  return extra;
}
__name(periodFilters, "periodFilters");
async function listTrips(env, account, query2 = {}) {
  const extra = periodFilters(query2.from, query2.to, "start_time");
  extra.push({ sql: "deleted_at IS NULL", params: [] });
  if (query2.status) extra.push({ sql: "status = ?", params: [query2.status] });
  if (query2.vehicleId) extra.push({ sql: "vehicle_id = ?", params: [query2.vehicleId] });
  if (query2.driverId) extra.push({ sql: "driver_id = ?", params: [query2.driverId] });
  const where = buildWhere(tenantScope(account, "trips"), extra);
  const limit = Math.min(Number(query2.limit) || 200, 500);
  const { results } = await env.DB.prepare(
    `SELECT * FROM trips WHERE ${where.sql} ORDER BY start_time DESC LIMIT ?`
  ).bind(...where.params, limit).all();
  return results.map(tripRow);
}
__name(listTrips, "listTrips");
async function getTrip(env, account, id) {
  const where = buildWhere(tenantScope(account, "trips"), [
    { sql: "id = ?", params: [id] },
    { sql: "deleted_at IS NULL", params: [] }
  ]);
  const row = await env.DB.prepare(`SELECT * FROM trips WHERE ${where.sql}`).bind(...where.params).first();
  return row ? tripRow(row) : null;
}
__name(getTrip, "getTrip");
async function listExpenses(env, account, query2 = {}) {
  const extra = periodFilters(query2.from, query2.to, "expense_date");
  extra.push({ sql: "deleted_at IS NULL", params: [] });
  if (query2.status) extra.push({ sql: "approval_status = ?", params: [query2.status] });
  if (query2.vehicleId) extra.push({ sql: "vehicle_id = ?", params: [query2.vehicleId] });
  if (query2.driverId) extra.push({ sql: "driver_id = ?", params: [query2.driverId] });
  const where = buildWhere(tenantScope(account, "expenses"), extra);
  const limit = Math.min(Number(query2.limit) || 200, 500);
  const { results } = await env.DB.prepare(
    `SELECT * FROM expenses WHERE ${where.sql} ORDER BY expense_date DESC LIMIT ?`
  ).bind(...where.params, limit).all();
  return results.map(expenseRow);
}
__name(listExpenses, "listExpenses");
async function getDriverLedger(env, account, driverId, query2 = {}) {
  const driver = await getDriver(env, account, driverId);
  if (!driver) return null;
  const extra = [{ sql: "driver_id = ?", params: [driverId] }];
  extra.push(...periodFilters(query2.from, query2.to, "occurred_at"));
  const where = buildWhere(tenantScope(account, "ledger"), extra);
  const { results } = await env.DB.prepare(
    `SELECT * FROM financial_transactions WHERE ${where.sql} ORDER BY occurred_at, created_at`
  ).bind(...where.params).all();
  const transactions = results.map(ledgerRow);
  const totals = {
    commission: 0,
    bonus: 0,
    advance: 0,
    deduction: 0,
    payment: 0,
    net: 0
  };
  for (const row of transactions) {
    if (row.status === "rejected") continue;
    totals[row.type] += row.amountMinor;
  }
  totals.net = totals.commission + totals.bonus - totals.advance - totals.deduction - totals.payment;
  return { driver, transactions, totals };
}
__name(getDriverLedger, "getDriverLedger");
async function listSettlements(env, account, query2 = {}) {
  const extra = [];
  if (query2.driverId) extra.push({ sql: "driver_id = ?", params: [query2.driverId] });
  if (query2.status) extra.push({ sql: "status = ?", params: [query2.status] });
  const where = buildWhere(tenantScope(account, "settlements"), extra);
  const { results } = await env.DB.prepare(
    `SELECT * FROM statement_settlements WHERE ${where.sql} ORDER BY period_start DESC LIMIT 200`
  ).bind(...where.params).all();
  return results.map(settlementRow);
}
__name(listSettlements, "listSettlements");
async function getSettlement(env, account, id) {
  const where = buildWhere(tenantScope(account, "settlements"), [
    { sql: "id = ?", params: [id] }
  ]);
  const row = await env.DB.prepare(
    `SELECT * FROM statement_settlements WHERE ${where.sql}`
  ).bind(...where.params).first();
  if (!row) return null;
  const { results } = await env.DB.prepare(
    `SELECT * FROM statement_settlement_events WHERE settlement_id = ? ORDER BY occurred_at`
  ).bind(id).all();
  return {
    ...settlementRow(row),
    events: results.map((event) => ({
      id: event.id,
      action: event.action,
      note: event.note,
      actorAccountId: event.actor_account_id,
      occurredAt: event.occurred_at
    }))
  };
}
__name(getSettlement, "getSettlement");
async function listAudit(env, account, query2 = {}) {
  const where = buildWhere(tenantScope(account, "audit"), []);
  const limit = Math.min(Number(query2.limit) || 100, 500);
  const { results } = await env.DB.prepare(
    `SELECT * FROM audit_logs WHERE ${where.sql} ORDER BY occurred_at DESC LIMIT ?`
  ).bind(...where.params, limit).all();
  return results.map((row) => ({
    id: row.id,
    ownerId: row.owner_id,
    actorAccountId: row.actor_account_id,
    action: row.action,
    entityType: row.entity_type,
    entityId: row.entity_id,
    occurredAt: row.occurred_at
  }));
}
__name(listAudit, "listAudit");
async function writeAudit(env, entry) {
  await env.DB.prepare(
    `INSERT INTO audit_logs (id, owner_id, actor_account_id, action, entity_type, entity_id, detail_json, occurred_at)
     VALUES (?, ?, ?, ?, ?, ?, ?, ?)`
  ).bind(
    entry.id,
    entry.ownerId ?? null,
    entry.actorAccountId ?? null,
    entry.action,
    entry.entityType,
    entry.entityId ?? null,
    entry.detail ? JSON.stringify(entry.detail) : null,
    entry.occurredAt ?? Date.now()
  ).run();
}
__name(writeAudit, "writeAudit");

