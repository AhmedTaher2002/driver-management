
async function liveReset(env, token) {
  const given = typeof token === "string" ? token.trim() : "";
  if (!given || given.length < 16) return null;
  const hash = await sha256(given);
  try {
    const row = await env.DB.prepare(
      `SELECT token_hash, account_id, expires_at
         FROM password_resets
        WHERE token_hash = ?1 AND used_at IS NULL AND expires_at > ?2`
    ).bind(hash, Date.now()).first();
    if (!row) return null;
    const account = await env.DB.prepare(
      "SELECT id, name, phone, email, role, owner_id, active FROM accounts WHERE id = ?1"
    ).bind(row.account_id).first();
    if (!account || Number(account.active) !== 1) return null;
    return { tokenHash: row.token_hash, expiresAt: row.expires_at, account };
  } catch {
    return null;
  }
}
__name(liveReset, "liveReset");
async function sha256(text) {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, "0")).join("");
}
__name(sha256, "sha256");
function field(name, label, { value = "", error = null, type = "password" } = {}) {
  return `
    <label>${label}
      <input name="${name}" type="${type}" value="${escapeHtml(value)}" required>
      ${error ? `<span class="err">${escapeHtml(error)}</span>` : ""}
    </label>`;
}
__name(field, "field");
function formPage2(token, { errors = {} } = {}, status = 200) {
  return html(
    layout(
      "\u0628\u0627\u0633\u0648\u0631\u062F \u062C\u062F\u064A\u062F",
      `<main class="card">
  <div class="brand">\u{1F69A}</div>
  <h1>\u0628\u0627\u0633\u0648\u0631\u062F \u062C\u062F\u064A\u062F</h1>
  <p class="sub">\u0627\u0643\u062A\u0628 \u0627\u0644\u0628\u0627\u0633\u0648\u0631\u062F \u0627\u0644\u062C\u062F\u064A\u062F \u0645\u0631\u062A\u064A\u0646. \u0627\u0644\u0644\u064A\u0646\u0643 \u062F\u0647 \u0628\u064A\u0634\u062A\u063A\u0644 \u0645\u0631\u0629 \u0648\u0627\u062D\u062F\u0629 \u0628\u0633 \u0648\u0628\u0639\u062F \u0643\u062F\u0627 \u0628\u064A\u0642\u0641\u0644.</p>
  <form method="post" action="/reset">
    <input type="hidden" name="token" value="${escapeHtml(token)}">
    ${field("password", "\u0627\u0644\u0628\u0627\u0633\u0648\u0631\u062F \u0627\u0644\u062C\u062F\u064A\u062F", { error: errors.password })}
    ${field("confirm", "\u062A\u0623\u0643\u064A\u062F \u0627\u0644\u0628\u0627\u0633\u0648\u0631\u062F", { error: errors.confirm })}
    <button type="submit">\u062D\u0641\u0638 \u0627\u0644\u0628\u0627\u0633\u0648\u0631\u062F</button>
  </form>
  <p class="foot">${PAGE_MIN_PASSWORD} \u062D\u0631\u0648\u0641 \u0639\u0644\u0649 \u0627\u0644\u0623\u0642\u0644. \u0645\u062A\u0634\u0627\u0631\u0643\u0634 \u0627\u0644\u0644\u064A\u0646\u0643 \u062F\u0647 \u0645\u0639 \u062D\u062F.</p>
</main>`
    ),
    status
  );
}
__name(formPage2, "formPage");
function successPage2(account) {
  const who = account.phone ?? account.email ?? "";
  return html(
    layout(
      "\u062A\u0645 \u062A\u063A\u064A\u064A\u0631 \u0627\u0644\u0628\u0627\u0633\u0648\u0631\u062F",
      `<main class="card">
  <div class="ok">\u2705</div>
  <h1>\u062A\u0645 \u062A\u063A\u064A\u064A\u0631 \u0627\u0644\u0628\u0627\u0633\u0648\u0631\u062F</h1>
  <p class="sub">\u062A\u0642\u062F\u0631 \u062A\u0633\u062C\u0651\u0644 \u062F\u062E\u0648\u0644 \u062F\u0644\u0648\u0642\u062A\u064A \u0628\u0627\u0644\u0628\u0627\u0633\u0648\u0631\u062F \u0627\u0644\u062C\u062F\u064A\u062F. \u0627\u0644\u0644\u064A\u0646\u0643 \u062F\u0647 \u0627\u062A\u0642\u0641\u0644 \u062E\u0644\u0627\u0635 \u0648\u0645\u0634 \u0647\u062A\u0634\u062A\u063A\u0644 \u062A\u0627\u0646\u064A.</p>
  <label>\u062A\u0633\u062C\u064A\u0644 \u0627\u0644\u062F\u062E\u0648\u0644
    <input value="${escapeHtml(who)}" dir="ltr" readonly>
  </label>
  <p class="foot">\u0627\u0641\u062A\u062D \u0627\u0644\u062A\u0637\u0628\u064A\u0642 \u0623\u0648 \u0635\u0641\u062D\u0629 \u0627\u0644\u0648\u064A\u0628 \u0648\u0633\u062C\u0651\u0644 \u0628\u0646\u0641\u0633 \u0627\u0644\u0631\u0642\u0645 \u0648\u0627\u0644\u0628\u0627\u0633\u0648\u0631\u062F \u0627\u0644\u0644\u064A \u0643\u062A\u0628\u062A\u0647\u0645.</p>
</main>`
    )
  );
}
__name(successPage2, "successPage");
async function formBody2(request) {
  try {
    return await request.formData();
  } catch {
    return null;
  }
}
__name(formBody2, "formBody");
async function claim(env, tokenHash) {
  const result = await env.DB.prepare(
    "UPDATE password_resets SET used_at = ?1 WHERE token_hash = ?2 AND used_at IS NULL AND expires_at > ?3"
  ).bind(Date.now(), tokenHash, Date.now()).run();
  return (result?.meta?.changes ?? 0) === 1;
}
__name(claim, "claim");
async function applyReset(env, { token, password, confirm }) {
  const live = await liveReset(env, token);
  if (!live) return { error: "unavailable" };
  const secret = typeof password === "string" ? password : "";
  const again = typeof confirm === "string" ? confirm : "";
  if (secret.length < PAGE_MIN_PASSWORD) return { error: "too_short" };
  if (again !== secret) return { error: "mismatch" };
  if (!await claim(env, live.tokenHash)) return { error: "unavailable" };
  const record = await passwordRecord(secret, iterations(env));
  const result = await env.DB.prepare(
    `UPDATE accounts
        SET password_hash = ?1, password_salt = ?2, password_iterations = ?3, updated_at = ?4
      WHERE id = ?5`
  ).bind(record.hash, record.salt, record.iterations, Date.now(), live.account.id).run();
  if ((result?.meta?.changes ?? 0) !== 1) return { error: "save_failed" };
  await env.DB.prepare(
    "DELETE FROM password_resets WHERE account_id = ?1 AND used_at IS NULL"
  ).bind(live.account.id).run();
  await writeAudit(env, {
    id: `aud_${crypto.randomUUID()}`,
    ownerId: live.account.owner_id ?? null,
    actorAccountId: live.account.id,
    action: "account.password_reset",
    entityType: "account",
    entityId: live.account.id,
    detail: { via: "reset_link" }
  });
  return { ok: true, account: live.account };
}
__name(applyReset, "applyReset");
async function handleResetPage(env, request) {
  if (request.method === "GET") {
    const given = new URL(request.url).searchParams.get("token") ?? "";
    const live = await liveReset(env, given);
    if (!live) return unavailablePage();
    return formPage2(given);
  }
  if (request.method !== "POST") return unavailablePage();
  const form = await formBody2(request);
  const token = typeof form?.get("token") === "string" ? form.get("token") : "";
  const password = String(form?.get("password") ?? "");
  const confirm = String(form?.get("confirm") ?? "");
  if (!await liveReset(env, token)) return unavailablePage();
  const result = await applyReset(env, { token, password, confirm });
  if (result.ok) return successPage2(result.account);
  if (result.error === "too_short") {
    return formPage2(
      token,
      { errors: { password: `\u0627\u0644\u0628\u0627\u0633\u0648\u0631\u062F ${PAGE_MIN_PASSWORD} \u062D\u0631\u0648\u0641 \u0639\u0644\u0649 \u0627\u0644\u0623\u0642\u0644.` } },
      400
    );
  }
  if (result.error === "mismatch") {
    return formPage2(token, { errors: { confirm: "\u0627\u0644\u0628\u0627\u0633\u0648\u0631\u062F \u0645\u0634 \u0632\u064A \u0627\u0644\u062A\u0623\u0643\u064A\u062F." } }, 400);
  }
  if (result.error === "save_failed") {
    return formPage2(token, { errors: { password: "\u0645\u0634 \u0639\u0627\u0631\u0641\u064A\u0646 \u0646\u062D\u0641\u0638 \u0627\u0644\u0628\u0627\u0633\u0648\u0631\u062F. \u062C\u0631\u0651\u0628 \u062A\u0627\u0646\u064A." } }, 400);
  }
  return unavailablePage();
}
__name(handleResetPage, "handleResetPage");

