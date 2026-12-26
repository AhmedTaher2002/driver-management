
var ROLES = {
  superAdmin: "super_admin",
  ownerAdmin: "owner_admin",
  driver: "driver"
};
var TENANT_COLUMNS = {
  owners: { owner: "id" },
  drivers: { owner: "owner_id", driver: "id" },
  vehicles: { owner: "owner_id", driver: "driver_id" },
  vehicleAssignments: { owner: "owner_id", driver: "driver_id" },
  trips: { owner: "owner_id", driver: "driver_id" },
  expenses: { owner: "owner_id", driver: "driver_id" },
  ledger: { owner: "owner_id", driver: "driver_id" },
  settlements: { owner: "owner_id", driver: "driver_id" },
  attachments: { owner: "owner_id" },
  audit: { owner: "owner_id" }
};
function tenantScope(account, table) {
  const columns = TENANT_COLUMNS[table] ?? { owner: "owner_id", driver: "driver_id" };
  if (account.role === ROLES.superAdmin) {
    if (table === "audit") return { sql: "owner_id IS NULL", params: [] };
    return { sql: "1 = 0", params: [] };
  }
  if (!account.owner_id) return { sql: "1 = 0", params: [] };
  if (account.role === ROLES.ownerAdmin) {
    return { sql: `${columns.owner} = ?`, params: [account.owner_id] };
  }
  const parts = [`${columns.owner} = ?`];
  const params = [account.owner_id];
  if (columns.driver) {
    parts.push(`${columns.driver} = ?`);
    params.push(account.driver_id);
  }
  return { sql: parts.join(" AND "), params };
}
__name(tenantScope, "tenantScope");
function buildWhere(scope, extra = []) {
  const clauses = [scope.sql];
  const params = [...scope.params];
  for (const filter of extra) {
    if (!filter || !filter.sql) continue;
    clauses.push(filter.sql);
    params.push(...filter.params);
  }
  return { sql: clauses.join(" AND "), params };
}
__name(buildWhere, "buildWhere");
function canReadAudit(account) {
  return account.role === ROLES.superAdmin || account.role === ROLES.ownerAdmin;
}
__name(canReadAudit, "canReadAudit");

