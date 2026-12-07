/**
 * A device client for the sync tests: its own SQLite database as the primary
 * store, an outbox for what still has to reach the server, and a cursor for what
 * it has pulled. It talks to the Worker over real requests, the same way a phone
 * would, so the test exercises the API and not a shortcut around it.
 *
 * `online` is the connection switch: while it is false, `sync()` refuses to run
 * and the entries stay in the outbox, exactly like a phone in a dead zone.
 */

import { randomUUID } from 'node:crypto';
import { DatabaseSync } from 'node:sqlite';

export class DeviceClient {
  constructor({ name, deviceId, token, api }) {
    this.name = name;
    this.deviceId = deviceId;
    this.token = token;
    this.api = api;
    this.online = true;
    this.conflicts = 0;
    this.lastPush = null;
    this.lastPull = null;
    this.db = new DatabaseSync(':memory:');
    this.db.exec(`
      CREATE TABLE local_rows (
        entity TEXT NOT NULL,
        client_id TEXT NOT NULL,
        server_id TEXT,
        payload TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        deleted_at INTEGER,
        PRIMARY KEY (entity, client_id)
      );
      CREATE TABLE outbox (
        client_id TEXT PRIMARY KEY,
        entity TEXT NOT NULL,
        op TEXT NOT NULL,
        payload TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        attempts INTEGER NOT NULL DEFAULT 0,
        last_error TEXT
      );
      CREATE TABLE sync_state (key TEXT PRIMARY KEY, value TEXT NOT NULL);
    `);
  }

  request(path, init = {}) {
    return this.api(path, {
      ...init,
      headers: {
        'content-type': 'application/json',
        authorization: `Bearer ${this.token}`,
        ...(init.headers ?? {}),
      },
    });
  }

  state(key) {
    const row = this.db.prepare('SELECT value FROM sync_state WHERE key = ?').get(key);
    return row ? JSON.parse(row.value) : null;
  }

  setState(key, value) {
    this.db
      .prepare(
        `INSERT INTO sync_state (key, value) VALUES (?, ?)
         ON CONFLICT (key) DO UPDATE SET value = excluded.value`,
      )
      .run(key, JSON.stringify(value));
  }

  recordTrip(payload) {
    return this.#record('trip', payload);
  }

  recordExpense(payload) {
    return this.#record('expense', payload);
  }

