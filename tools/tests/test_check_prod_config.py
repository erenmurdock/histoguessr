"""Tests of tools/check_prod_config.py (A10.3a). Offline; standard library.

Run from the project root:
    .venv\\Scripts\\python -m unittest discover -s tools/tests -v
"""

from __future__ import annotations

import base64
import contextlib
import io
import json
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))

import check_prod_config as cpc  # noqa: E402

KEYS = set(json.loads(cpc.EXAMPLE.read_text(encoding="utf-8")))
DOMAIN = "pastpin.app"
# Fake but well-formed live values; every one is unique so a leak is visible.
GOOD = {
    "SUPABASE_URL": "https://qwertyuiopasdfghjklz.supabase.co",
    "SUPABASE_PUBLISHABLE_KEY": "sb_publishable_LEAKCHECKpublishable0001",
    "R2_PUBLIC_BASE_URL": "https://img.pastpin.app",
    "MAP_STYLE_URL": "https://tiles.openfreemap.org/styles/liberty",
    "APP_PUBLIC_URL": "https://pastpin.app",
    "TURNSTILE_SITE_KEY": "0x4AAAAAAALEAKCHECKsite",
    "SENTRY_DSN": "https://leakcheckpublickey0001@o4500000000000001.ingest.de.sentry.io/4500000000000002",
    "SENTRY_ENVIRONMENT": "prod",
}
DEV = {
    "SUPABASE_URL": "https://devdevdevdevdevdevdevd.supabase.co",
    "SUPABASE_PUBLISHABLE_KEY": "sb_publishable_LEAKCHECKdevkey0002",
    "R2_PUBLIC_BASE_URL": "https://pub-leakcheck0123456789abcdef.r2.dev",
    "TURNSTILE_SITE_KEY": "1x00000000000000000000AA",
}


def jwt(role: str) -> str:
    def part(obj: dict) -> str:
        raw = json.dumps(obj).encode()
        return base64.urlsafe_b64encode(raw).decode().rstrip("=")

    return f"{part({'alg': 'HS256'})}.{part({'role': role, 'iss': 'supabase'})}.c2ln"


def check(**changes) -> cpc.Report:
    values = {**GOOD, **changes}
    values = {k: v for k, v in values.items() if v is not None}
    return cpc.check_config(values, expected_keys=KEYS, domain=DOMAIN, dev=DEV)


