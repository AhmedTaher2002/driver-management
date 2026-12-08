/**
 * The one-time page for setting a password.
 *
 *   GET  /reset?token=...   two password fields: the new one and its confirmation
 *   POST /reset            stores the hash of the new password, once
 *
 * Same shape and style as the setup page, for the same reason: the person who
 * owns the account types his own password on his own phone instead of an agent
 * inventing one. A link is created out of band (`scripts/make-reset-link.mjs`)
 * and only its SHA-256 is stored, so the database alone cannot open the page.
 *
 * The link names one account and can only change that account's password. It
 * cannot create an account, cannot move the link to another account (there is no
 * field for it), and cannot touch the name, the phone login or the role. It
 * expires on its own, and the first successful submit closes it for good: after
 * that, GET and POST both answer the same «الصفحة مش متاحة» page as setup.
 */

import { passwordRecord } from './auth.js';
import { writeAudit } from './repos.js';
import { PAGE_MIN_PASSWORD, iterations } from './setup.js';
import {
  escapeHtml,
  html,
  layout,
  unavailablePage,
} from './setup_page.js';

/** How long a fresh link lives. Short on purpose: it is sent by chat. */
export const DEFAULT_TTL_MINUTES = 60;

function ttlMinutes(env) {
  const parsed = Number(env?.RESET_TTL_MINUTES);
  if (!Number.isFinite(parsed) || parsed <= 0) return DEFAULT_TTL_MINUTES;
  return Math.trunc(parsed);
}

/** The live, unused link row for this token, or null. */
export async function liveReset(env, token) {
  const given = typeof token === 'string' ? token.trim() : '';
  if (!given || given.length < 16) return null;
  const hash = await sha256(given);
  try {
    const row = await env.DB.prepare(
      `SELECT token_hash, account_id, expires_at
         FROM password_resets
        WHERE token_hash = ?1 AND used_at IS NULL AND expires_at > ?2`,
    )
      .bind(hash, Date.now())
      .first();
    if (!row) return null;
    const account = await env.DB.prepare(
      'SELECT id, name, phone, email, role, owner_id, active FROM accounts WHERE id = ?1',
    )
      .bind(row.account_id)
      .first();
    if (!account || Number(account.active) !== 1) return null;
    return { tokenHash: row.token_hash, expiresAt: row.expires_at, account };
  } catch {
    // No table yet on an older database: the page is simply not available.
    return null;
  }
}

async function sha256(text) {
  const digest = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(text));
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, '0')).join('');
}

function field(name, label, { value = '', error = null, type = 'password' } = {}) {
  return `
    <label>${label}
      <input name="${name}" type="${type}" value="${escapeHtml(value)}" required>
      ${error ? `<span class="err">${escapeHtml(error)}</span>` : ''}
    </label>`;
}

function formPage(token, { errors = {} } = {}, status = 200) {
  return html(
    layout(
      'باسورد جديد',
      `<main class="card">
  <div class="brand">🚚</div>
  <h1>باسورد جديد</h1>
  <p class="sub">اكتب الباسورد الجديد مرتين. اللينك ده بيشتغل مرة واحدة بس وبعد كدا بيقفل.</p>
  <form method="post" action="/reset">
    <input type="hidden" name="token" value="${escapeHtml(token)}">
    ${field('password', 'الباسورد الجديد', { error: errors.password })}
    ${field('confirm', 'تأكيد الباسورد', { error: errors.confirm })}
    <button type="submit">حفظ الباسورد</button>
  </form>
  <p class="foot">${PAGE_MIN_PASSWORD} حروف على الأقل. متشاركش اللينك ده مع حد.</p>
</main>`,
    ),
    status,
  );
}