  #record(entity, payload) {
    const clientId = `c_${randomUUID()}`;
    const now = Date.now();
    this.db
      .prepare(
        `INSERT INTO local_rows (entity, client_id, server_id, payload, created_at, updated_at, deleted_at)
         VALUES (?, ?, NULL, ?, ?, ?, NULL)`,
      )
      .run(entity, clientId, JSON.stringify(payload), now, now);
    this.db
      .prepare(
        `INSERT INTO outbox (client_id, entity, op, payload, created_at, attempts)
         VALUES (?, ?, 'upsert', ?, ?, 0)`,
      )
      .run(clientId, entity, JSON.stringify(payload), now);
    return clientId;
  }

  pendingCount() {
    return Number(this.db.prepare('SELECT count(*) AS n FROM outbox').get().n);
  }

  pending() {
    return this.db.prepare('SELECT * FROM outbox ORDER BY created_at').all();
  }

  rows(entity) {
    return this.db
      .prepare('SELECT * FROM local_rows WHERE entity = ? AND deleted_at IS NULL ORDER BY created_at')
      .all(entity)
      .map((row) => ({
        ...JSON.parse(row.payload),
        serverId: row.server_id,
        clientId: row.client_id,
      }));
  }

  trips() {
    return this.rows('trip');
  }

  expenses() {
    return this.rows('expense');
  }

  async sync() {
    if (!this.online) throw new Error(`${this.name} has no connection`);
    await this.#push();
    await this.#pull();
    return { pushed: this.lastPush?.results ?? [], pulled: this.lastPull?.changes ?? [] };
  }

  async #push() {
    for (let round = 0; round < 10; round += 1) {
      const entries = this.db.prepare('SELECT * FROM outbox ORDER BY created_at LIMIT 50').all();
      if (!entries.length) {
        this.lastPush ??= { results: [] };
        return;
      }
      const response = await this.request('/api/sync/push', {
        method: 'POST',
        body: JSON.stringify({
          deviceId: this.deviceId,
          deviceLabel: this.name,
          entries: entries.map((row) => ({
            clientId: row.client_id,
            entity: row.entity,
            op: row.op,
            clientUpdatedAt: row.created_at,
            payload: JSON.parse(row.payload),
          })),
        }),
      });
      if (response.status !== 200) {
        throw new Error(`${this.name}: push answered ${response.status} ${JSON.stringify(response.body)}`);
      }
      this.lastPush = response.body;

      let progress = false;
      for (const result of response.body.results) {
        const entry = entries.find((row) => row.client_id === result.clientId);
        if (!entry) continue;
        if (result.status === 'applied' || result.status === 'duplicate') {
          this.db
            .prepare(
              'UPDATE local_rows SET server_id = ?, payload = ?, updated_at = ? WHERE entity = ? AND client_id = ?',
            )
            .run(
              result.serverId,
              JSON.stringify(result.row ?? JSON.parse(entry.payload)),
              Date.now(),
              entry.entity,
              entry.client_id,
            );
          this.db.prepare('DELETE FROM outbox WHERE client_id = ?').run(entry.client_id);
          progress = true;
        } else if (result.status === 'stale') {
          // The server already had a newer edit: the server row wins.
          this.conflicts += 1;
          this.db
            .prepare('UPDATE local_rows SET payload = ?, updated_at = ? WHERE entity = ? AND client_id = ?')
            .run(JSON.stringify(result.row), Date.now(), entry.entity, entry.client_id);
          this.db.prepare('DELETE FROM outbox WHERE client_id = ?').run(entry.client_id);
          progress = true;
        } else {
          this.db
            .prepare('UPDATE outbox SET attempts = attempts + 1, last_error = ? WHERE client_id = ?')
            .run(result.error ?? 'rejected', entry.client_id);
        }
      }
      if (!progress) return;
    }
  }

  async #pull() {
    for (let round = 0; round < 20; round += 1) {
      const since = this.state('cursor') ?? 0;
      const response = await this.request(`/api/sync/changes?since=${since}`);
      if (response.status !== 200) {
        throw new Error(`${this.name}: pull answered ${response.status} ${JSON.stringify(response.body)}`);
      }
      this.lastPull = response.body;
      this.#apply(response.body.changes ?? []);
      this.setState('cursor', response.body.cursor);
      if (!response.body.hasMore) return;
    }
  }

  #apply(changes) {
    for (const change of changes) {
      if (change.op === 'delete') {
        this.db
          .prepare('UPDATE local_rows SET deleted_at = ? WHERE entity = ? AND server_id = ?')
          .run(Date.now(), change.entity, change.rowId);
        continue;
      }
      if (!change.row) continue;
      const existing = this.db
        .prepare('SELECT client_id FROM local_rows WHERE entity = ? AND server_id = ?')
        .get(change.entity, change.rowId);
      if (existing) {
        this.db
          .prepare('UPDATE local_rows SET payload = ?, updated_at = ? WHERE entity = ? AND server_id = ?')
          .run(JSON.stringify(change.row), Date.now(), change.entity, change.rowId);
      } else {
        this.db
          .prepare(
            `INSERT INTO local_rows (entity, client_id, server_id, payload, created_at, updated_at, deleted_at)
             VALUES (?, ?, ?, ?, ?, ?, NULL)`,
          )
          .run(change.entity, `srv_${change.rowId}`, change.rowId, JSON.stringify(change.row), Date.now(), Date.now());
      }
    }
  }
}
