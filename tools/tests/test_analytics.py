"""Tests of the Cloudflare Web Analytics step (A10.2a): tools/inject_analytics.py
and the beacon rules of tools/check_site.py. Offline, standard library only.

    .venv\Scripts\python -m unittest discover -s tools/tests -v
"""

from __future__ import annotations

import os
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))
sys.path.insert(0, str(Path(__file__).resolve().parent))

import check_site  # noqa: E402
import inject_analytics  # noqa: E402
from test_check_site import make_clean_site  # noqa: E402

TOKEN = "0123456789abcdef0123456789abcdef"
SITE_URL = "https://histoguessr.example"


class Inject(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self._tmp.cleanup)
        self.site = make_clean_site(Path(self._tmp.name))

    def beacon_pages(self) -> set[str]:
        return {
            p.name
            for p in self.site.glob("*.html")
            if "beacon.min.js" in p.read_text(encoding="utf-8")
        }

    def test_adds_one_beacon_to_every_static_page_but_not_the_app(self):
        n = inject_analytics.inject(self.site, TOKEN)
        # The 404 page is a static page too (its broken-link visits count).
        statics = {p.name for p in check_site.static_pages(self.site)} | {
            check_site.NOT_FOUND
        }
        self.assertEqual(self.beacon_pages(), statics)
        self.assertEqual(n, len(statics))
        self.assertNotIn("app.html", self.beacon_pages())
        for name in statics:
            text = (self.site / name).read_text(encoding="utf-8")
            self.assertEqual(text.count("beacon.min.js"), 1)
            self.assertLess(text.index("beacon.min.js"), text.index("</body>"))

    def test_is_idempotent(self):
        inject_analytics.inject(self.site, TOKEN)
        before = {p.name: p.read_bytes() for p in self.site.glob("*.html")}
        self.assertEqual(inject_analytics.inject(self.site, TOKEN), 0)
        after = {p.name: p.read_bytes() for p in self.site.glob("*.html")}
        self.assertEqual(before, after)

    def test_malformed_token_is_refused_and_nothing_changes(self):
        for bad in ("", "abc", TOKEN.upper(), TOKEN + "0", "g" * 32):
            with self.assertRaises(ValueError, msg=bad):
                inject_analytics.inject(self.site, bad)
        self.assertEqual(self.beacon_pages(), set())

    def test_cli_without_token_adds_nothing(self):
        os.environ.pop("CF_ANALYTICS_TOKEN", None)
        self.assertEqual(inject_analytics.main([str(self.site)]), 0)
        self.assertEqual(self.beacon_pages(), set())

    def test_cli_with_token(self):
        os.environ["CF_ANALYTICS_TOKEN"] = TOKEN
        self.addCleanup(os.environ.pop, "CF_ANALYTICS_TOKEN", None)
        self.assertEqual(inject_analytics.main([str(self.site)]), 0)
        self.assertTrue(self.beacon_pages())


class CheckerBeaconRules(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self._tmp.cleanup)
        self.site = make_clean_site(Path(self._tmp.name))

    def prod(self):
        return check_site.check_site(self.site, production=True, site_url=SITE_URL)

    def test_a_valid_beacon_is_not_a_third_party_error(self):
        inject_analytics.inject(self.site, TOKEN)
        report = self.prod()
        self.assertEqual(report.errors, [], report.errors)
        self.assertEqual(report.warnings, [])  # beacon present: no reminder

    def test_beacon_with_a_bad_token_fails(self):
        inject_analytics.inject(self.site, TOKEN)
        page = self.site / "index.html"
        page.write_text(
            page.read_text(encoding="utf-8").replace(TOKEN, "nothex"),
            encoding="utf-8",
        )
        self.assertIn("valid data-cf-beacon", "\n".join(self.prod().errors))

    def test_another_third_party_script_still_fails(self):
        page = self.site / "index.html"
        page.write_text(
            page.read_text(encoding="utf-8").replace(
                "</body>", '<script src="https://evil.example/x.js"></script></body>', 1
            ),
            encoding="utf-8",
        )
        self.assertIn("third-party", "\n".join(self.prod().errors))

    def test_the_beacon_in_the_app_page_fails(self):
        app = self.site / "app.html"
        app.write_text(
            app.read_text(encoding="utf-8").replace(
                "</body>", inject_analytics.beacon_tag(TOKEN) + "</body>", 1
            ),
            encoding="utf-8",
        )
        self.assertIn("app.html must not load", "\n".join(self.prod().errors))

    def test_no_beacon_in_production_only_warns(self):
        report = self.prod()
        self.assertEqual(report.errors, [])
        self.assertTrue(any("analytics beacon" in w for w in report.warnings))


if __name__ == "__main__":
    unittest.main()