function successPage(account) {
  const who = account.phone ?? account.email ?? '';
  return html(
    layout(
      'تم تغيير الباسورد',
      `<main class="card">
  <div class="ok">✅</div>
  <h1>تم تغيير الباسورد</h1>
  <p class="sub">تقدر تسجّل دخول دلوقتي بالباسورد الجديد. اللينك ده اتقفل خلاص ومش هتشتغل تاني.</p>
  <label>تسجيل الدخول
    <input value="${escapeHtml(who)}" dir="ltr" readonly>
  </label>
  <p class="foot">افتح التطبيق أو صفحة الويب وسجّل بنفس الرقم والباسورد اللي كتبتهم.</p>
</main>`,
    ),
  );
}

async function formBody(request) {
  try {
    return await request.formData();
  } catch {
    return null;
  }
}

/** Claims the link: exactly one request can flip `used_at`, and it wins. */
async function claim(env, tokenHash) {
  const result = await env.DB.prepare(
    'UPDATE password_resets SET used_at = ?1 WHERE token_hash = ?2 AND used_at IS NULL AND expires_at > ?3',
  )
    .bind(Date.now(), tokenHash, Date.now())
    .run();
  return (result?.meta?.changes ?? 0) === 1;
}

/**
 * Sets one account's password from a live link. Returns
 * `{ ok: true, account }` or `{ error: 'unavailable' | 'too_short' | 'mismatch' | 'save_failed' }`.
 * Every other column of the account is left exactly as it was.
 */
export async function applyReset(env, { token, password, confirm }) {
  const live = await liveReset(env, token);
  if (!live) return { error: 'unavailable' };

  const secret = typeof password === 'string' ? password : '';
  const again = typeof confirm === 'string' ? confirm : '';
  if (secret.length < PAGE_MIN_PASSWORD) return { error: 'too_short' };
  if (again !== secret) return { error: 'mismatch' };

  if (!(await claim(env, live.tokenHash))) return { error: 'unavailable' };

  const record = await passwordRecord(secret, iterations(env));
  const result = await env.DB.prepare(
    `UPDATE accounts
        SET password_hash = ?1, password_salt = ?2, password_iterations = ?3, updated_at = ?4
      WHERE id = ?5`,
  )
    .bind(record.hash, record.salt, record.iterations, Date.now(), live.account.id)
    .run();
  if ((result?.meta?.changes ?? 0) !== 1) return { error: 'save_failed' };

  // Any other link for this account dies with this one.
  await env.DB.prepare(
    'DELETE FROM password_resets WHERE account_id = ?1 AND used_at IS NULL',
  )
    .bind(live.account.id)
    .run();

  await writeAudit(env, {
    id: `aud_${crypto.randomUUID()}`,
    ownerId: live.account.owner_id ?? null,
    actorAccountId: live.account.id,
    action: 'account.password_reset',
    entityType: 'account',
    entityId: live.account.id,
    detail: { via: 'reset_link' },
  });

  return { ok: true, account: live.account };
}

/** GET and POST /reset. */
export async function handleResetPage(env, request) {
  if (request.method === 'GET') {
    const given = new URL(request.url).searchParams.get('token') ?? '';
    const live = await liveReset(env, given);
    if (!live) return unavailablePage();
    return formPage(given);
  }

  if (request.method !== 'POST') return unavailablePage();

  const form = await formBody(request);
  const token = typeof form?.get('token') === 'string' ? form.get('token') : '';
  const password = String(form?.get('password') ?? '');
  const confirm = String(form?.get('confirm') ?? '');

  // A dead or unknown link answers the same page for every reason.
  if (!(await liveReset(env, token))) return unavailablePage();

  const result = await applyReset(env, { token, password, confirm });
  if (result.ok) return successPage(result.account);
  if (result.error === 'too_short') {
    return formPage(
      token,
      { errors: { password: `الباسورد ${PAGE_MIN_PASSWORD} حروف على الأقل.` } },
      400,
    );
  }
  if (result.error === 'mismatch') {
    return formPage(token, { errors: { confirm: 'الباسورد مش زي التأكيد.' } }, 400);
  }
  if (result.error === 'save_failed') {
    return formPage(token, { errors: { password: 'مش عارفين نحفظ الباسورد. جرّب تاني.' } }, 400);
  }
  return unavailablePage();
}
