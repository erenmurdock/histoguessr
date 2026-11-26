"""Tests of tools/check_site.py (A9.2): the production guard, the robots /
sitemap / noindex rules and the page checks. Offline; standard library plus
Pillow (for the clean-site fixture's replacement images).

Run from the project root:
    .venv\\Scripts\\python -m unittest discover -s tools/tests -v
"""

from __future__ import annotations

import re
import shutil
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))

import check_site  # noqa: E402
from PIL import Image  # noqa: E402

SITE_URL = "https://histoguessr.example"
LEGAL = ("kaynaklar", "kvkk", "gizlilik", "kosullar", "iletisim")


def make_site(dest: Path) -> Path:
    """A copy of landing/ plus what build_site.ps1 adds: the Flutter app page
    (noindex) and its icons (the placeholder icons of app/web)."""
    site = dest / "site"
    shutil.copytree(ROOT / "landing", site, ignore=shutil.ignore_patterns("tests"))
    (site / "app.html").write_text(
        '<!DOCTYPE html><html><head><meta name="robots" content="noindex">'
        "</head><body></body></html>",
        encoding="utf-8",
    )
    shutil.copytree(ROOT / "app" / "web" / "icons", site / "icons")
    return site


def clean_png(path: Path) -> None:
    """Replaces a placeholder PNG by a marker-free one ("real artwork")."""
    with Image.open(path) as img:
        pixels = img.convert("RGB")
    pixels.save(path)  # re-saved without the text chunks


LEGAL_PLACEHOLDERS = (
    "[VERİ SORUMLUSU ADI]",
    "[ADRES]",
    "[E-POSTA]",
    "[VERGİ/MERSİS NO]",
    "[SAKLAMA SÜRESİ]",
    "[YAŞ SINIRI]",
    "[VERBİS DURUMU]",
    "[YETKİLİ MAHKEME]",
    "[YÜRÜRLÜK TARİHİ]",
    "[KURUM LİSTESİ]",
    "[E-POSTA SAĞLAYICISI]",
    "[AVUKAT KONTROLÜ]",
)


def finish_legal_page(path: Path) -> None:
    """What the approved final page looks like: no draft banner, every
    bracketed placeholder replaced by a value."""
    html = path.read_text(encoding="utf-8")
    html = re.sub(r'<div class="draft-banner".*?</div>\n?', "", html, flags=re.S)
    html = check_site.BRACKET_PLACEHOLDER.sub("Deger", html)
    path.write_text(html, encoding="utf-8")


def make_clean_site(dest: Path) -> Path:
    """A site without any placeholder, as a finished build would be."""
    site = make_site(dest)
    pngs = [
        site / "og-image.png",
        site / "favicon.png",
        site / "apple-touch-icon.png",
        *(site / "icons").glob("*.png"),
    ]
    for png in pngs:
        clean_png(png)
    svg = site / "favicon.svg"
    svg.write_text(
        svg.read_text(encoding="utf-8").replace("<!-- PLACEHOLDER:ICONS -->\n", ""),
        encoding="utf-8",
    )
    index = site / "index.html"
    html = index.read_text(encoding="utf-8")
    html = html.replace("<!-- PLACEHOLDER:HERO -->\n", "")
    html = re.sub(r'href="#PLACEHOLDER:LEGAL-(\w+)"', r'href="/\1"', html)
    index.write_text(html, encoding="utf-8")
    for name in LEGAL:
        finish_legal_page(site / f"{name}.html")
    return site


def edit(path: Path, old: str, new: str) -> None:
    text = path.read_text(encoding="utf-8")
    assert old in text, f"{old!r} not in {path.name}"
    path.write_text(text.replace(old, new, 1), encoding="utf-8")


class Base(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self._tmp.cleanup)
        self.tmp = Path(self._tmp.name)

    def prod(self, site: Path, url: str | None = SITE_URL) -> check_site.Report:
        return check_site.check_site(site, production=True, site_url=url)

    def joined(self, items: list[str]) -> str:
        return "\n".join(items)

    def fresh(self) -> Path:
        """Another clean site in its own temp folder (for subTests)."""
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        return make_clean_site(Path(tmp.name))


class DevelopmentBuild(Base):
    def test_landing_only_warns_about_leftovers(self):
        report = check_site.check_site(make_site(self.tmp))
        self.assertEqual(report.errors, [], self.joined(report.errors))
        text = self.joined(report.warnings)
        for needle in (
            "[ALAN ADI]",
            "PLACEHOLDER:HERO",
            "PLACEHOLDER:OG",
            "PLACEHOLDER:ICONS",
            "[E-POSTA SAĞLAYICISI]",
            "TASLAK (draft) banner",
        ):
            self.assertIn(needle, text)