class Rules(unittest.TestCase):
    def assertErrorFor(self, key: str, report: cpc.Report, needle: str = "") -> None:
        hits = [e for e in report.errors if e.startswith(f"{key}:") and needle in e]
        self.assertTrue(hits, f"no {key} error with {needle!r}: {report.errors}")

    def test_good_config_passes(self):
        report = check()
        self.assertEqual(report.errors, [])
        self.assertEqual(report.warnings, [])

    def test_example_has_the_dev_keys(self):
        dev_example = json.loads(
            (ROOT / "app" / "config" / "dev.example.json").read_text(encoding="utf-8")
        )
        self.assertEqual(KEYS, set(dev_example))
        self.assertEqual(set(GOOD), KEYS)

    def test_not_an_object(self):
        report = cpc.check_config([], expected_keys=KEYS, dev=DEV)
        self.assertFalse(report.ok)

    def test_missing_key_is_an_error_extra_key_a_warning(self):
        report = check(SENTRY_DSN=None, EXTRA_KEY="x")
        self.assertErrorFor("SENTRY_DSN", report, "missing")
        self.assertIn("EXTRA_KEY", "\n".join(report.warnings))

    def test_non_string_value(self):
        self.assertErrorFor("MAP_STYLE_URL", check(MAP_STYLE_URL=3), "string")

    def test_empty_required_values(self):
        for key in (
            "SUPABASE_URL",
            "SUPABASE_PUBLISHABLE_KEY",
            "R2_PUBLIC_BASE_URL",
            "MAP_STYLE_URL",
            "APP_PUBLIC_URL",
            "TURNSTILE_SITE_KEY",
        ):
            with self.subTest(key):
                self.assertErrorFor(key, check(**{key: ""}), "empty")

    def test_addresses_must_be_plain_https(self):
        for key, bad in (
            ("MAP_STYLE_URL", "http://tiles.openfreemap.org/styles/liberty"),
            ("MAP_STYLE_URL", "https://tiles.openfreemap.org/styles/liberty?key=1"),
            ("MAP_STYLE_URL", "https://tiles.openfreemap.org/styles/liberty#x"),
            ("MAP_STYLE_URL", "https://user:pw@tiles.openfreemap.org/s"),
            ("R2_PUBLIC_BASE_URL", "http://img.pastpin.app"),
            ("SUPABASE_URL", "http://qwertyuiopasdfghjklz.supabase.co"),
            ("MAP_STYLE_URL", "not a url"),
        ):
            with self.subTest(bad):
                self.assertFalse(check(**{key: bad}).ok)

    def test_app_url_is_exactly_the_domain(self):
        for bad in (
            "https://pastpin.app/",
            "https://www.pastpin.app",
            "https://pastpin.app/oyna",
            "https://histoguessr.example",
        ):
            with self.subTest(bad):
                self.assertErrorFor("APP_PUBLIC_URL", check(APP_PUBLIC_URL=bad))

    def test_supabase_url_shape(self):
        for bad in (
            "https://example.com",
            "https://short.supabase.co",
            "https://qwertyuiopasdfghjklz.supabase.co/rest/v1",
        ):
            with self.subTest(bad):
                self.assertErrorFor("SUPABASE_URL", check(SUPABASE_URL=bad))

    def test_dev_project_is_refused(self):
        self.assertErrorFor(
            "SUPABASE_URL", check(SUPABASE_URL=DEV["SUPABASE_URL"] + "/"), "DEV"
        )
        self.assertErrorFor(
            "SUPABASE_PUBLISHABLE_KEY",
            check(SUPABASE_PUBLISHABLE_KEY=DEV["SUPABASE_PUBLISHABLE_KEY"]),
            "DEV",
        )

    def test_secret_keys_are_refused(self):
        self.assertErrorFor(
            "SUPABASE_PUBLISHABLE_KEY",
            check(SUPABASE_PUBLISHABLE_KEY="sb_secret_LEAKCHECKsecret"),
            "SECRET",
        )
        self.assertErrorFor(
            "SUPABASE_PUBLISHABLE_KEY",
            check(SUPABASE_PUBLISHABLE_KEY=jwt("service_role")),
            "anon",
        )
        self.assertTrue(check(SUPABASE_PUBLISHABLE_KEY=jwt("anon")).ok)

    def test_forbidden_words_anywhere(self):
        self.assertErrorFor(
            "SENTRY_ENVIRONMENT", check(SENTRY_ENVIRONMENT="service_role"), "service_role"
        )
        self.assertErrorFor(
            "MAP_STYLE_URL",
            check(MAP_STYLE_URL="https://tiles.example/sb_secret_x"),
            "sb_secret_",
        )

    def test_unknown_key_format_only_warns(self):
        report = check(SUPABASE_PUBLISHABLE_KEY="some-new-format")
        self.assertTrue(report.ok)
        self.assertIn("SUPABASE_PUBLISHABLE_KEY", "\n".join(report.warnings))

    def test_r2_address(self):
        self.assertErrorFor(
            "R2_PUBLIC_BASE_URL",
            check(R2_PUBLIC_BASE_URL="https://pub-0123456789abcdef.r2.dev"),
            "r2.dev",
        )
        self.assertErrorFor(
            "R2_PUBLIC_BASE_URL",
            check(R2_PUBLIC_BASE_URL="https://img.histoguessr.example"),
            "subdomain",
        )
        # The bare domain is the site, not the image bucket.
        self.assertErrorFor(
            "R2_PUBLIC_BASE_URL", check(R2_PUBLIC_BASE_URL="https://pastpin.app")
        )
        self.assertErrorFor(
            "R2_PUBLIC_BASE_URL",
            check(R2_PUBLIC_BASE_URL="https://img.pastpin.app.evil.example"),
        )
        dev = {**DEV, "R2_PUBLIC_BASE_URL": "https://img.pastpin.app"}
        report = cpc.check_config(GOOD, expected_keys=KEYS, domain=DOMAIN, dev=dev)
        self.assertIn("DEV bucket", "\n".join(report.errors))

    def test_turnstile_key(self):
        for test_key in (
            "1x00000000000000000000AA",
            "2x00000000000000000000AB",
            "3x00000000000000000000FF",
        ):
            with self.subTest(test_key):
                self.assertErrorFor(
                    "TURNSTILE_SITE_KEY", check(TURNSTILE_SITE_KEY=test_key), "TEST"
                )
        self.assertErrorFor(
            "TURNSTILE_SITE_KEY",
            check(TURNSTILE_SITE_KEY="0x4AAAAAAAsecretsecretsecretsecretsec"),
            "SECRET",
        )

    def test_sentry(self):
        report = check(SENTRY_DSN="")
        self.assertTrue(report.ok)
        self.assertIn("SENTRY_DSN", "\n".join(report.warnings))
        for bad in (
            "https://o1.ingest.de.sentry.io/2",
            "https://key:secret@o1.ingest.de.sentry.io/2",
            "https://key@o1.ingest.de.sentry.io/",
            "http://key@o1.ingest.de.sentry.io/2",
        ):
            with self.subTest(bad):
                self.assertErrorFor("SENTRY_DSN", check(SENTRY_DSN=bad))
        report = check(SENTRY_ENVIRONMENT="dev")
        self.assertTrue(report.ok)
        self.assertIn("SENTRY_ENVIRONMENT", "\n".join(report.warnings))

    def test_without_dev_config_only_warns(self):
        report = cpc.check_config(GOOD, expected_keys=KEYS, domain=DOMAIN, dev=None)
        self.assertTrue(report.ok)
        self.assertIn("dev config", "\n".join(report.warnings))

    def test_other_domain(self):
        values = {
            **GOOD,
            "APP_PUBLIC_URL": "https://example.org",
            "R2_PUBLIC_BASE_URL": "https://img.example.org",
        }
        report = cpc.check_config(
            values, expected_keys=KEYS, domain="example.org", dev=DEV
        )
        self.assertTrue(report.ok, report.errors)


