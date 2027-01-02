/* Static pages (R1): "Giriş yap" becomes "Profil" for a signed-in account.
   Reads one mark the app leaves (app/lib/core/auth/account_marker.dart): only
   "there is an account", no name, no id, no token. A stale mark is harmless:
   /profil sends a guest to the login page. Nothing is written or sent. */
(function (root) {
  'use strict';

  function signedIn(win) {
    try {
      return win.localStorage.getItem('flutter.histoguessr.account.v1') === 'true';
    } catch (e) {
      return false;
    }
  }

  function apply(doc, win) {
    var link = doc.querySelector('.fh-login, .home-login');
    if (!link) return;
    var account = signedIn(win);
    link.textContent = account ? 'Profil' : 'Giriş yap';
    link.setAttribute('href', account ? '/profil' : '/giris');
  }

  function start(doc, win) {
    apply(doc, win);
    /* The back button may show the page as it was left. */
    win.addEventListener('pageshow', function () { apply(doc, win); });
  }

  if (typeof module !== 'undefined' && module.exports) {
    module.exports = { start: start };
  } else {
    start(root.document, root);
  }
})(typeof window !== 'undefined' ? window : this);
