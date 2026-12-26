
var UNAVAILABLE = "\u0627\u0644\u0635\u0641\u062D\u0629 \u0645\u0634 \u0645\u062A\u0627\u062D\u0629";
function escapeHtml(value) {
  return String(value ?? "").replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;").replace(/'/g, "&#39;");
}
__name(escapeHtml, "escapeHtml");
function html(body, status = 200) {
  return new Response(body, {
    status,
    headers: {
      "content-type": "text/html; charset=utf-8",
      "cache-control": "no-store",
      "referrer-policy": "no-referrer",
      "x-robots-tag": "noindex, nofollow",
      "x-frame-options": "DENY",
      "content-security-policy": "default-src 'none'; style-src 'unsafe-inline'; form-action 'self'; base-uri 'none'"
    }
  });
}
__name(html, "html");
var STYLE = `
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
function layout(title, inner, head = "") {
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
__name(layout, "layout");
function unavailablePage() {
  return html(
    layout(
      UNAVAILABLE,
      `<div class="plain"><div class="brand">\u{1F512}</div><p>${UNAVAILABLE}</p></div>`
    ),
    404
  );
}
__name(unavailablePage, "unavailablePage");
function formPage(token, { values = {}, errors = {} } = {}, status = 200) {
  const field2 = /* @__PURE__ */ __name((name, label, { type = "text", ltr = false, autocomplete = "", placeholder = "" } = {}) => `
    <label>${label}
      <input name="${name}" type="${type}" value="${escapeHtml(values[name] ?? "")}"
             ${autocomplete ? `autocomplete="${autocomplete}"` : ""}
             ${placeholder ? `placeholder="${escapeHtml(placeholder)}"` : ""}
             ${ltr ? 'dir="ltr"' : ""} required>
      ${errors[name] ? `<span class="err">${escapeHtml(errors[name])}</span>` : ""}
    </label>`, "field");
  return html(
    layout(
      "\u0625\u0639\u062F\u0627\u062F \u0627\u0644\u0646\u0638\u0627\u0645",
      `<main class="card">
  <div class="brand">\u{1F69A}</div>
  <h1>\u0625\u0639\u062F\u0627\u062F \u0627\u0644\u0646\u0638\u0627\u0645</h1>
  <p class="sub">\u0623\u0646\u0634\u0626 \u062D\u0633\u0627\u0628 \u0627\u0644\u0633\u0648\u0628\u0631 \u0623\u062F\u0645\u0646 \u0628\u062A\u0627\u0639\u0643. \u0627\u0644\u0635\u0641\u062D\u0629 \u062F\u064A \u0628\u062A\u0634\u062A\u063A\u0644 \u0645\u0631\u0629 \u0648\u0627\u062D\u062F\u0629 \u0628\u0633\u060C \u0648\u0628\u0639\u062F \u0623\u0648\u0644 \u0625\u0646\u0634\u0627\u0621 \u0628\u062A\u062A\u0642\u0641\u0644 \u0646\u0647\u0627\u0626\u064A.</p>
  <form method="post" action="/setup">
    <input type="hidden" name="token" value="${escapeHtml(token)}">
    ${field2("name", "\u0627\u0644\u0627\u0633\u0645", { autocomplete: "name" })}
    ${field2("username", "\u0627\u0633\u0645 \u0627\u0644\u0645\u0633\u062A\u062E\u062F\u0645", { ltr: true, autocomplete: "username", placeholder: "ahmed.taher" })}
    ${field2("email", "\u0627\u0644\u0628\u0631\u064A\u062F \u0627\u0644\u0625\u0644\u0643\u062A\u0631\u0648\u0646\u064A", { type: "email", ltr: true, autocomplete: "email", placeholder: "name@company.com" })}
    ${field2("password", "\u0643\u0644\u0645\u0629 \u0627\u0644\u0645\u0631\u0648\u0631", { type: "password", autocomplete: "new-password" })}
    ${field2("confirm", "\u062A\u0623\u0643\u064A\u062F \u0643\u0644\u0645\u0629 \u0627\u0644\u0645\u0631\u0648\u0631", { type: "password", autocomplete: "new-password" })}
    <button type="submit">\u0625\u0646\u0634\u0627\u0621 \u0627\u0644\u062D\u0633\u0627\u0628</button>
  </form>
  <p class="foot">\u0627\u0644\u0628\u0627\u0633\u0648\u0631\u062F ${PAGE_MIN_PASSWORD} \u062D\u0631\u0648\u0641 \u0639\u0644\u0649 \u0627\u0644\u0623\u0642\u0644. \u0628\u062A\u062F\u062E\u0644 \u0628\u0627\u0633\u0645 \u0627\u0644\u0645\u0633\u062A\u062E\u062F\u0645 \u0623\u0648 \u0627\u0644\u0625\u064A\u0645\u064A\u0644. \u0645\u062A\u0634\u0627\u0631\u0643\u0634 \u0627\u0644\u0644\u064A\u0646\u0643 \u062F\u0647 \u0645\u0639 \u062D\u062F.</p>
