"""Tests of the static home page and its files (A9.2). Offline.

Run from the project root:
    .venv\\Scripts\\python -m unittest discover -s landing/tests -v
The font tests need fonttools (content/tools/site/requirements.txt); they are
skipped when it is not installed.
"""

from __future__ import annotations

import re
import sys
import unittest
from pathlib import Path

LANDING = Path(__file__).resolve().parents[1]
ROOT = LANDING.parent
sys.path.insert(0, str(ROOT / "tools"))

import check_site  # noqa: E402

try:
    from fontTools.ttLib import TTFont  # type: ignore
except ImportError:  # pragma: no cover
    TTFont = None

INDEX = (LANDING / "index.html").read_text(encoding="utf-8")
CSS = (LANDING / "styles.css").read_text(encoding="utf-8")


class Structure(unittest.TestCase):
    def test_site_check_has_no_errors(self):
        report = check_site.check_site(LANDING)
        self.assertEqual(report.errors, [], "\n".join(report.errors))

    def test_viewport_allows_zoom(self):
        m = re.search(r'<meta name="viewport" content="([^"]+)"', INDEX)
        self.assertIsNotNone(m)
        self.assertNotIn("user-scalable=no", m.group(1))
        self.assertNotIn("maximum-scale", m.group(1))

    def test_skip_link_and_landmarks(self):
        self.assertIn('class="skip" href="#icerik"', INDEX)
        self.assertIn('<main id="icerik">', INDEX)
        for tag in ("<header", "<nav", "<footer"):
            self.assertIn(tag, INDEX)

    def test_heading_hierarchy(self):
        levels = [int(n) for n in re.findall(r"<h([1-6])", INDEX)]
        self.assertEqual(levels.count(1), 1)
        previous = 1
        for level in levels:
            self.assertLessEqual(level, previous + 1, f"jump to h{level}")
            previous = level

    def test_content_follows_the_decisions(self):
        self.assertIn("Her tur en fazla 10.000 puan", INDEX)
        self.assertIn("Her tur en çok 2 dakika", INDEX)
        self.assertNotIn("Yaklaşık 5 dakika", INDEX)
        self.assertNotIn("ipuçlarını da görürsün", INDEX)
        # Not a link yet; no language switch (the static pages are Turkish only).
        soon = INDEX[INDEX.index("mode-soon") :]
        soon = soon[: soon.index("</article>")]
        self.assertNotIn("<a ", soon)
        self.assertNotRegex(INDEX, r">\s*(EN|TR\s*·\s*EN)\s*<")
        self.assertIn('id="nasil"', INDEX)

    def test_app_links(self):
        for href in ("/oyna", "/gunluk", "/giris"):
            self.assertIn(f'href="{href}"', INDEX)

    def test_narrow_nav_stays_simple(self):
        # Below 640 px only "Oyna" and "Giriş yap" show; the rest is behind
        # nav-extra (display: none until 640 px).
        self.assertRegex(CSS, r"\.nav \.nav-extra\s*\{\s*display:\s*none")
        self.assertRegex(CSS, r"@media \(min-width: 640px\)[^@]*\.nav \.nav-extra")
        self.assertEqual(INDEX.count("nav-extra"), 2)

    def test_hero_is_marked_as_placeholder(self):
        self.assertIn("<!-- PLACEHOLDER:HERO -->", INDEX)
        self.assertIn("Örnek", INDEX)


class NoHorizontalOverflow(unittest.TestCase):
    """A browser is not run here; these rules are what keeps 360 / 390 / 768
    and a sideways 932x430 phone free of a horizontal scrollbar. The real
    measurement is in the A9.2 report (DevTools)."""

    def base_rules(self) -> str:
        """The CSS outside every @media block."""
        return re.sub(r"@media[^{]+\{(?:[^{}]|\{[^{}]*\})*\}", "", CSS)

    def test_no_fixed_width_wider_than_a_phone_outside_media_queries(self):
        for m in re.finditer(
            r"(?<![\w-])(?:min-)?width:\s*(\d+)px", self.base_rules()
        ):
            self.assertLessEqual(int(m.group(1)), 320, m.group(0))

    def test_global_rules(self):
        self.assertIn("box-sizing: border-box", CSS)
        self.assertIn("overflow-wrap: break-word", CSS)
        self.assertRegex(CSS, r"img,\s*svg\s*\{\s*max-width:\s*100%")
        self.assertNotRegex(CSS, r"overflow-x:\s*(scroll|auto)")
        self.assertNotRegex(CSS, r"100vw")

    def test_timeline_stacks_on_a_phone(self):
        base = self.base_rules()
        self.assertRegex(base, r"\.timeline\s*\{[^}]*flex-direction:\s*column")

    def test_hero_is_one_column_until_960(self):
        base = self.base_rules()
        self.assertRegex(base, r"\.hero \.wrap\s*\{[^}]*grid-template-columns:\s*1fr;")
        self.assertRegex(CSS, r"@media \(min-width: 960px\)")

    def test_touch_targets_in_css(self):
        for selector in (r"\.nav a", r"\.btn", r"\.site-footer a", r"\.mode \.more"):
            m = re.search(selector + r"\s*\{[^}]*min-height:\s*(\d+)px", CSS)
            self.assertIsNotNone(m, selector)
            self.assertGreaterEqual(int(m.group(1)), 44, selector)


