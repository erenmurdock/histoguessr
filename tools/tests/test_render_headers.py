"""Tests of tools/render_headers.py (A10.7): the CSP sources taken from the
define file, the rendered `_headers`, the Report-Only switch and the model of
how Cloudflare Pages applies `_headers`. Offline, standard library only.

Run from the project root:
    .venv\\Scripts\\python -m unittest discover -s tools/tests -v
"""

from __future__ import annotations

import contextlib
import io
import json
import shutil
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))

import render_headers as rh  # noqa: E402
from test_check_site import DEFINES  # noqa: E402

TEMPLATE = (ROOT / "landing" / "_headers").read_text(encoding="utf-8")


def sources(policy: str) -> dict[str, list[str]]:
    out = {}
    for part in policy.split(";"):
        words = part.split()
        if words:
            out[words[0]] = words[1:]
    return out


class Origins(unittest.TestCase):
    def test_each_field_is_reduced_to_its_origin(self):
        o = rh.origins_from_defines(DEFINES)
        self.assertEqual(o["__SUPABASE_ORIGIN__"], "https://abcdefgh.supabase.co")
        self.assertEqual(o["__R2_ORIGIN__"], "https://img.histoguessr.example")
        self.assertEqual(o["__MAP_ORIGIN__"], "https://tiles.openfreemap.org")
        # Only the Sentry host: the DSN's key and project are not in the policy.
        self.assertEqual(o["__SENTRY_ORIGIN__"], "https://o42.ingest.de.sentry.io")

    def test_secrets_are_never_read_into_the_policy(self):
        policy = rh.app_policy(rh.origins_from_defines(DEFINES))
        self.assertNotIn("0123456789abcdef", policy)
        self.assertNotIn("sb_publishable", policy)
        self.assertNotIn("/styles/liberty", policy)

    def test_no_sentry_means_no_sentry_source(self):
        defines = dict(DEFINES, SENTRY_DSN="")
        o = rh.origins_from_defines(defines)
        self.assertEqual(o["__SENTRY_ORIGIN__"], "")
        policy = rh.app_policy(o)
        self.assertNotIn("sentry", policy)
        self.assertNotIn("__", policy)
        self.assertNotIn("  ", policy)
        self.assertNotIn(" ;", policy)

    def test_a_missing_required_field_keeps_its_marker(self):
        defines = dict(DEFINES)
        del defines["R2_PUBLIC_BASE_URL"]
        policy = rh.app_policy(rh.origins_from_defines(defines))
        self.assertIn("__R2_ORIGIN__", policy)

    def test_only_https_addresses(self):
        for bad in (
            "http://abc.supabase.co",
            "ftp://x.example",
            "abc.supabase.co",
            "https://",
            "https://bad host.example",
        ):
            with self.subTest(bad), self.assertRaises(rh.DefineError) as ctx:
                rh.origin_of("SUPABASE_URL", bad)
            self.assertIn("SUPABASE_URL", str(ctx.exception))

    def test_error_messages_never_carry_the_value(self):
        dsn = "http://secretkey123@o1.ingest.de.sentry.io/1"
        with self.assertRaises(rh.DefineError) as ctx:
            rh.origin_of("SENTRY_DSN", dsn)
        self.assertNotIn("secretkey123", str(ctx.exception))

    def test_port_is_kept(self):
        self.assertEqual(
            rh.origin_of("X", "https://a.example:8443/p?q=1"), "https://a.example:8443"
        )


class Policies(unittest.TestCase):
    def test_static_policy_is_the_agreed_one(self):
        self.assertEqual(
            rh.STATIC_CSP,
            "default-src 'self'; "
            "script-src 'self' https://static.cloudflareinsights.com; "
            "connect-src 'self' https://cloudflareinsights.com; "
            "img-src 'self' data:; style-src 'self'; font-src 'self'; "
            "frame-ancestors 'none'; base-uri 'self'; form-action 'self'; "
            "object-src 'none'",
        )

    def test_app_policy_allows_only_what_the_app_needs(self):
        d = sources(rh.app_policy(rh.origins_from_defines(DEFINES)))
        self.assertEqual(
            d["script-src"],
            ["'self'", "'wasm-unsafe-eval'", "https://challenges.cloudflare.com"],
        )
        self.assertEqual(d["style-src"], ["'self'", "'unsafe-inline'"])
        self.assertEqual(
            d["img-src"],
            ["'self'", "data:", "blob:", "https://img.histoguessr.example"],
        )
        self.assertEqual(
            d["connect-src"],
            [
                "'self'",
                "https://abcdefgh.supabase.co",
                "https://img.histoguessr.example",
                "https://tiles.openfreemap.org",
                "https://o42.ingest.de.sentry.io",
            ],
        )
        self.assertEqual(d["worker-src"], ["'self'"])
        self.assertEqual(d["frame-src"], ["https://challenges.cloudflare.com"])
        self.assertEqual(d["font-src"], ["'self'"])
        for name in ("object-src", "frame-ancestors"):
            self.assertEqual(d[name], ["'none'"])
        text = rh.APP_CSP
        for banned in ("'unsafe-eval'", "wss:", "gstatic", "unpkg", "*"):
            self.assertNotIn(banned, text)

    def test_meta_policy_drops_frame_ancestors(self):
        meta = rh.meta_policy(rh.STATIC_CSP)
        self.assertNotIn("frame-ancestors", meta)
        self.assertIn("object-src 'none'", meta)