</main>`
    ),
    status
  );
}
__name(formPage, "formPage");
var DEFAULT_LOGIN_URL = "https://driver-management.pages.dev/";
function loginUrl(env) {
  const configured = typeof env?.WEB_URL === "string" ? env.WEB_URL.trim() : "";
  return configured || DEFAULT_LOGIN_URL;
}
__name(loginUrl, "loginUrl");
function successPage(account, login) {
  const who = account.username ?? account.email ?? "";
  return html(
    layout(
      "\u062A\u0645 \u0625\u0646\u0634\u0627\u0621 \u0627\u0644\u062D\u0633\u0627\u0628",
      `<main class="card">
  <div class="ok">\u2705</div>
  <h1>\u062A\u0645 \u0625\u0646\u0634\u0627\u0621 \u062D\u0633\u0627\u0628 \u0627\u0644\u0633\u0648\u0628\u0631 \u0623\u062F\u0645\u0646</h1>
  <p class="sub">\u0627\u0644\u062D\u0633\u0627\u0628 \u062C\u0627\u0647\u0632. \u0628\u0646\u0648\u062F\u064A\u0643 \u0639\u0644\u0649 \u0635\u0641\u062D\u0629 \u0627\u0644\u062F\u062E\u0648\u0644 \u062F\u0644\u0648\u0642\u062A\u064A\u060C \u0648\u0633\u062C\u0651\u0644 \u0628\u0627\u0633\u0645 \u0627\u0644\u0645\u0633\u062A\u062E\u062F\u0645 \u0623\u0648 \u0627\u0644\u0625\u064A\u0645\u064A\u0644 \u0648\u0627\u0644\u0628\u0627\u0633\u0648\u0631\u062F \u0627\u0644\u0644\u064A \u0643\u062A\u0628\u062A\u0647\u0645.</p>
  <label>\u062A\u0633\u062C\u064A\u0644 \u0627\u0644\u062F\u062E\u0648\u0644
    <input value="${escapeHtml(who)}" dir="ltr" readonly>
  </label>
  <p style="margin:18px 0 0"><a class="go" href="${escapeHtml(login)}">\u0635\u0641\u062D\u0629 \u0627\u0644\u062F\u062E\u0648\u0644</a></p>
  <p class="foot">\u0644\u0648 \u0627\u0644\u0635\u0641\u062D\u0629 \u0645\u0627 \u0627\u062A\u063A\u064A\u0631\u062A\u0634 \u0644\u0648\u062D\u062F\u0647\u0627\u060C \u062F\u0648\u0633 \u0639\u0644\u0649 \xAB\u0635\u0641\u062D\u0629 \u0627\u0644\u062F\u062E\u0648\u0644\xBB. \u0627\u0644\u0635\u0641\u062D\u0629 \u062F\u064A \u0627\u062A\u0642\u0641\u0644\u062A \u062E\u0644\u0627\u0635 \u0648\u0645\u0634 \u0647\u062A\u0634\u062A\u063A\u0644 \u062A\u0627\u0646\u064A.</p>