class Fonts(unittest.TestCase):
    def test_font_faces_are_woff2_with_swap(self):
        faces = re.findall(r"@font-face\s*\{([^}]+)\}", CSS)
        self.assertEqual(len(faces), 5)
        for face in faces:
            self.assertIn("font-display: swap", face)
            self.assertIn('format("woff2")', face)
            self.assertNotRegex(face, r"url\(\s*[\"']?https?:")
            path = re.search(r'url\("([^"]+)"\)', face).group(1)
            self.assertTrue((LANDING / path).exists(), path)
            self.assertTrue(path.endswith(".woff2"))

    def test_critical_fonts_are_preloaded(self):
        for name in ("fraunces-700", "inter-400"):
            self.assertRegex(
                INDEX,
                rf'<link rel="preload" href="fonts/{name}\.woff2" as="font" '
                r'type="font/woff2" crossorigin>',
            )

    def test_licences_are_shipped(self):
        for name in ("OFL-Fraunces.txt", "OFL-Inter.txt"):
            text = (LANDING / "fonts" / name).read_text(encoding="utf-8")
            self.assertIn("SIL OPEN FONT LICENSE", text.upper())

    def test_subsets_are_small(self):
        for font in (LANDING / "fonts").glob("*.woff2"):
            self.assertLess(font.stat().st_size, 40 * 1024, font.name)

    @unittest.skipIf(TTFont is None, "fonttools is not installed")
    def test_subsets_cover_turkish_and_nothing_much_more(self):
        needed = "İıĞğŞşÇçÖöÜü" + "".join(chr(c) for c in range(0x20, 0x7F))
        for font in (LANDING / "fonts").glob("*.woff2"):
            cmap = TTFont(font).getBestCmap()
            for ch in needed:
                self.assertIn(ord(ch), cmap, f"{font.name} lacks {ch!r}")
            # Latin + Turkish only: no Greek / Cyrillic / CJK.
            self.assertFalse(any(0x370 <= cp <= 0x52F or cp >= 0x2E80 for cp in cmap))


class DeploymentFiles(unittest.TestCase):
    def test_headers(self):
        text = (LANDING / "_headers").read_text(encoding="utf-8")
        for line in (
            "X-Content-Type-Options: nosniff",
            "Referrer-Policy: strict-origin-when-cross-origin",
            "X-Frame-Options: DENY",
        ):
            self.assertIn(line, text)
        # CSP is A10's job (it needs the final source list).
        header_lines = [ln for ln in text.splitlines() if not ln.lstrip().startswith("#")]
        self.assertNotIn("Content-Security-Policy", "\n".join(header_lines))

    def test_redirects_rewrite_every_app_route_to_the_app_page(self):
        rules = [
            ln.split()
            for ln in (LANDING / "_redirects").read_text(encoding="utf-8").splitlines()
            if ln.strip() and not ln.startswith("#")
        ]
        for src, dst, status in rules:
            self.assertEqual((dst, status), ("/app.html", "200"), src)
        sources = {r[0] for r in rules}
        for route in ("/oyna", "/gunluk", "/giris", "/giris/*", "/profil",
                      "/admin", "/admin/*", "/oyun/*"):
            self.assertIn(route, sources)
        self.assertNotIn("/", sources)

    def test_robots_is_minimal(self):
        lines = [
            ln
            for ln in (LANDING / "robots.txt").read_text(encoding="utf-8").splitlines()
            if ln.strip()
        ]
        self.assertEqual(
            lines,
            ["User-agent: *", "Allow: /", "Sitemap: https://[ALAN ADI]/sitemap.xml"],
        )

    def test_sitemap_lists_only_the_static_home_page_for_now(self):
        locs = re.findall(
            r"<loc>([^<]+)</loc>", (LANDING / "sitemap.xml").read_text(encoding="utf-8")
        )
        self.assertEqual(locs, ["https://[ALAN ADI]/"])


if __name__ == "__main__":
    unittest.main()