class Render(unittest.TestCase):
    def test_both_tokens_are_replaced(self):
        text = rh.active_text(rh.render(TEMPLATE, rh.origins_from_defines(DEFINES)))
        self.assertNotIn("__", text)
        self.assertEqual(text.count(rh.STATIC_CSP), 7)  # 6 pages + 404.html
        self.assertEqual(text.count("Content-Security-Policy:"), 7 + 9)

    def test_report_only(self):
        text = rh.render(
            TEMPLATE, rh.origins_from_defines(DEFINES), report_only=True
        )
        self.assertEqual(text.count("Content-Security-Policy-Report-Only:"), 16)
        self.assertNotIn("  Content-Security-Policy:", text)

    def test_lines_fit_the_pages_limit(self):
        text = rh.render(TEMPLATE, rh.origins_from_defines(DEFINES))
        self.assertLessEqual(max(len(ln) for ln in text.splitlines()), 2000)
        self.assertLessEqual(len(rh.parse_headers(text)), 100)

    def test_command_line(self):
        with tempfile.TemporaryDirectory() as tmp:
            site = Path(tmp)
            shutil.copy(ROOT / "landing" / "_headers", site / "_headers")
            defines = site / "defines.json"
            defines.write_text(json.dumps(DEFINES), encoding="utf-8")
            out = io.StringIO()
            with contextlib.redirect_stdout(out):
                code = rh.main([str(site), "--define-file", str(defines)])
            self.assertEqual(code, 0)
            self.assertIn("all sources set", out.getvalue())
            self.assertNotIn("0123456789abcdef", out.getvalue())
            rendered = (site / "_headers").read_text(encoding="utf-8")
            self.assertNotIn("__", rh.active_text(rendered))

            bad = site / "bad.json"
            bad.write_text(json.dumps(dict(DEFINES, SUPABASE_URL="http://x")))
            shutil.copy(ROOT / "landing" / "_headers", site / "_headers")
            err = io.StringIO()
            with contextlib.redirect_stderr(err):
                self.assertEqual(rh.main([str(site), "--define-file", str(bad)]), 1)
            self.assertIn("SUPABASE_URL", err.getvalue())


class PagesModel(unittest.TestCase):
    RULES = rh.parse_headers(
        "/*\n  A: 1\n  Cache-Control: no-cache\n"
        "/assets/*\n  ! Cache-Control\n  B: 2\n"
        "/assets/*.png\n  Cache-Control: max-age=9\n"
        "/user/:id\n  C: 3\n"
        "/x\n  A: 4\n"
    )

    def test_every_matching_rule_applies_and_values_merge(self):
        h = rh.headers_for(self.RULES, "/x")
        self.assertEqual(h["a"], ["1", "4"])  # Pages would send "1, 4"

    def test_detach_drops_only_earlier_values(self):
        h = rh.headers_for(self.RULES, "/assets/a/b.png")
        self.assertEqual(h["cache-control"], ["max-age=9"])
        self.assertEqual(h["b"], ["2"])

    def test_splat_is_greedy_and_placeholder_stops_at_slash(self):
        self.assertIn("c", rh.headers_for(self.RULES, "/user/42"))
        self.assertNotIn("c", rh.headers_for(self.RULES, "/user/42/x"))
        self.assertIn("b", rh.headers_for(self.RULES, "/assets/deep/er/file"))

    def test_slash_splat_does_not_match_the_bare_path(self):
        rules = rh.parse_headers("/giris/*\n  A: 1\n")
        self.assertEqual(rh.headers_for(rules, "/giris"), {})
        self.assertEqual(rh.headers_for(rules, "/giris/donus"), {"a": ["1"]})


if __name__ == "__main__":
    unittest.main()
