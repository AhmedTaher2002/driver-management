/**
 * Applies the photo retention rule to the R2 bucket.
 *
 *   node scripts/set-photo-lifecycle.mjs 30
 *   node scripts/set-photo-lifecycle.mjs 30 fleet-attachments
 *
 * The number of days is a deployment decision, not a constant in the code: put
 * the same value in PHOTO_RETENTION_DAYS in wrangler.toml so the Worker and the
 * bucket agree, then run this against the bucket. Deleting the objects is R2's
 * job - this only writes the rule.
 *
 * Removing the rule again:
 *   npx wrangler r2 bucket lifecycle remove fleet-attachments
 *
 * Needs CLOUDFLARE_API_TOKEN with R2: Edit.
 */

import { execFileSync } from 'node:child_process';

const days = Number(process.argv[2]);
const bucket = process.argv[3] ?? 'fleet-attachments';
const ruleName = 'fleet-photo-retention';

if (!Number.isInteger(days) || days < 1 || days > 3650) {
  console.error('usage: node scripts/set-photo-lifecycle.mjs <days 1-3650> [bucket]');
  process.exit(2);
}

function wrangler(args, { quiet = false } = {}) {
  return execFileSync('npx', ['wrangler', ...args], {
    stdio: quiet ? 'ignore' : 'inherit',
  });
}

// One rule per bucket is what this project needs, so clear any old rule first and
// then write the current one. A failure here (no rules yet) is expected.
try {
  wrangler(['r2', 'bucket', 'lifecycle', 'remove', bucket, '-y'], { quiet: true });
} catch {
  // no existing rule
}

wrangler([
  'r2',
  'bucket',
  'lifecycle',
  'add',
  bucket,
  ruleName,
  '',
  '--expire-days',
  String(days),
  '-y',
]);

console.log(
  `\nPhotos in ${bucket} now expire ${days} days after upload. ` +
    `Set PHOTO_RETENTION_DAYS = "${days}" in wrangler.toml so the two agree.`,
);
