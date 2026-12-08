import test from 'node:test';
import assert from 'node:assert/strict';

import { MAX_PBKDF2_ITERATIONS, clampIterations, passwordRecord } from '../src/auth.js';

// Workers' WebCrypto throws above 100000 iterations, so the count is clamped
// instead of being passed through to a runtime that would reject it.
test('iteration counts are clamped to the Workers ceiling', () => {
  assert.equal(MAX_PBKDF2_ITERATIONS, 100000);
  assert.equal(clampIterations(120000), 100000);
  assert.equal(clampIterations('2500'), 2500);
  assert.equal(clampIterations(undefined), 100000);
  assert.equal(clampIterations('nonsense'), 100000);
});

test('a password record stores the clamped count', async () => {
  const record = await passwordRecord('correct horse battery', 250000);
  assert.equal(record.iterations, 100000);
  assert.equal(record.hash.length, 64);
});