</main>`,
      `<meta http-equiv="refresh" content="3; url=${escapeHtml(login)}">`
    )
  );
}
__name(successPage, "successPage");
async function formBody(request) {
  try {
    return await request.formData();
  } catch {
    return null;
  }
}
__name(formBody, "formBody");
async function handleSetupPage(env, request) {
  const configured = typeof env.SETUP_TOKEN === "string" ? env.SETUP_TOKEN.trim() : "";
  const given = new URL(request.url).searchParams.get("token") ?? "";
  if (request.method === "GET") {
    if (!configured || !sameSecret(given, configured)) return unavailablePage();
    if (await isSetupClosed(env)) return unavailablePage();
    return formPage(given);
  }
  if (request.method !== "POST") return unavailablePage();
  const form = await formBody(request);
  const posted = typeof form?.get("token") === "string" ? form.get("token") : "";
  if (!configured || !sameSecret(posted, configured)) return unavailablePage();
  if (await isSetupClosed(env)) return unavailablePage();
  const values = {
    name: String(form?.get("name") ?? "").trim(),
    username: String(form?.get("username") ?? "").trim(),
    email: String(form?.get("email") ?? "").trim()
  };
  const password = String(form?.get("password") ?? "");
  const confirm = String(form?.get("confirm") ?? "");
  const username = normalizeUsername(values.username);
  const email = values.email.toLowerCase();
  const errors = {};
  if (!values.name) errors.name = "\u0627\u0643\u062A\u0628 \u0627\u0644\u0627\u0633\u0645.";
  if (!username) {
    errors.username = "\u0627\u0643\u062A\u0628 \u0627\u0633\u0645 \u0627\u0644\u0645\u0633\u062A\u062E\u062F\u0645.";
  } else if (!USERNAME_PATTERN.test(username)) {
    errors.username = "\u0627\u0633\u0645 \u0627\u0644\u0645\u0633\u062A\u062E\u062F\u0645 \u0645\u0646 3 \u0644\u0640 40 \u062D\u0631\u0641: \u062D\u0631\u0648\u0641 \u0648\u0623\u0631\u0642\u0627\u0645 \u0648\u0646\u0642\u0637\u0629 \u0623\u0648 _ \u0628\u0633.";
  }
  if (!email) {
    errors.email = "\u0627\u0643\u062A\u0628 \u0627\u0644\u0625\u064A\u0645\u064A\u0644.";
  } else if (!EMAIL_PATTERN.test(email)) {
    errors.email = "\u0627\u0644\u0625\u064A\u0645\u064A\u0644 \u0645\u0634 \u0645\u0638\u0628\u0648\u0637.";
  }
  if (password.length < PAGE_MIN_PASSWORD) {
    errors.password = `\u0627\u0644\u0628\u0627\u0633\u0648\u0631\u062F ${PAGE_MIN_PASSWORD} \u062D\u0631\u0648\u0641 \u0639\u0644\u0649 \u0627\u0644\u0623\u0642\u0644.`;
  }
  if (confirm !== password) errors.confirm = "\u0627\u0644\u0628\u0627\u0633\u0648\u0631\u062F \u0645\u0634 \u0632\u064A \u0627\u0644\u062A\u0623\u0643\u064A\u062F.";
  if (Object.keys(errors).length > 0) {
    return formPage(posted, { values, errors }, 400);
  }
  const created = await createFirstSuperAdmin(
    env,
    { name: values.name, username, email, password },
    { minPassword: PAGE_MIN_PASSWORD }
  );
  if (created.error) {
    if (created.error.code === "already_set_up") return unavailablePage();
    const message = {
      duplicate_username: "\u0627\u0633\u0645 \u0627\u0644\u0645\u0633\u062A\u062E\u062F\u0645 \u062F\u0647 \u0645\u062A\u0627\u062E\u062F\u060C \u062C\u0631\u0651\u0628 \u0627\u0633\u0645 \u062A\u0627\u0646\u064A.",
      duplicate_email: "\u0627\u0644\u0625\u064A\u0645\u064A\u0644 \u062F\u0647 \u0639\u0644\u064A\u0647 \u062D\u0633\u0627\u0628 \u0628\u0627\u0644\u0641\u0639\u0644.",
      duplicate_phone: "\u0631\u0642\u0645 \u0627\u0644\u0645\u0648\u0628\u0627\u064A\u0644 \u062F\u0647 \u0639\u0644\u064A\u0647 \u062D\u0633\u0627\u0628 \u0628\u0627\u0644\u0641\u0639\u0644.",
      bad_username: "\u0627\u0633\u0645 \u0627\u0644\u0645\u0633\u062A\u062E\u062F\u0645 \u0645\u0646 3 \u0644\u0640 40 \u062D\u0631\u0641: \u062D\u0631\u0648\u0641 \u0648\u0623\u0631\u0642\u0627\u0645 \u0648\u0646\u0642\u0637\u0629 \u0623\u0648 _ \u0628\u0633.",
      bad_email: "\u0627\u0644\u0625\u064A\u0645\u064A\u0644 \u0645\u0634 \u0645\u0638\u0628\u0648\u0637."
    }[created.error.code] ?? "\u0645\u0634 \u0639\u0627\u0631\u0641\u064A\u0646 \u0646\u062D\u0641\u0638 \u0627\u0644\u0628\u064A\u0627\u0646\u0627\u062A. \u062C\u0631\u0651\u0628 \u062A\u0627\u0646\u064A.";
    return formPage(
      posted,
      { values, errors: { [created.error.field ?? "name"]: message } },
      400
    );
  }
  return successPage(created.account, loginUrl(env));
}
__name(handleSetupPage, "handleSetupPage");

