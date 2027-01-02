"""Tests of landing/account.js (R1): the login link becomes "Profil" for a
signed-in account. Runs in Node with a fake document; skipped without `node`.

Run from the project root:
    .venv\\Scripts\\python -m unittest discover -s landing/tests -v
"""

from __future__ import annotations

import json
import re
import shutil
import subprocess
import unittest
from pathlib import Path

LANDING = Path(__file__).resolve().parents[1]
ACCOUNT_JS = LANDING / "account.js"
MARKER_DART = LANDING.parent / "app" / "lib" / "core" / "auth" / "account_marker.dart"
NODE = shutil.which("node")

SCRIPT = r"""
const { start } = require(process.argv[1]);
function run(values) {
  const read = [];
  const link = { textContent: 'Giriş yap', href: '/giris', setAttribute(k, v) { this[k] = v; } };
  let show = null;
  let at = 0;
  const win = {
    get localStorage() {
      if (values === 'blocked') throw new Error('SecurityError');
      return { getItem(k) { read.push(k); return values[at]; } };
    },
    addEventListener(name, f) { if (name === 'pageshow') show = f; },
  };
  start({ querySelector: () => link }, win);
  const seen = [[link.textContent, link.href]];
  if (values !== 'blocked' && values.length > 1) {
    at = 1;
    show();
    seen.push([link.textContent, link.href]);
  }
  return { seen, read: [...new Set(read)] };
}
start({ querySelector: () => null }, { addEventListener() {} });
console.log(JSON.stringify({
  none: run([null]),
  account: run(['true']),
  other: run(['{"access_token":"x"}']),
  blocked: run('blocked'),
  signedOutThenBack: run(['true', null]),
  signedInThenBack: run([null, 'true']),
}));
"""
LOGIN = ["Giriş yap", "/giris"]
PROFILE = ["Profil", "/profil"]


@unittest.skipUnless(NODE, "node is not installed")
class AccountJs(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        done = subprocess.run(
            [NODE, "-e", SCRIPT, str(ACCOUNT_JS)],
            capture_output=True, text=True, encoding="utf-8", check=True, timeout=30,
        )
        cls.out = json.loads(done.stdout)

    def test_link_follows_the_mark(self) -> None:
        self.assertEqual(self.out["none"]["seen"], [LOGIN])
        self.assertEqual(self.out["account"]["seen"], [PROFILE])
        self.assertEqual(self.out["other"]["seen"], [LOGIN])
        self.assertEqual(self.out["blocked"]["seen"], [LOGIN])

    def test_back_button_looks_again(self) -> None:
        self.assertEqual(self.out["signedOutThenBack"]["seen"], [PROFILE, LOGIN])
        self.assertEqual(self.out["signedInThenBack"]["seen"], [LOGIN, PROFILE])

    def test_reads_one_key_and_never_the_session(self) -> None:
        for case in self.out.values():
            self.assertLessEqual(set(case["read"]), {"flutter.histoguessr.account.v1"})


class AccountLink(unittest.TestCase):
    def test_key_is_the_one_the_app_writes(self) -> None:
        # shared_preferences puts "flutter." in front of the key on the web.
        key = re.search(r"'(histoguessr\.[a-z_]+\.v1)'", MARKER_DART.read_text(encoding="utf-8"))
        self.assertIn(f"'flutter.{key.group(1)}'", ACCOUNT_JS.read_text(encoding="utf-8"))

    def test_both_pages_have_the_script_and_one_login_link(self) -> None:
        for page in ("index.html", "nasil-oynanir.html"):
            html = (LANDING / page).read_text(encoding="utf-8")
            self.assertEqual(html.count('<script src="account.js" defer></script>'), 1)
            self.assertEqual(
                len(re.findall(r'class="(?:fh|home)-login" href="/giris">Giriş yap</a>', html)), 1
            )


if __name__ == "__main__":
    unittest.main()