class CommandLine(unittest.TestCase):
    def setUp(self) -> None:
        tmp = tempfile.TemporaryDirectory()  # outside any git work tree
        self.addCleanup(tmp.cleanup)
        self.tmp = Path(tmp.name)
        self.dev = self.tmp / "dev.local.json"
        self.dev.write_text(json.dumps(DEV), encoding="utf-8")

    def run_cli(self, values: object, *extra: str) -> tuple[int, str]:
        path = self.tmp / "prod.local.json"
        text = values if isinstance(values, str) else json.dumps(values)
        path.write_text(text, encoding="utf-8")
        out = io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(out):
            code = cpc.main([str(path), "--dev-config", str(self.dev), *extra])
        return code, out.getvalue()

    def assertNoValue(self, output: str, values: dict) -> None:
        for key, value in values.items():
            if isinstance(value, str) and len(value) > 6:
                self.assertNotIn(value, output, key)
            for piece in ("LEAKCHECK", "leakcheck", "qwertyuiop", "devdevdev"):
                self.assertNotIn(piece, output)

    def test_exit_codes(self):
        code, out = self.run_cli(GOOD)
        self.assertEqual(code, 0, out)
        code, out = self.run_cli({**GOOD, "TURNSTILE_SITE_KEY": "1x00000000000000000000AA"})
        self.assertEqual(code, 1)
        self.assertIn("ERROR    TURNSTILE_SITE_KEY", out)

    def test_output_never_carries_a_value(self):
        bad = {
            **GOOD,
            "SUPABASE_URL": DEV["SUPABASE_URL"],
            "SUPABASE_PUBLISHABLE_KEY": "sb_secret_LEAKCHECKsecretvalue",
            "R2_PUBLIC_BASE_URL": "http://leakcheck.r2.dev?x=1",
            "SENTRY_DSN": "https://leakcheck:pw@o1.ingest.de.sentry.io/",
            "APP_PUBLIC_URL": "https://leakcheck.example/",
            "EXTRA_LEAKCHECK": "LEAKCHECKextra",
        }
        code, out = self.run_cli(bad)
        self.assertEqual(code, 1)
        self.assertNoValue(out.replace("EXTRA_LEAKCHECK", "EXTRA_KEY"), bad)

    def test_broken_json_shows_only_the_position(self):
        code, out = self.run_cli('{"SUPABASE_PUBLISHABLE_KEY": "sb_secret_LEAKCHECK" ,,}')
        self.assertEqual(code, 1)
        self.assertIn("not valid JSON (line 1", out)
        self.assertNotIn("LEAKCHECK", out)

    def test_missing_file(self):
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            code = cpc.main([str(self.tmp / "nope.json"), "--dev-config", str(self.dev)])
        self.assertEqual(code, 1)
        self.assertIn("does not exist", out.getvalue())

    def test_missing_dev_config_warns(self):
        self.dev.unlink()
        code, out = self.run_cli(GOOD)
        self.assertEqual(code, 0)
        self.assertIn("WARNING", out)

    def test_the_template_itself_fails(self):
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            code = cpc.main([str(cpc.EXAMPLE), "--dev-config", str(self.dev)])
        self.assertEqual(code, 1)
        self.assertIn("template", out.getvalue())

    def test_prod_local_json_is_ignored_by_git(self):
        tracked, ignored = cpc.git_state(ROOT / "app" / "config" / "prod.local.json")
        if tracked is None and ignored is None:
            self.skipTest("git is not available")
        self.assertFalse(tracked)
        self.assertTrue(ignored)


if __name__ == "__main__":
    unittest.main()
