/**
 * Logins, sessions and the account shape the API hands out.
 *
 * Passwords are PBKDF2-SHA256 with a per-account salt; only the salt, the
 * iteration count and the hash are stored. A session is a row in D1 holding the
 * SHA-256 of the bearer token, so revoking it takes effect on the next request.
 */

const encoder = new TextEncoder();

export function toHex(bytes) {
  return [...new Uint8Array(bytes)].map((b) => b.toString(16).padStart(2, '0')).join('');
}

export function fromHex(hex) {
  const clean = hex.length % 2 === 0 ? hex : `0${hex}`;
  const out = new Uint8Array(clean.length / 2);
  for (let i = 0; i < out.length; i += 1) {
    out[i] = Number.parseInt(clean.slice(i * 2, i * 2 + 2), 16);
  }
  return out;
}

export function randomHex(byteLength = 32) {
  const bytes = new Uint8Array(byteLength);
  crypto.getRandomValues(bytes);
  return toHex(bytes);
}

export async function sha256Hex(text) {
  const digest = await crypto.subtle.digest('SHA-256', encoder.encode(text));
  return toHex(digest);
}

export async function hashPassword(password, saltHex, iterations) {
  const key = await crypto.subtle.importKey(
    'raw',
    encoder.encode(password),
    'PBKDF2',
    false,
    ['deriveBits'],
  );
  const bits = await crypto.subtle.deriveBits(
    { name: 'PBKDF2', salt: fromHex(saltHex), iterations, hash: 'SHA-256' },
    key,
    256,
  );
  return toHex(bits);
}

/**
 * Cloudflare Workers' WebCrypto refuses PBKDF2 above 100000 iterations
 * (NotSupportedError: "iteration counts above 100000 are not supported"), so
 * that is the ceiling here. The configured count is clamped to it.
 */
export const MAX_PBKDF2_ITERATIONS = 100000;

export function clampIterations(value, fallback = MAX_PBKDF2_ITERATIONS) {
  const parsed = Number(value);
  const wanted = Number.isFinite(parsed) && parsed > 0 ? Math.trunc(parsed) : fallback;
  return Math.min(wanted, MAX_PBKDF2_ITERATIONS);
}

/** Salt + hash for a new password. */
export async function passwordRecord(password, iterations = MAX_PBKDF2_ITERATIONS) {
  const salt = randomHex(16);
  const count = clampIterations(iterations);
  return {
    salt,
    iterations: count,
    hash: await hashPassword(password, salt, count),
  };
}

function sameString(a, b) {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i += 1) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

export async function verifyPassword(password, account) {
  const hash = await hashPassword(
    password,
    account.password_salt,
    account.password_iterations,
  );
  return sameString(hash, account.password_hash);
}

/** A username: lower-cased, 3 to 40 of letters, digits, dot and underscore. */
export const USERNAME_PATTERN = /^[a-z0-9._]{3,40}$/;

export function normalizeUsername(value) {
  return typeof value === 'string' ? value.trim().toLowerCase() : '';
}

export const EMAIL_PATTERN = /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/;

/**
 * One string that may be a username, an email or a phone number, reduced to the
 * form the database stores: an email or username lower-cased, a phone by its
 * digits. Anything with six or more digits and no "@" is treated as a phone, so
 * the numbers people already registered keep working.
 */
export function normalizeIdentifier(value) {
  if (typeof value !== 'string') return '';
  const trimmed = value.trim();
  if (!trimmed) return '';
  if (trimmed.includes('@')) return trimmed.toLowerCase();
  const digits = trimmed.replace(/[^\d+]/g, '');
  if (digits.replace(/\D/g, '').length >= 6) return digits;
  return trimmed.toLowerCase();
}

/** The account behind any of the three identifiers, or null. */
export async function findAccountByIdentifier(env, identifier) {
  const id = normalizeIdentifier(identifier);
  if (!id) return null;
  return env.DB.prepare(
    `SELECT * FROM accounts
      WHERE active = 1 AND (username = ?1 OR email = ?1 OR phone = ?1)`,
  )
    .bind(id)
    .first();
}

export async function createSession(env, account, userAgent = null) {
  const token = randomHex(32);
  const now = Date.now();
  const ttlHours = Number(env.SESSION_TTL_HOURS ?? 720);
  await env.DB.prepare(
    `INSERT INTO sessions (id, account_id, token_hash, created_at, expires_at, user_agent)
     VALUES (?1, ?2, ?3, ?4, ?5, ?6)`,
  )
    .bind(
      `ses_${randomHex(12)}`,
      account.id,
      await sha256Hex(token),
      now,
      now + ttlHours * 3600 * 1000,
      userAgent,
    )
    .run();
  return { token, expiresAt: now + ttlHours * 3600 * 1000 };
}

function bearerToken(request) {
  const header = request.headers.get('authorization') ?? '';
  const match = /^Bearer\s+(.+)$/i.exec(header.trim());
  return match ? match[1].trim() : null;
}

/** The signed-in account, or null. Expired and revoked sessions are ignored. */
export async function accountFromRequest(env, request) {
  const token = bearerToken(request);
  if (!token) return null;
  const hash = await sha256Hex(token);
  const row = await env.DB.prepare(
    `SELECT a.* FROM sessions s
       JOIN accounts a ON a.id = s.account_id
      WHERE s.token_hash = ?1
        AND s.revoked_at IS NULL
        AND s.expires_at > ?2
        AND a.active = 1`,
  )
    .bind(hash, Date.now())
    .first();
  return row ?? null;
}

export async function revokeSession(env, request) {
  const token = bearerToken(request);
  if (!token) return false;
  const result = await env.DB.prepare(
    'UPDATE sessions SET revoked_at = ?1 WHERE token_hash = ?2 AND revoked_at IS NULL',
  )
    .bind(Date.now(), await sha256Hex(token))
    .run();
  return (result.meta?.changes ?? 0) > 0;
}

/** What the client is told about the signed-in account. */
export function publicAccount(account) {
  return {
    id: account.id,
    name: account.name,
    username: account.username ?? null,
    email: account.email,
    phone: account.phone,
    role: account.role,
    ownerId: account.owner_id,
    driverId: account.driver_id,
  };
}
