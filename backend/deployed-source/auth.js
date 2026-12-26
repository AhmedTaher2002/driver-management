
var encoder = new TextEncoder();
function toHex(bytes) {
  return [...new Uint8Array(bytes)].map((b) => b.toString(16).padStart(2, "0")).join("");
}
__name(toHex, "toHex");
function fromHex(hex) {
  const clean = hex.length % 2 === 0 ? hex : `0${hex}`;
  const out = new Uint8Array(clean.length / 2);
  for (let i = 0; i < out.length; i += 1) {
    out[i] = Number.parseInt(clean.slice(i * 2, i * 2 + 2), 16);
  }
  return out;
}
__name(fromHex, "fromHex");
function randomHex(byteLength = 32) {
  const bytes = new Uint8Array(byteLength);
  crypto.getRandomValues(bytes);
  return toHex(bytes);
}
__name(randomHex, "randomHex");
async function sha256Hex(text) {
  const digest = await crypto.subtle.digest("SHA-256", encoder.encode(text));
  return toHex(digest);
}
__name(sha256Hex, "sha256Hex");
async function hashPassword(password, saltHex, iterations2) {
  const key = await crypto.subtle.importKey(
    "raw",
    encoder.encode(password),
    "PBKDF2",
    false,
    ["deriveBits"]
  );
  const bits = await crypto.subtle.deriveBits(
    { name: "PBKDF2", salt: fromHex(saltHex), iterations: iterations2, hash: "SHA-256" },
    key,
    256
  );
  return toHex(bits);
}
__name(hashPassword, "hashPassword");
var MAX_PBKDF2_ITERATIONS = 1e5;
function clampIterations(value, fallback = MAX_PBKDF2_ITERATIONS) {
  const parsed = Number(value);
  const wanted = Number.isFinite(parsed) && parsed > 0 ? Math.trunc(parsed) : fallback;
  return Math.min(wanted, MAX_PBKDF2_ITERATIONS);
}
__name(clampIterations, "clampIterations");
async function passwordRecord(password, iterations2 = MAX_PBKDF2_ITERATIONS) {
  const salt = randomHex(16);
  const count = clampIterations(iterations2);
  return {
    salt,
    iterations: count,
    hash: await hashPassword(password, salt, count)
  };
}
__name(passwordRecord, "passwordRecord");
function sameString(a, b) {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i += 1) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}
__name(sameString, "sameString");
async function verifyPassword(password, account) {
  const hash = await hashPassword(
    password,
    account.password_salt,
    account.password_iterations
  );
  return sameString(hash, account.password_hash);
}
__name(verifyPassword, "verifyPassword");
var USERNAME_PATTERN = /^[a-z0-9._]{3,40}$/;
function normalizeUsername(value) {
  return typeof value === "string" ? value.trim().toLowerCase() : "";
}
__name(normalizeUsername, "normalizeUsername");
var EMAIL_PATTERN = /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/;
function normalizeIdentifier(value) {
  if (typeof value !== "string") return "";
  const trimmed = value.trim();
  if (!trimmed) return "";
  if (trimmed.includes("@")) return trimmed.toLowerCase();
  const digits = trimmed.replace(/[^\d+]/g, "");
  if (digits.replace(/\D/g, "").length >= 6) return digits;
  return trimmed.toLowerCase();
}
__name(normalizeIdentifier, "normalizeIdentifier");
async function findAccountByIdentifier(env, identifier) {
  const id = normalizeIdentifier(identifier);
  if (!id) return null;
  return env.DB.prepare(
    `SELECT * FROM accounts
      WHERE active = 1 AND (username = ?1 OR email = ?1 OR phone = ?1)`
  ).bind(id).first();
}
__name(findAccountByIdentifier, "findAccountByIdentifier");
async function createSession(env, account, userAgent = null) {
  const token = randomHex(32);
  const now = Date.now();
  const ttlHours = Number(env.SESSION_TTL_HOURS ?? 720);
  await env.DB.prepare(
    `INSERT INTO sessions (id, account_id, token_hash, created_at, expires_at, user_agent)
     VALUES (?1, ?2, ?3, ?4, ?5, ?6)`
  ).bind(
    `ses_${randomHex(12)}`,
    account.id,
    await sha256Hex(token),
    now,
    now + ttlHours * 3600 * 1e3,
    userAgent
  ).run();
  return { token, expiresAt: now + ttlHours * 3600 * 1e3 };
}
__name(createSession, "createSession");
function bearerToken(request) {
  const header = request.headers.get("authorization") ?? "";
  const match = /^Bearer\s+(.+)$/i.exec(header.trim());
  return match ? match[1].trim() : null;
}
__name(bearerToken, "bearerToken");
async function accountFromRequest(env, request) {
  const token = bearerToken(request);
  if (!token) return null;
  const hash = await sha256Hex(token);
  const row = await env.DB.prepare(
    `SELECT a.* FROM sessions s
       JOIN accounts a ON a.id = s.account_id
      WHERE s.token_hash = ?1
        AND s.revoked_at IS NULL
        AND s.expires_at > ?2
        AND a.active = 1`
  ).bind(hash, Date.now()).first();
  return row ?? null;
}
__name(accountFromRequest, "accountFromRequest");
async function revokeSession(env, request) {
  const token = bearerToken(request);
  if (!token) return false;
  const result = await env.DB.prepare(
    "UPDATE sessions SET revoked_at = ?1 WHERE token_hash = ?2 AND revoked_at IS NULL"
  ).bind(Date.now(), await sha256Hex(token)).run();
  return (result.meta?.changes ?? 0) > 0;
}
__name(revokeSession, "revokeSession");
function publicAccount(account) {
  return {
    id: account.id,
    name: account.name,
    username: account.username ?? null,
    email: account.email,
    phone: account.phone,
    role: account.role,
    ownerId: account.owner_id,
    driverId: account.driver_id
  };
}
__name(publicAccount, "publicAccount");