class ProductionGuard(Base):
    """Every placeholder kind fails a production build on its own."""

    def test_unfinished_site_fails_with_every_kind_of_leftover(self):
        report = self.prod(make_site(self.tmp))
        self.assertFalse(report.ok)
        text = self.joined(report.errors)
        for needle in (
            "PLACEHOLDER:HERO",
            "PLACEHOLDER:OG",
            "PLACEHOLDER:ICONS",
            "[VERİ SORUMLUSU ADI]",
            "TASLAK (draft) banner",
        ):
            self.assertIn(needle, text)

    def test_clean_site_passes(self):
        report = self.prod(make_clean_site(self.tmp))
        self.assertEqual(report.errors, [], self.joined(report.errors))
        # Analytics is optional: without a beacon a production build only warns.
        self.assertEqual(len(report.warnings), 1, report.warnings)
        self.assertIn("analytics beacon", report.warnings[0])

    def test_site_url_is_required(self):
        report = self.prod(make_clean_site(self.tmp), url=None)
        self.assertIn("--site-url", self.joined(report.errors))

    def test_site_url_replaces_the_address_placeholder(self):
        site = make_clean_site(self.tmp)
        self.prod(site)
        for name in ("index.html", "robots.txt", "sitemap.xml"):
            text = (site / name).read_text(encoding="utf-8")
            self.assertNotIn("[ALAN ADI]", text, name)
        robots = (site / "robots.txt").read_text(encoding="utf-8")
        self.assertIn(f"{SITE_URL}/sitemap.xml", robots)

    def test_a_leftover_bracket_placeholder_fails(self):
        site = make_clean_site(self.tmp)
        edit(site / "kvkk.html", "</main>", "<p>[VERİ SORUMLUSU ADI]</p></main>")
        self.assertIn("[VERİ SORUMLUSU ADI]", self.joined(self.prod(site).errors))

    def test_json_arrays_are_not_mistaken_for_placeholders(self):
        # The home page's JSON-LD has arrays; a clean site must stay clean.
        report = self.prod(make_clean_site(self.tmp))
        self.assertNotIn("Bilgi oyunu", self.joined(report.errors + report.warnings))

    def test_hero_marker_fails(self):
        site = make_clean_site(self.tmp)
        edit(site / "index.html", "<main", "<!-- PLACEHOLDER:HERO -->\n<main")
        self.assertIn("PLACEHOLDER:HERO", self.joined(self.prod(site).errors))

    def test_share_image_placeholder_fails(self):
        site = make_clean_site(self.tmp)
        shutil.copyfile(ROOT / "landing" / "og-image.png", site / "og-image.png")
        errors = self.joined(self.prod(site).errors)
        self.assertIn("og-image.png: marker PLACEHOLDER:OG", errors)

    def test_each_app_icon_placeholder_fails(self):
        for name in (
            "Icon-192.png",
            "Icon-512.png",
            "Icon-maskable-192.png",
            "Icon-maskable-512.png",
        ):
            with self.subTest(name):
                site = self.fresh()
                shutil.copyfile(
                    ROOT / "app" / "web" / "icons" / name, site / "icons" / name
                )
                self.assertIn(
                    f"icons/{name}: marker PLACEHOLDER:ICONS",
                    self.joined(self.prod(site).errors),
                )

    def test_favicon_placeholders_fail(self):
        for name in ("favicon.png", "apple-touch-icon.png"):
            with self.subTest(name):
                site = self.fresh()
                shutil.copyfile(ROOT / "landing" / name, site / name)
                self.assertIn(
                    f"{name}: marker PLACEHOLDER:ICONS",
                    self.joined(self.prod(site).errors),
                )

    def test_svg_favicon_placeholder_fails(self):
        site = make_clean_site(self.tmp)
        shutil.copyfile(ROOT / "landing" / "favicon.svg", site / "favicon.svg")
        errors = self.joined(self.prod(site).errors)
        self.assertIn("favicon.svg: marker PLACEHOLDER:ICONS", errors)

    def test_footer_placeholder_link_fails(self):
        site = make_clean_site(self.tmp)
        edit(site / "index.html", 'href="/kvkk"', 'href="#PLACEHOLDER:LEGAL-kvkk"')
        self.assertIn("PLACEHOLDER:LEGAL-kvkk", self.joined(self.prod(site).errors))

    def test_each_legal_placeholder_fails_on_its_own(self):
        for placeholder in LEGAL_PLACEHOLDERS:
            with self.subTest(placeholder=placeholder):
                site = self.fresh()
                edit(site / "kvkk.html", "<h1>", f"<h1>{placeholder} ")
                self.assertIn(placeholder, self.joined(self.prod(site).errors))

    def test_every_legal_placeholder_is_caught_by_the_rule(self):
        for placeholder in LEGAL_PLACEHOLDERS:
            with self.subTest(placeholder=placeholder):
                self.assertRegex(placeholder, check_site.BRACKET_PLACEHOLDER)

    def test_legal_page_draft_banner_fails_on_its_own(self):
        site = self.fresh()
        edit(site / "kosullar.html", "<h1>", "<p data-draft>TASLAK</p><h1>")
        self.assertIn("kosullar.html: TASLAK", self.joined(self.prod(site).errors))

    def test_draft_banner_fails(self):
        site = make_clean_site(self.tmp)
        edit(
            site / "kvkk.html",
            "<main",
            '<p class="draft-banner">TASLAK – hukukçu kontrolü gerekir</p>\n<main',
        )
        self.assertIn("TASLAK", self.joined(self.prod(site).errors))


