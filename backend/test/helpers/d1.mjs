/**
 * A small stand-in for the D1 binding, backed by SQLite in this process.
 *
 * The Worker only ever calls prepare().bind().all()/first()/run() and reads
 * meta.changes, so that is all this shim implements. It keeps the API tests
 * runnable with plain `node --test` and no extra dependency, and it runs the
 * same SQL against the same engine family that D1 uses.
 */

import { DatabaseSync } from 'node:sqlite';

class Statement {
  constructor(db, sql, params = []) {
    this.db = db;
    this.sql = sql;
    this.params = params;
  }

  bind(...params) {
    return new Statement(this.db, this.sql, params);
  }

  rows() {
    const prepared = this.db.prepare(this.sql);
    return prepared.all(...this.params).map((row) => ({ ...row }));
  }

  async all() {
    return { results: this.rows(), success: true, meta: {} };
  }

  async first(column) {
    const row = this.rows()[0] ?? null;
    if (column !== undefined) return row ? row[column] ?? null : null;
    return row;
  }

  async run() {
    const prepared = this.db.prepare(this.sql);
    const info = prepared.run(...this.params);
    return {
      success: true,
      results: [],
      meta: {
        changes: Number(info.changes ?? 0),
        last_row_id: Number(info.lastInsertRowid ?? 0),
      },
    };
  }

  async raw() {
    return this.rows().map((row) => Object.values(row));
  }
}

export function createD1(path = ':memory:') {
  const db = new DatabaseSync(path);
  db.exec('PRAGMA foreign_keys = ON');

  return {
    db,
    prepare(sql) {
      return new Statement(db, sql);
    },
    async batch(statements) {
      db.exec('BEGIN');
      try {
        const out = [];
        for (const statement of statements) out.push(await statement.run());
        db.exec('COMMIT');
        return out;
      } catch (error) {
        db.exec('ROLLBACK');
        throw error;
      }
    },
    async exec(sql) {
      db.exec(sql);
      return { count: 0, duration: 0 };
    },
    close() {
      db.close();
    },
  };
}
