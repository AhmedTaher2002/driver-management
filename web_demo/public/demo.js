(function () {
  // The web demo runs against its own Worker API, so the demo entry does the same
  // sign-in the login screen does: POST /api/auth/login, then keep the session
  // exactly where the app keeps it. Nothing is faked locally.
  //
  // Two ways in, both on the demo company's own data:
  //   /demo            the super admin (the top role: owners and their limits)
  //   /demo?as=owner   the owner admin (the working product: cars, drivers, trips,
  //                    expenses, statements and reports)
  //
  // The API is called same-origin (/api/... is proxied to the Worker by the site
  // itself), because the workers.dev hostname is unreachable on some mobile
  // networks. If that proxy is not there, it falls back to the address in
  // config.json.
  var ACCOUNTS = {
    super: { identifier: 'demo@fleet.eg', password: 'Demo#Fleet#2026', role: 'super' },
    owner: { identifier: 'nile.admin', password: 'Demo#Nile#2026', role: 'owner' }
  };
  var DEST = '/dashboard';

  function fail(msg) {
    var sp = document.getElementById('sp');
    if (sp) sp.style.display = 'none';
    var t = document.getElementById('t');
    var m = document.getElementById('m');
    if (t) t.textContent = 'تعذّر الدخول التجريبي';
    if (m) {
      m.innerHTML = '';
      m.appendChild(document.createTextNode(msg + ' '));
      var a = document.createElement('a');
      a.href = '/login';
      a.textContent = 'صفحة الدخول العادية';
      m.appendChild(a);
    }
  }

  // Reading the body as text first and parsing it ourselves: response.json() in
  // Safari throws a bare "The string did not match the expected pattern" when the
  // body is empty or not JSON, which says nothing about what actually happened.
  function readJson(text, step) {
    if (!text || !text.trim()) throw new Error(step + ': رد فاضي من السيرفر');
    try {
      return JSON.parse(text);
    } catch (e) {
      throw new Error(step + ': الرد مش JSON — ' + text.replace(/\s+/g, ' ').slice(0, 80));
    }
  }

  function post(url, body) {
    return fetch(url, {
      method: 'POST',
      headers: { 'content-type': 'application/json', accept: 'application/json' },
      body: JSON.stringify(body),
      cache: 'no-store'
    });
  }

  async function signIn(base) {
    var res = await post(base + '/api/auth/login', {
      identifier: ACCOUNTS[want].identifier,
      password: ACCOUNTS[want].password
    });
    var text = await res.text();
    if (!res.ok) throw new Error('دخول: HTTP ' + res.status + ' — ' + text.replace(/\s+/g, ' ').slice(0, 80));
    return readJson(text, 'دخول');
  }

  var want = 'super';
  var m = /[?&]as=(owner|super)(&|$)/.exec(location.search || '');
  if (m) want = m[1];

  (async function () {
    var body;
    var firstError;
    try {
      body = await signIn('');
    } catch (e) {
      firstError = e;
      // Fall back to the address published with the site.
      try {
        var cfgRes = await fetch('config.json', { cache: 'no-store' });
        var cfg = readJson(await cfgRes.text(), 'config');
        var base = String((cfg && cfg.apiBase) || '').replace(/\/+$/, '');
        if (!base || base === location.origin) throw firstError;
        body = await signIn(base);
      } catch (e2) {
        throw firstError;
      }
    }

    if (!body || typeof body.token !== 'string' || !body.token) throw new Error('دخول: مفيش توكن في الرد');
    var acc = body.account || {};
    try {
      localStorage.setItem('fleet-api-token', body.token);
      localStorage.setItem('fleet-api-account', JSON.stringify({
        id: acc.id || '',
        name: acc.name || '',
        role: acc.role || 'super_admin',
        username: acc.username || null,
        email: acc.email || null,
        phone: acc.phone || null
      }));
      localStorage.setItem('fleet-signedin', '1');
      localStorage.setItem('fleet-role', want);
    } catch (e) {
      throw new Error('المتصفح منع تخزين الجلسة');
    }
    location.replace(DEST);
  })().catch(function (e) {
    fail('حصلت مشكلة (' + ((e && e.message) || e) + '). جرّب من');
  });
})();
