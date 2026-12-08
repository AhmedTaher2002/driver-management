/**
 * Tenant scoping. This is the only place that decides which rows an account may
 * read, and every query in repos.js goes through it:
 *
 *   super_admin  → platform rows only (audit of administration actions); an
 *                  owner's operational rows are never his to read
 *   owner_admin  → only rows whose owner_id is his
 *   driver       → only his own rows, inside his owner's tenant
 *
 * The filter is SQL, applied by the database, not a check in the UI.
 */

export const ROLES = {
  superAdmin: 'super_admin',
  ownerAdmin: 'owner_admin',
  driver: 'driver',
};

/** Columns that carry the tenant on a given table. */
export const TENANT_COLUMNS = {
  owners: { owner: 'id' },
  drivers: { owner: 'owner_id', driver: 'id' },
  vehicles: { owner: 'owner_id', driver: 'driver_id' },
  vehicleAssignments: { owner: 'owner_id', driver: 'driver_id' },
  trips: { owner: 'owner_id', driver: 'driver_id' },
  expenses: { owner: 'owner_id', driver: 'driver_id' },
  ledger: { owner: 'owner_id', driver: 'driver_id' },
  settlements: { owner: 'owner_id', driver: 'driver_id' },
  attachments: { owner: 'owner_id' },
  audit: { owner: 'owner_id' },
};

/**
 * `{ sql, params }` for one table. A driver's rows are always narrowed by both
 * his owner and himself, so a bad driver_id in a token can never widen it.
 */
export function tenantScope(account, table) {
  const columns = TENANT_COLUMNS[table] ?? { owner: 'owner_id', driver: 'driver_id' };
  if (account.role === ROLES.superAdmin) {
    // Administration, not operations: the super admin's own audit trail is the
    // only thing here he may read, and it belongs to no owner.
    if (table === 'audit') return { sql: 'owner_id IS NULL', params: [] };
    return { sql: '1 = 0', params: [] };
  }
  if (!account.owner_id) return { sql: '1 = 0', params: [] };
  if (account.role === ROLES.ownerAdmin) {
    return { sql: `${columns.owner} = ?`, params: [account.owner_id] };
  }
  const parts = [`${columns.owner} = ?`];
  const params = [account.owner_id];
  if (columns.driver) {
    parts.push(`${columns.driver} = ?`);
    params.push(account.driver_id);
  }
  return { sql: parts.join(' AND '), params };
}

/** Builds `WHERE a AND b AND ...` plus the matching bind list. */
export function buildWhere(scope, extra = []) {
  const clauses = [scope.sql];
  const params = [...scope.params];
  for (const filter of extra) {
    if (!filter || !filter.sql) continue;
    clauses.push(filter.sql);
    params.push(...filter.params);
  }
  return { sql: clauses.join(' AND '), params };
}

/** 403 for the parts of the API only a super admin or an owner may see. */
export function canReadAudit(account) {
  return account.role === ROLES.superAdmin || account.role === ROLES.ownerAdmin;
}
