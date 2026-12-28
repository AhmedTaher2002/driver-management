(function () {
  // The web demo runs against its own Worker API (see public/config.json), so the
  // demo entry does the same sign-in the login screen does: POST /api/auth/login,
  // then keep the session exactly where the app keeps it. Nothing is faked locally.
  var CREDS = { identifier: 'demo@fleet.eg', password: 'Demo#Fleet#2026' };
  var DEST = '/dashboard';

  function fail(msg) {
    var sp = document.getElementById('sp');
    if (sp) sp.style.display = 'none';
    document.getElementById('t').textContent = 'تعذّر الدخول التجريبي';
    document.getElementById('m').innerHTML = msg + ' <a href="/login">صفحة الدخول العادية</a>';
  }

  function baseUrl() {
    return fetch('/config.json', { cache: 'no-store' })
      .then(function (r) { return r.ok ? r.json() : null; })
      .then(function (cfg) { return (cfg && typeof cfg.apiBase === 'string' ? cfg.apiBase : '').replace(/\/+$/, ''); })
      .catch(function () { return ''; });
  }

  baseUrl()
    .then(function (base) {
      if (!base) throw new Error('no api base');
      return fetch(base + '/api/auth/login', {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify(CREDS),
        cache: 'no-store'
      });
    })
    .then(function (r) {
      if (!r.ok) throw new Error('HTTP ' + r.status);
      return r.json();
    })
    .then(function (body) {
      if (!body || typeof body.token !== 'string' || !body.token) throw new Error('no session');
      var acc = body.account || {};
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
      localStorage.setItem('fleet-role', 'super');
      location.replace(DEST);
    })
    .catch(function (e) { fail('حصلت مشكلة (' + e.message + '). جرّب من'); });
})();
