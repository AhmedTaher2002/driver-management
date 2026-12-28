(function () {
  // The web demo keeps its session in three localStorage keys (see store.service.ts):
  // fleet-signedin, fleet-role and fleet-owner. Writing them is exactly what the sign-in
  // screen does, so this opens the demo as the super admin with nothing to type.
  var DEST = '/dashboard';

  function fail(msg) {
    var sp = document.getElementById('sp');
    if (sp) sp.style.display = 'none';
    document.getElementById('t').textContent = 'تعذّر الدخول التجريبي';
    document.getElementById('m').innerHTML = msg + ' <a href="/login">صفحة الدخول العادية</a>';
  }

  try {
    var signedIn = localStorage.getItem('fleet-signedin') === '1';
    if (!signedIn) {
      localStorage.setItem('fleet-signedin', '1');
      localStorage.setItem('fleet-role', 'super');
      localStorage.setItem('fleet-owner', 'own-1');
    }
    location.replace(DEST);
  } catch (e) {
    fail('المتصفح منع تخزين الجلسة.');
  }
})();
