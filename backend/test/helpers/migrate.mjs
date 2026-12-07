/** Applies every migrations/*.sql file, in name order, to a D1 shim. */

import { readdirSync, readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const migrationsDir = join(dirname(fileURLToPath(import.meta.url)), '..', '..', 'migrations');

export function migrationFiles() {
  return readdirSync(migrationsDir)
    .filter((name) => name.endsWith('.sql'))
    .sort();
}

export function applyMigrations(d1) {
  for (const name of migrationFiles()) {
    d1.db.exec(readFileSync(join(migrationsDir, name), 'utf8'));
  }
  return migrationFiles();
}
