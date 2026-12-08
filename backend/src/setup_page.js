/**
 * The first-run setup page, opened in a phone browser.
 *
 *   GET  /setup?token=...   the form
 *   POST /setup            creates the super admin, once
 *
 * It exists because the person who owns this deployment should type his own
 * account in himself, on his own phone, instead of an agent inventing a password
 * for him. The rules are the JSON endpoint's rules: the SETUP_TOKEN secret, one
 * super admin, and then closed for good (see `setup_state`).
 *
 * Anything other than a live, unused, correctly-tokened page answers the same
 * plain «الصفحة مش متاحة» page: no field, no hint about why.
 */

import {
  EMAIL_PATTERN,
  USERNAME_PATTERN,
  normalizeUsername,
} from './auth.js';
import {
  PAGE_MIN_PASSWORD,
  createFirstSuperAdmin,
  isSetupClosed,
  sameSecret,
} from './setup.js';

export const UNAVAILABLE = 'الصفحة مش متاحة';

export function escapeHtml(value) {
  return String(value ?? '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

export function html(body, status = 200) {
  return new Response(body, {
    status,
    headers: {
      'content-type': 'text/html; charset=utf-8',
      'cache-control': 'no-store',
      'referrer-policy': 'no-referrer',
      'x-robots-tag': 'noindex, nofollow',
      'x-frame-options': 'DENY',
      'content-security-policy': "default-src 'none'; style-src 'unsafe-inline'; form-action 'self'; base-uri 'none'",
    },
  });
}

export const STYLE = `
  :root { color-scheme: light; }
  * { box-sizing: border-box; }
  body {
    margin: 0; padding: 24px 16px 40px; min-height: 100dvh;
    background: #eef2f7; color: #16233d;
    font-family: -apple-system, "Segoe UI", "Noto Kufi Arabic", "Cairo", Tahoma, sans-serif;
    display: flex; justify-content: center; align-items: flex-start;
  }
  .card {
    width: 100%; max-width: 440px; background: #fff; border-radius: 20px;
    padding: 28px 22px; box-shadow: 0 12px 40px rgba(22, 35, 61, .12);
  }
  .brand { font-size: 30px; text-align: center; }
  h1 { font-size: 22px; margin: 10px 0 6px; text-align: center; }
  .sub { margin: 0 0 22px; font-size: 13.5px; line-height: 1.7; color: #5b6b85; text-align: center; }
  label { display: block; margin-bottom: 14px; font-size: 13.5px; font-weight: 600; }
  input {
    width: 100%; margin-top: 6px; height: 48px; padding: 0 14px;
    border: 1px solid #ccd6e4; border-radius: 12px; font-size: 16px;
    background: #fbfcfe; color: #16233d; font-family: inherit;
  }
  input:focus { outline: 2px solid #2f5bd7; outline-offset: 1px; border-color: #2f5bd7; }
  input[dir="ltr"] { direction: ltr; text-align: left; }
  .err { margin: 6px 0 0; font-size: 12.5px; color: #b3261e; }
  button {
    width: 100%; height: 50px; margin-top: 6px; border: 0; border-radius: 14px;
    background: #16233d; color: #fff; font-size: 16px; font-weight: 700; font-family: inherit;
  }
  button:active { background: #24365c; }
  .foot { margin: 18px 0 0; font-size: 12px; line-height: 1.7; color: #7b8aa1; text-align: center; }
  .ok { font-size: 44px; text-align: center; }
  a.go {
    display: block; text-align: center; text-decoration: none; height: 50px; line-height: 50px;
    border-radius: 14px; background: #16233d; color: #fff; font-size: 16px; font-weight: 700;
  }
  a.go:active { background: #24365c; }
  .plain { margin: 40px auto; max-width: 320px; text-align: center; font-size: 16px; color: #5b6b85; }
`;

export function layout(title, inner, head = '') {
  return `<!doctype html>
<html lang="ar" dir="rtl">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex, nofollow">
<title>${escapeHtml(title)}</title>
${head}<style>${STYLE}</style>
</head>
<body>
${inner}
</body>
</html>`;
}

export function unavailablePage() {
  return html(
    layout(
      UNAVAILABLE,
      `<div class="plain"><div class="brand">🔒</div><p>${UNAVAILABLE}</p></div>`,
    ),
    404,
  );
}

function formPage(token, { values = {}, errors = {} } = {}, status = 200) {
  const field = (name, label, { type = 'text', ltr = false, autocomplete = '', placeholder = '' } = {}) => `
    <label>${label}
      <input name="${name}" type="${type}" value="${escapeHtml(values[name] ?? '')}"
             ${autocomplete ? `autocomplete="${autocomplete}"` : ''}
             ${placeholder ? `placeholder="${escapeHtml(placeholder)}"` : ''}
             ${ltr ? 'dir="ltr"' : ''} required>
      ${errors[name] ? `<span class="err">${escapeHtml(errors[name])}</span>` : ''}
    </label>`;

  return html(
    layout(
      'إعداد النظام',
      `<main class="card">
  <div class="brand">🚚</div>
  <h1>إعداد النظام</h1>
  <p class="sub">أنشئ حساب السوبر أدمن بتاعك. الصفحة دي بتشتغل مرة واحدة بس، وبعد أول إنشاء بتتقفل نهائي.</p>
  <form method="post" action="/setup">
    <input type="hidden" name="token" value="${escapeHtml(token)}">
    ${field('name', 'الاسم', { autocomplete: 'name' })}
    ${field('username', 'اسم المستخدم', { ltr: true, autocomplete: 'username', placeholder: 'ahmed.taher' })}
    ${field('email', 'الإيميل', { type: 'email', ltr: true, autocomplete: 'email', placeholder: 'name@company.eg' })}
    ${field('password', 'الباسورد', { type: 'password', autocomplete: 'new-password' })}
    ${field('confirm', 'تأكيد الباسورد', { type: 'password', autocomplete: 'new-password' })}
    <button type="submit">إنشاء الحساب</button>
  </form>
  <p class="foot">الباسورد ${PAGE_MIN_PASSWORD} حروف على الأقل. بتدخل باسم المستخدم أو الإيميل. متشاركش اللينك ده مع حد.</p>
</main>`,
    ),
    status,
  );
}

/** The web app's login page: where a person goes the moment the account exists. */
export const DEFAULT_LOGIN_URL = 'https://driver-management.pages.dev/';

export function loginUrl(env) {
  const configured = typeof env?.WEB_URL === 'string' ? env.WEB_URL.trim() : '';
  return configured || DEFAULT_LOGIN_URL;
}

function successPage(account, login) {
  const who = account.username ?? account.email ?? '';
  // The account exists at this point, so the page has one job left: put him on
  // the login form. It says what happened, then goes there by itself, and the
  // button does the same thing for a browser that ignores the refresh.
  return html(
    layout(
      'تم إنشاء الحساب',
      `<main class="card">
  <div class="ok">✅</div>
  <h1>تم إنشاء حساب السوبر أدمن</h1>
  <p class="sub">الحساب جاهز. بنوديك على صفحة الدخول دلوقتي، وسجّل باسم المستخدم أو الإيميل والباسورد اللي كتبتهم.</p>
  <label>تسجيل الدخول
    <input value="${escapeHtml(who)}" dir="ltr" readonly>
  </label>
  <p style="margin:18px 0 0"><a class="go" href="${escapeHtml(login)}">صفحة الدخول</a></p>
  <p class="foot">لو الصفحة ما اتغيرتش لوحدها، دوس على «صفحة الدخول». الصفحة دي اتقفلت خلاص ومش هتشتغل تاني.</p>
</main>`,
      `<meta http-equiv="refresh" content="3; url=${escapeHtml(login)}">`,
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

export async function handleSetupPage(env, request) {
  const configured = typeof env.SETUP_TOKEN === 'string' ? env.SETUP_TOKEN.trim() : '';
  const given = new URL(request.url).searchParams.get('token') ?? '';

  if (request.method === 'GET') {
    if (!configured || !sameSecret(given, configured)) return unavailablePage();
    if (await isSetupClosed(env)) return unavailablePage();
    return formPage(given);
  }

  if (request.method !== 'POST') return unavailablePage();

  const form = await formBody(request);
  const posted = typeof form?.get('token') === 'string' ? form.get('token') : '';
  if (!configured || !sameSecret(posted, configured)) return unavailablePage();
  if (await isSetupClosed(env)) return unavailablePage();

  const values = {
    name: String(form?.get('name') ?? '').trim(),
    username: String(form?.get('username') ?? '').trim(),
    email: String(form?.get('email') ?? '').trim(),
  };
  const password = String(form?.get('password') ?? '');
  const confirm = String(form?.get('confirm') ?? '');
  const username = normalizeUsername(values.username);
  const email = values.email.toLowerCase();

  const errors = {};
  if (!values.name) errors.name = 'اكتب الاسم.';
  if (!username) {
    errors.username = 'اكتب اسم المستخدم.';
  } else if (!USERNAME_PATTERN.test(username)) {
    errors.username = 'اسم المستخدم من 3 لـ 40 حرف: حروف وأرقام ونقطة أو _ بس.';
  }
  if (!email) {
    errors.email = 'اكتب الإيميل.';
  } else if (!EMAIL_PATTERN.test(email)) {
    errors.email = 'الإيميل مش مظبوط.';
  }
  if (password.length < PAGE_MIN_PASSWORD) {
    errors.password = `الباسورد ${PAGE_MIN_PASSWORD} حروف على الأقل.`;
  }
  if (confirm !== password) errors.confirm = 'الباسورد مش زي التأكيد.';

  if (Object.keys(errors).length > 0) {
    return formPage(posted, { values, errors }, 400);
  }

  const created = await createFirstSuperAdmin(
    env,
    { name: values.name, username, email, password },
    { minPassword: PAGE_MIN_PASSWORD },
  );
  if (created.error) {
    // A race that lost to another request, or a closed deployment: the page is
    // simply not available any more, with nothing to explain.
    if (created.error.code === 'already_set_up') return unavailablePage();
    const message = {
      duplicate_username: 'اسم المستخدم ده متاخد، جرّب اسم تاني.',
      duplicate_email: 'الإيميل ده عليه حساب بالفعل.',
      duplicate_phone: 'رقم الموبايل ده عليه حساب بالفعل.',
      bad_username: 'اسم المستخدم من 3 لـ 40 حرف: حروف وأرقام ونقطة أو _ بس.',
      bad_email: 'الإيميل مش مظبوط.',
    }[created.error.code] ?? 'مش عارفين نحفظ البيانات. جرّب تاني.';
    return formPage(
      posted,
      { values, errors: { [created.error.field ?? 'name']: message } },
      400,
    );
  }
  return successPage(created.account, loginUrl(env));
}