class SiteRules(Base):
    def test_robots_may_not_disallow(self):
        site = make_clean_site(self.tmp)
        (site / "robots.txt").write_text(
            "User-agent: *\nAllow: /\nDisallow: /admin\n\n"
            "Sitemap: https://[ALAN ADI]/sitemap.xml\n",
            encoding="utf-8",
        )
        self.assertIn("Disallow", self.joined(self.prod(site).errors))

    def test_robots_needs_allow_and_sitemap(self):
        site = make_clean_site(self.tmp)
        (site / "robots.txt").write_text("User-agent: *\n", encoding="utf-8")
        errors = self.joined(self.prod(site).errors)
        self.assertIn("Allow: /", errors)
        self.assertIn("Sitemap", errors)

    def test_sitemap_may_not_list_app_routes(self):
        for route in ("oyna", "gunluk", "giris", "profil", "admin"):
            with self.subTest(route):
                site = self.fresh()
                edit(
                    site / "sitemap.xml",
                    "</urlset>",
                    f"<url><loc>https://[ALAN ADI]/{route}</loc></url></urlset>",
                )
                self.assertIn(
                    "app (noindex) route", self.joined(self.prod(site).errors)
                )

    def test_sitemap_may_not_list_a_noindex_static_page(self):
        site = make_clean_site(self.tmp)
        edit(
            site / "kvkk.html",
            "<head>",
            '<head>\n<meta name="robots" content="noindex">',
        )
        edit(
            site / "sitemap.xml",
            "</urlset>",
            "<url><loc>https://[ALAN ADI]/kvkk</loc></url></urlset>",
        )
        self.assertIn("noindex", self.joined(self.prod(site).errors))

    def test_sitemap_lists_only_existing_static_pages(self):
        site = make_clean_site(self.tmp)
        edit(
            site / "sitemap.xml",
            "</urlset>",
            "<url><loc>https://[ALAN ADI]/yok</loc></url></urlset>",
        )
        self.assertIn("does not exist", self.joined(self.prod(site).errors))

    def test_the_app_page_must_be_noindex(self):
        site = make_clean_site(self.tmp)
        (site / "app.html").write_text("<html><head></head></html>", encoding="utf-8")
        self.assertIn("app.html must carry", self.joined(self.prod(site).errors))

    def test_the_home_page_must_not_be_noindex(self):
        site = make_clean_site(self.tmp)
        edit(
            site / "index.html",
            "<head>",
            '<head>\n<meta name="robots" content="noindex">',
        )
        self.assertIn("must not be noindex", self.joined(self.prod(site).errors))

    def test_no_third_party_request_from_a_static_page(self):
        site = make_clean_site(self.tmp)
        edit(
            site / "index.html",
            '<link rel="stylesheet" href="styles.css">',
            '<link rel="stylesheet" href="https://fonts.googleapis.com/css2">',
        )
        self.assertIn("third-party", self.joined(self.prod(site).errors))

    def test_missing_h1_alt_and_broken_links_are_errors(self):
        site = make_clean_site(self.tmp)
        index = site / "index.html"
        html = index.read_text(encoding="utf-8")
        html = html.replace("<h1", "<h2").replace("</h1>", "</h2>")
        html = html.replace("</main>", '<img src="x.png"><a href="#yok">x</a></main>')
        index.write_text(html, encoding="utf-8")
        errors = self.joined(self.prod(site).errors)
        self.assertIn("exactly one <h1>", errors)
        self.assertIn("without alt", errors)
        self.assertIn("missing id #yok", errors)


class CommandLine(Base):
    def test_exit_codes(self):
        clean = make_clean_site(self.tmp)
        args = ["--production", "--site-url", SITE_URL]
        self.assertEqual(check_site.main([str(clean), *args]), 0)
        other = self.tmp / "other"
        other.mkdir()
        unfinished = make_site(other)
        self.assertEqual(check_site.main([str(unfinished), *args]), 1)
        self.assertEqual(check_site.main([str(unfinished)]), 0)  # dev: warnings


if __name__ == "__main__":
    unittest.main()
