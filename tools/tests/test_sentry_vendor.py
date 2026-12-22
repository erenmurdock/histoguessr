"""A10.7: the self-hosted Sentry JS SDK (app/web/vendor/sentry/) is exactly
the build the locked sentry_flutter injects: same version, same CDN address
(the one the shim rewrites), same bytes (its SHA-384 is the plugin's pinned
Subresource Integrity hash). Offline: reads the pub cache; skipped when the
locked sentry_flutter is not there.

Run from the project root:
    .venv\\Scripts\\python -m unittest discover -s tools/tests -v
"""

from __future__ import annotations

import base64
import hashlib
import os
import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
WEB = ROOT / "app" / "web"
VENDOR = WEB / "vendor" / "sentry"


def locked_version(package: str) -> str:
    lines = (ROOT / "app" / "pubspec.lock").read_text(encoding="utf-8").splitlines()
    start = lines.index(f"  {package}:")
    for line in lines[start + 1 :]:
        m = re.match(r'\s+version: "([^"]+)"', line)
        if m:
            return m.group(1)
    raise AssertionError(f"{package} has no version in pubspec.lock")


def pub_cache() -> Path:
    if os.environ.get("PUB_CACHE"):
        return Path(os.environ["PUB_CACHE"])
    if sys.platform == "win32":
        return Path(os.environ["LOCALAPPDATA"]) / "Pub" / "Cache"
    return Path.home() / ".pub-cache"


class SentryVendor(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        plugin = locked_version("sentry_flutter")
        web = pub_cache() / "hosted" / "pub.dev" / f"sentry_flutter-{plugin}"
        web = web / "lib" / "src" / "web"
        if not web.exists():
            raise unittest.SkipTest(f"pub cache not found: {web}")
        version_src = (web / "sentry_js_sdk_version.dart").read_text("utf-8")
        cls.sdk_version = re.search(
            r"sentryJsSdkVersion = '([^']+)'", version_src
        ).group(1)
        cls.integrity = re.search(
            r"productionIntegrity =\s*'([^']+)'", version_src
        ).group(1)
        bundle_src = (web / "sentry_js_bundle.dart").read_text("utf-8")
        production = bundle_src.split("const productionScripts")[1].split("];")[0]
        cls.cdn_url = re.search(r"'url':\s*'([^']+)'", production).group(1).replace(
            "$jsSdkVersion", cls.sdk_version
        )
        cls.folder = VENDOR / cls.sdk_version

    def test_the_vendored_folder_is_the_plugins_version(self):
        self.assertTrue(self.folder.is_dir(), self.folder)
        others = [p.name for p in VENDOR.iterdir() if p.is_dir()]
        self.assertEqual(others, [self.sdk_version])

    def test_the_bundle_is_byte_for_byte_the_pinned_one(self):
        data = (self.folder / "bundle.tracing.min.js").read_bytes()
        digest = base64.b64encode(hashlib.sha384(data).digest()).decode()
        self.assertEqual(f"sha384-{digest}", self.integrity)

    def test_the_shim_rewrites_exactly_the_plugins_address(self):
        shim = (self.folder / "sentry-self-host.js").read_text("utf-8")
        pairs = re.findall(r'"(https://[^"]+)"\s*:\s*"([^"]+)"', shim)
        self.assertEqual(
            pairs,
            [(self.cdn_url, f"/vendor/sentry/{self.sdk_version}/bundle.tracing.min.js")],
        )
        self.assertTrue(self.cdn_url.endswith("/bundle.tracing.min.js"))

    def test_index_html_loads_this_shim_before_flutter(self):
        html = (WEB / "index.html").read_text("utf-8")
        srcs = re.findall(r'<script\b[^>]*\bsrc="([^"]+)"', html)
        shim = f"/vendor/sentry/{self.sdk_version}/sentry-self-host.js"
        self.assertIn(shim, srcs)
        self.assertLess(srcs.index(shim), srcs.index("flutter_bootstrap.js"))

    def test_checksums_and_license(self):
        sums = (self.folder / "SHA256SUMS").read_text("utf-8").splitlines()
        listed = {}
        for line in filter(None, sums):
            digest, _, name = line.partition("  ")
            listed[name] = digest
        self.assertEqual(
            set(listed),
            {"bundle.tracing.min.js", "sentry-self-host.js", "LICENSE.txt"},
        )
        for name, digest in listed.items():
            data = (self.folder / name).read_bytes()
            self.assertEqual(hashlib.sha256(data).hexdigest(), digest, name)
        self.assertIn("MIT License", (self.folder / "LICENSE.txt").read_text("utf-8"))


if __name__ == "__main__":
    unittest.main()
