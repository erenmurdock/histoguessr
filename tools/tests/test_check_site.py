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
import render_headers  # noqa: E402
from PIL import Image  # noqa: E402
from PIL.PngImagePlugin import PngInfo  # noqa: E402

SITE_URL = "https://histoguessr.example"
# The public fields of a --dart-define-from-file JSON (A10.7 CSP sources).
DEFINES = {
    "SUPABASE_URL": "https://abcdefgh.supabase.co",
    "SUPABASE_PUBLISHABLE_KEY": "sb_publishable_never_read",
    "R2_PUBLIC_BASE_URL": "https://img.histoguessr.example/",
    "MAP_STYLE_URL": "https://tiles.openfreemap.org/styles/liberty",
    "SENTRY_DSN": "https://0123456789abcdef@o42.ingest.de.sentry.io/7",
}
LEGAL = ("kaynaklar", "kvkk", "gizlilik", "kosullar", "iletisim")


def make_site(dest: Path) -> Path:
    """A copy of landing/ plus what build_site.ps1 adds: the Flutter app page
    (noindex, share tags, icon links) and the icons of app/web. The page's
    script tags come with add_flutter_build."""
    site = dest / "site"
    shutil.copytree(ROOT / "landing", site, ignore=shutil.ignore_patterns("tests"))
    html = (ROOT / "app" / "web" / "index.html").read_text(encoding="utf-8")
    html = re.sub(r"<script\b[^>]*></script>", "", html)
    (site / "app.html").write_text(html, encoding="utf-8")
    shutil.copytree(ROOT / "app" / "web" / "icons", site / "icons")
    return site


def mark_png(path: Path, marker: str) -> None:
    """Turns a PNG back into a marked placeholder (text chunk)."""
    info = PngInfo()
    info.add_text("Comment", marker)
    with Image.open(path) as img:
        pixels = img.convert("RGB")
    pixels.save(path, pnginfo=info)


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
    # The domain stays: --site-url fills it in.
    html = check_site.BRACKET_PLACEHOLDER.sub(
        lambda m: m.group(0) if m.group(0) == "[ALAN ADI]" else "Deger", html
    )
    path.write_text(html, encoding="utf-8")


def make_clean_site(dest: Path) -> Path:
    """A site without any placeholder, as a finished build would be."""
    site = make_site(dest)
    index = site / "index.html"
    html = index.read_text(encoding="utf-8")
    html = re.sub(r'href="#PLACEHOLDER:LEGAL-(\w+)"', r'href="/\1"', html)
    index.write_text(html, encoding="utf-8")
    for name in LEGAL:
        finish_legal_page(site / f"{name}.html")
    render_site_headers(site)
    return site


def render_site_headers(site: Path, defines: dict | None = None) -> None:
    """What build_site.ps1 does with -DefineFile."""
    path = site / "_headers"
    values = DEFINES if defines is None else defines
    origins = render_headers.origins_from_defines(values)
    path.write_text(
        render_headers.render(path.read_text(encoding="utf-8"), origins),
        encoding="utf-8",
    )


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


class StaticScripts(Base):
    """A12.4a: the home page's own script, srcset requests, local files."""

    def test_clean_site_has_the_home_script(self):
        site = make_clean_site(self.tmp)
        html = (site / "nasil-oynanir.html").read_text(encoding="utf-8")
        self.assertIn('<script src="home.js" defer></script>', html)
        self.assertNotIn("PLACEHOLDER:HERO", html)
        self.assertEqual(self.prod(site).errors, [])

    def test_unlisted_script_is_an_error(self):
        site = make_clean_site(self.tmp)
        (site / "extra.js").write_text("1;\n", encoding="utf-8")
        edit(site / "nasil-oynanir.html", "</body>", '<script src="extra.js" defer></script></body>')
        self.assertIn("extra.js is not allowed", self.joined(self.prod(site).errors))

    def test_home_script_on_another_page_is_an_error(self):
        site = make_clean_site(self.tmp)
        edit(site / "kvkk.html", "</body>", '<script src="home.js" defer></script></body>')
        self.assertIn(
            "kvkk.html: script home.js is not allowed",
            self.joined(self.prod(site).errors),
        )

    def test_script_must_be_deferred(self):
        site = make_clean_site(self.tmp)
        edit(site / "nasil-oynanir.html", '<script src="home.js" defer>', '<script src="home.js">')
        self.assertIn("must be loaded with defer", self.joined(self.prod(site).errors))

    def test_forbidden_apis_in_the_script_are_errors(self):
        for snippet in (
            "fetch('/x')",
            "new XMLHttpRequest()",
            "navigator.sendBeacon('/x')",
            "document.cookie = 'a=1'",
            "localStorage.setItem('a', 1)",
            "sessionStorage.a = 1",
            "eval('1')",
            "new Function('return 1')",
            "el.innerHTML = 'x'",
            "new WebSocket('wss://x')",
            "import('./x.js')",
        ):
            with self.subTest(snippet):
                site = self.fresh()
                with (site / "home.js").open("a", encoding="utf-8") as f:
                    f.write(f"\n{snippet};\n")
                self.assertIn(
                    "home.js: forbidden API",
                    self.joined(self.prod(site).errors),
                )

    def test_account_script_may_read_only_its_one_key(self):
        call = "win.localStorage.getItem('flutter.histoguessr.account.v1')"
        for old, new in (
            (call, "win.localStorage.getItem('sb-x-auth-token')"),
            (call, call + " && win.localStorage.length"),
            (call, call + " && " + call),
            (call, "win.sessionStorage.getItem('flutter.histoguessr.account.v1')"),
        ):
            with self.subTest(new):
                site = self.fresh()
                edit(site / "account.js", old, new)
                self.assertIn(
                    "account.js: forbidden API", self.joined(self.prod(site).errors)
                )
        site = self.fresh()
        with (site / "home.js").open("a", encoding="utf-8") as f:
            f.write(f"\n{call};\n")
        self.assertIn("home.js: forbidden API", self.joined(self.prod(site).errors))

    def test_third_party_srcset_is_an_error(self):
        site = make_clean_site(self.tmp)
        edit(site / "nasil-oynanir.html", 'srcset="home/ny-800.webp', 'srcset="https://cdn.example/ny.webp 800w, home/ny-800.webp')
        self.assertIn(
            "third-party source request: https://cdn.example/ny.webp",
            self.joined(self.prod(site).errors),
        )

    def test_missing_local_resource_is_an_error(self):
        site = make_clean_site(self.tmp)
        (site / "home" / "berlin-800.webp").unlink()
        self.assertIn(
            "resource missing from the site: home/berlin-800.webp",
            self.joined(self.prod(site).errors),
        )

    def test_style_and_script_must_be_no_cache(self):
        for name in ("styles.css", "film.css", "years.js", "account.js", "home.js", "nojs.css"):
            with self.subTest(name):
                site = self.fresh()
                edit(
                    site / "_headers",
                    f"/{name}\n  Cache-Control: no-cache",
                    f"/{name}\n  Cache-Control: public, max-age=3600",
                )
                self.assertIn(
                    f"/{name}: unversioned style/script must be no-cache",
                    self.joined(self.prod(site).errors),
                )

    def test_sidney_photo_is_not_requested_by_the_page(self):
        # Only the "one more photo" button loads it (home.js).
        html = (ROOT / "landing" / "nasil-oynanir.html").read_text(encoding="utf-8")
        self.assertNotIn("sidney", html)


class ShareImageAndIcons(Base):
    """A12.5: one link preview image and one icon set on every page."""

    PAGES = ("index.html", "nasil-oynanir.html", "kvkk.html", "app.html")

    def test_built_pages_carry_the_full_address(self):
        site = make_clean_site(self.tmp)
        self.assertEqual(self.prod(site).errors, [])
        for path in [*check_site.static_pages(site), site / "app.html"]:
            with self.subTest(path.name):
                meta = check_site._parse(path).meta
                for key in ("og:image", "twitter:image"):
                    self.assertEqual(meta[key], f"{SITE_URL}/og-image.jpg")

    def test_wrong_share_tags_are_errors(self):
        url = "https://[ALAN ADI]/og-image.jpg"
        changes = (
            ("og:image", f'"og:image" content="{url}"', '"og:image" content="/og-image.jpg"'),
            ("twitter:image", f'"twitter:image" content="{url}"', '"twitter:image" content="og-image.jpg"'),
            ("og:image:type", 'content="image/jpeg"', 'content="image/png"'),
            ("og:image:width", 'content="1200"', 'content="1201"'),
            ("og:image:height", 'content="630"', 'content="631"'),
        )
        # Every error names its page and tag, so one site carries them all.
        site = make_clean_site(self.tmp)
        for page in self.PAGES:
            for _, old, new in changes:
                edit(site / page, old, new)
        errors = self.joined(self.prod(site).errors)
        for page in self.PAGES:
            for key, _, _ in changes:
                with self.subTest(page=page, key=key):
                    self.assertIn(f"{page}: meta {key} must be", errors)

    def test_missing_alt_text_is_an_error(self):
        site = make_clean_site(self.tmp)
        path = site / "app.html"
        text = path.read_text(encoding="utf-8")
        path.write_text(
            re.sub(r'<meta property="og:image:alt"[^>]*>', "", text), encoding="utf-8"
        )
        self.assertIn("app.html: og:image:alt", self.joined(self.prod(site).errors))

    def test_share_image_must_exist_with_its_size(self):
        site = make_clean_site(self.tmp)
        image = site / "og-image.jpg"
        self.assertEqual(check_site.jpeg_size(image.read_bytes()), (1200, 630))
        Image.new("RGB", (600, 315)).save(image)
        self.assertIn("not a 1200x630 JPEG", self.joined(self.prod(site).errors))
        image.unlink()
        self.assertIn("og-image.jpg is missing", self.joined(self.prod(site).errors))

    def test_share_address_must_be_https(self):
        errors = self.prod(make_clean_site(self.tmp), url="http://a.example").errors
        self.assertIn("needs an https address", self.joined(errors))

    def test_app_page_is_shared_as_pastpin_without_one_address(self):
        site = make_clean_site(self.tmp)
        edit(
            site / "app.html",
            '<meta property="og:title" content="PastPin',
            '<meta property="og:url" content="https://x/oyna">'
            '<meta property="og:title" content="Oyun',
        )
        errors = self.joined(self.prod(site).errors)
        self.assertIn("og:title must start with PastPin", errors)
        self.assertIn("app.html: no og:url", errors)

    def test_every_page_links_the_icons(self):
        site = make_clean_site(self.tmp)
        pages = (*self.PAGES, "404.html")
        for page in pages:
            edit(site / page, 'favicon-32.png"', 'eski.png"')
        errors = self.joined(self.prod(site).errors)
        for page in pages:
            with self.subTest(page):
                self.assertIn(f"{page}: icon links differ", errors)

    def test_missing_icon_file_is_an_error(self):
        site = make_clean_site(self.tmp)
        (site / "favicon-16.png").unlink()
        self.assertIn(
            "app.html: icon file missing from the site: favicon-16.png",
            self.joined(self.prod(site).errors),
        )


class DevelopmentBuild(Base):
    def test_landing_only_warns_about_leftovers(self):
        report = check_site.check_site(make_site(self.tmp))
        self.assertEqual(report.errors, [], self.joined(report.errors))
        text = self.joined(report.warnings)
        for needle in (
            "[ALAN ADI]",
            "[E-POSTA SAĞLAYICISI]",
            "TASLAK (draft) banner",
        ):
            self.assertIn(needle, text)
        # A12.5: the icons and the share image are real.
        self.assertNotIn("PLACEHOLDER:", text)


class ProductionGuard(Base):
    """Every placeholder kind fails a production build on its own."""

    def test_unfinished_site_fails_with_every_kind_of_leftover(self):
        report = self.prod(make_site(self.tmp))
        self.assertFalse(report.ok)
        text = self.joined(report.errors)
        for needle in (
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
        with (site / "og-image.jpg").open("ab") as f:
            f.write(b"PLACEHOLDER:OG")
        errors = self.joined(self.prod(site).errors)
        self.assertIn("og-image.jpg: marker PLACEHOLDER:OG", errors)

    def test_each_app_icon_placeholder_fails(self):
        for name in (
            "Icon-192.png",
            "Icon-512.png",
            "Icon-maskable-192.png",
            "Icon-maskable-512.png",
        ):
            with self.subTest(name):
                site = self.fresh()
                mark_png(site / "icons" / name, "PLACEHOLDER:ICONS")
                self.assertIn(
                    f"icons/{name}: marker PLACEHOLDER:ICONS",
                    self.joined(self.prod(site).errors),
                )

    def test_favicon_placeholders_fail(self):
        for name in ("favicon.png", "apple-touch-icon.png"):
            with self.subTest(name):
                site = self.fresh()
                mark_png(site / name, "PLACEHOLDER:ICONS")
                self.assertIn(
                    f"{name}: marker PLACEHOLDER:ICONS",
                    self.joined(self.prod(site).errors),
                )

    def test_svg_favicon_placeholder_fails(self):
        site = make_clean_site(self.tmp)
        with (site / "favicon.svg").open("a", encoding="utf-8") as f:
            f.write("<!-- PLACEHOLDER:ICONS -->")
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
        for route in ("oyna", "gunluk", "giris", "profil", "admin", "oda"):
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
        edit(site / "app.html", '<meta name="robots" content="noindex">', "")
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


def add_flutter_build(site: Path, *, local_canvaskit: bool = True) -> None:
    """The parts of a real `flutter build web` the A10.7 checks look at, plus
    the self-hosted files app/web ships (vendor/, flutter-fonts/)."""
    config = '{"engineRevision":"abc"' + (
        ',"useLocalCanvasKit":true}' if local_canvaskit else "}"
    )
    (site / "flutter_bootstrap.js").write_text(
        f"_flutter.buildConfig = {config};\n"
        "_flutter.loader.load({\n  config: {\n"
        '    fontFallbackBaseUrl: "/flutter-fonts/",\n  },\n});\n',
        encoding="utf-8",
    )
    (site / "canvaskit").mkdir()
    (site / "canvaskit" / "canvaskit.wasm").write_bytes(b"\0asm")
    (site / "main.dart.js").write_text("main()", encoding="utf-8")
    (site / "assets").mkdir()
    (site / "assets" / "FontManifest.json").write_text("[]", encoding="utf-8")
    web = ROOT / "app" / "web"
    # The real page's script tags (the Sentry shim before the bootstrap).
    scripts = "".join(
        m.group(0) for m in re.finditer(
            r"<script\b[^>]*></script>", (web / "index.html").read_text("utf-8")
        )
    )
    app = site / "app.html"
    app.write_text(
        app.read_text(encoding="utf-8").replace(
            "</head>", f"{scripts}</head>"
        ),
        encoding="utf-8",
    )
    shutil.copytree(web / "vendor", site / "vendor")
    shutil.copytree(web / "flutter-fonts", site / "flutter-fonts")


class Headers(Base):
    """A10.7: `_headers` evaluated the way Cloudflare Pages applies it."""

    def site(self) -> Path:
        return make_clean_site(self.tmp)

    def headers(self, site: Path) -> Path:
        return site / "_headers"

    def test_clean_build_with_flutter_files_passes(self):
        site = self.site()
        add_flutter_build(site)
        report = self.prod(site)
        self.assertEqual(report.errors, [], self.joined(report.errors))

    def test_unrendered_template_fails_production_only(self):
        site = make_site(self.tmp)
        dev = check_site.check_site(site)
        self.assertIn("not rendered", self.joined(dev.warnings))
        self.assertNotIn("not rendered", self.joined(dev.errors))
        clean = self.fresh()
        shutil.copy(ROOT / "landing" / "_headers", clean / "_headers")
        self.assertIn("not rendered", self.joined(self.prod(clean).errors))

    def test_missing_source_fails_production(self):
        site = self.site()
        shutil.copy(ROOT / "landing" / "_headers", site / "_headers")
        defines = dict(DEFINES)
        del defines["R2_PUBLIC_BASE_URL"]
        render_site_headers(site, defines)
        self.assertIn("__R2_ORIGIN__", self.joined(self.prod(site).errors))

    def test_the_web_socket_is_the_supabase_host_only(self):
        good = "wss://abcdefgh.supabase.co"
        cases = {
            "wss:": "allows wss:",
            "ws:": "allows ws:",
            "ws://abcdefgh.supabase.co": "allows ws://",
            "wss://*.supabase.co": "wildcard",
            "wss://other.supabase.co": "not the Supabase host",
            "wss://abcdefgh.supabase.co:8443": "not the Supabase host",
            "": "exactly one wss:// source, found 0",
            f"{good} wss://other.example": "exactly one wss:// source, found 2",
        }
        site = self.site()
        text = self.headers(site).read_text(encoding="utf-8")
        self.assertIn(good, text)
        for value, message in cases.items():
            with self.subTest(value):
                self.headers(site).write_text(
                    text.replace(good, value), encoding="utf-8"
                )
                self.assertIn(message, self.joined(self.prod(site).errors))

    def test_static_pages_have_no_web_socket(self):
        site = self.site()
        edit(
            self.headers(site),
            "connect-src 'self' https://cloudflareinsights.com;",
            "connect-src 'self' https://cloudflareinsights.com wss://x.example;",
        )
        self.assertIn(
            "static CSP: connect-src allows a web socket",
            self.joined(self.prod(site).errors),
        )

    def test_report_only_warns_in_production(self):
        site = self.site()
        text = self.headers(site).read_text(encoding="utf-8")
        self.headers(site).write_text(
            text.replace(
                "Content-Security-Policy:", "Content-Security-Policy-Report-Only:"
            ),
            encoding="utf-8",
        )
        report = self.prod(site)
        self.assertEqual(report.errors, [], self.joined(report.errors))
        self.assertIn("Report-Only", self.joined(report.warnings))

    def test_a_csp_on_every_path_would_merge(self):
        site = self.site()
        edit(
            self.headers(site),
            "  Cross-Origin-Opener-Policy: same-origin\n",
            "  Cross-Origin-Opener-Policy: same-origin\n"
            "  Content-Security-Policy: default-src 'self'\n",
        )
        errors = self.joined(self.prod(site).errors)
        self.assertIn("expected one static CSP, found 2", errors)
        self.assertIn("expected one app CSP, found 2", errors)
        self.assertIn("a worker would inherit it", errors)

    def test_overlapping_cache_rules_are_reported(self):
        site = self.site()
        add_flutter_build(site)
        self.headers(site).write_text(
            self.headers(site).read_text(encoding="utf-8")
            + "\n/*.png\n  Cache-Control: public, max-age=86400\n",
            encoding="utf-8",
        )
        errors = self.joined(self.prod(site).errors)
        self.assertIn("2 cache-control values would be merged", errors)

    def test_long_cache_only_on_versioned_files(self):
        site = self.site()
        add_flutter_build(site)
        edit(
            self.headers(site),
            "/main.dart.js\n  Cache-Control: no-cache",
            "/main.dart.js\n  Cache-Control: public, max-age=31536000, immutable",
        )
        errors = self.joined(self.prod(site).errors)
        self.assertIn("/main.dart.js: cached for a year", errors)
        self.assertIn("/main.dart.js: Flutter file without a hash", errors)

    def test_an_app_route_without_the_app_policy(self):
        site = self.site()
        edit(self.headers(site), "/oyun/*\n", "/oyunlar/*\n")
        errors = self.joined(self.prod(site).errors)
        self.assertIn("/oyun/x: expected one app CSP, found 0", errors)

    def test_policy_hygiene(self):
        for bad, needle in (
            ("'self' 'unsafe-eval'", "allows 'unsafe-eval'"),
            ("'self' https://www.gstatic.com", "self-hosted since A10.7"),
            ("'self' https://*.example.com", "wildcard source"),
            ("'self' http://tiles.example", "plain http"),
        ):
            with self.subTest(bad):
                site = self.fresh()
                text = self.headers(site).read_text(encoding="utf-8")
                text = text.replace(
                    "script-src 'self' 'wasm-unsafe-eval'",
                    f"script-src {bad} 'wasm-unsafe-eval'",
                )
                self.headers(site).write_text(text, encoding="utf-8")
                self.assertIn(needle, self.joined(self.prod(site).errors))

    def test_shared_security_headers(self):
        site = self.site()
        hsts = "  Strict-Transport-Security: max-age=31536000; includeSubDomains\n"
        edit(self.headers(site), hsts, "")
        edit(self.headers(site), "camera=(), ", "")
        errors = self.joined(self.prod(site).errors)
        self.assertIn("strict-transport-security", errors)
        self.assertIn("must deny camera", errors)

    def test_mjs_needs_a_javascript_type(self):
        site = self.site()
        add_flutter_build(site)
        mjs = "/vendor/*.mjs\n  Content-Type: text/javascript; charset=utf-8\n"
        edit(self.headers(site), mjs, "")
        errors = self.joined(self.prod(site).errors)
        self.assertIn(".mjs must be served as text/javascript", errors)

    def test_rewrite_to_the_html_file_is_a_redirect(self):
        """The wrangler finding: /oyna -> /app.html 200 is answered with a 308
        to /app, where the /oyna rule (the app CSP) is gone."""
        site = self.site()
        redirects = site / "_redirects"
        redirects.write_text(
            redirects.read_text(encoding="utf-8").replace(
                "/app       200", "/app.html  200"
            ),
            encoding="utf-8",
        )
        errors = self.joined(self.prod(site).errors)
        self.assertIn("/oyna: Pages answers 308 -> /app, not 200 app.html", errors)
        self.assertIn("/oyun/x: Pages answers 308 -> /app", errors)
        self.assertIn("_redirects: /oyna must rewrite to /app 200", errors)

    def test_a_rule_on_a_html_address_only_reaches_the_redirect(self):
        site = self.site()
        edit(self.headers(site), "\n/app\n", "\n/app.html\n")
        errors = self.joined(self.prod(site).errors)
        self.assertIn("rule /app.html only reaches a 308", errors)
        self.assertIn("/app: expected one app CSP, found 0", errors)

    def test_the_app_address_needs_its_own_rule(self):
        site = self.site()
        edit(self.headers(site), "\n/app\n", "\n/application\n")
        errors = self.joined(self.prod(site).errors)
        self.assertIn("/app: expected one app CSP, found 0", errors)
        self.assertNotIn("/oyna: expected", errors)  # rules match the request

    def test_not_found_rule_names_the_clean_address(self):
        site = self.site()
        edit(self.headers(site), "\n/404\n", "\n/404.html\n")
        errors = self.joined(self.prod(site).errors)
        self.assertIn("rule /404.html only reaches a 308", errors)
        self.assertIn("/404: expected one static CSP, found 0", errors)

    def test_redirects_must_not_swallow_unknown_paths(self):
        site = self.site()
        (site / "_redirects").write_text(
            (site / "_redirects").read_text(encoding="utf-8")
            + "/*  /app  200\n",
            encoding="utf-8",
        )
        self.assertIn("would hide 404.html", self.joined(self.prod(site).errors))


class NotFoundPage(Base):
    def test_present_noindex_and_out_of_the_sitemap(self):
        site = make_clean_site(self.tmp)
        report = self.prod(site)
        self.assertEqual(report.errors, [], self.joined(report.errors))
        self.assertNotIn("404", (site / "sitemap.xml").read_text(encoding="utf-8"))

    def test_missing_page_is_an_error(self):
        site = make_clean_site(self.tmp)
        (site / "404.html").unlink()
        self.assertIn("404.html is missing", self.joined(self.prod(site).errors))

    def test_relative_urls_and_policy_drift(self):
        site = make_clean_site(self.tmp)
        edit(site / "404.html", 'href="/styles.css"', 'href="styles.css"')
        edit(site / "404.html", "object-src 'none'\">", "object-src 'self'\">")
        errors = self.joined(self.prod(site).errors)
        self.assertIn("relative URL styles.css", errors)
        self.assertIn("<meta> Content-Security-Policy must be exactly", errors)

    def test_must_stay_noindex(self):
        site = make_clean_site(self.tmp)
        edit(site / "404.html", '<meta name="robots" content="noindex">\n', "")
        self.assertIn("404.html must be noindex", self.joined(self.prod(site).errors))


class StrictStaticPages(Base):
    def test_inline_style_script_and_handlers_are_errors(self):
        site = make_clean_site(self.tmp)
        edit(
            site / "kvkk.html",
            "</main>",
            '<p style="color:red" onclick="x()">x</p><script>alert(1)</script></main>',
        )
        errors = self.joined(self.prod(site).errors)
        self.assertIn("kvkk.html: 1 inline style", errors)
        self.assertIn("kvkk.html: 1 inline script", errors)
        self.assertIn("kvkk.html: 1 on* event handler", errors)

    def test_json_ld_is_data_not_a_script(self):
        page = check_site._parse(ROOT / "landing" / "index.html")
        self.assertTrue(page.jsonld)
        self.assertEqual(page.inline_scripts, 0)


class FlutterBuild(Base):
    def test_canvaskit_from_the_cdn_is_an_error(self):
        site = make_clean_site(self.tmp)
        add_flutter_build(site, local_canvaskit=False)
        self.assertIn("--no-web-resources-cdn", self.joined(self.prod(site).errors))

    def test_font_fallback_must_be_ours(self):
        site = make_clean_site(self.tmp)
        add_flutter_build(site)
        edit(
            site / "flutter_bootstrap.js",
            '"/flutter-fonts/"',
            '"https://fonts.gstatic.com/s/"',
        )
        self.assertIn("fontFallbackBaseUrl", self.joined(self.prod(site).errors))

    def test_vendored_files_match_their_checksums(self):
        site = make_clean_site(self.tmp)
        add_flutter_build(site)
        css = next(site.glob("vendor/maplibre-gl/*/maplibre-gl.css"))
        css.write_text(
            css.read_text(encoding="utf-8") + "/* changed */", encoding="utf-8"
        )
        self.assertIn("does not match SHA256SUMS", self.joined(self.prod(site).errors))
        (site / check_site.ROBOTO_PATH).unlink()
        errors = self.joined(self.prod(site).errors)
        self.assertIn(
            "SHA256SUMS: roboto/v32/KFOmCnqEu92Fr1Me4GZLCzYlKw.woff2 is missing",
            errors,
        )
        self.assertIn("the engine loads it at start-up", errors)


class SentrySelfHost(Base):
    """A10.7: the Sentry JS SDK comes from our own origin."""

    def build(self) -> Path:
        site = make_clean_site(self.tmp)
        add_flutter_build(site)
        return site

    def shim(self, site: Path) -> Path:
        return next(site.glob("vendor/sentry/*/sentry-self-host.js"))

    def test_real_files_pass(self):
        report = self.prod(self.build())
        self.assertEqual(report.errors, [], self.joined(report.errors))

    def test_missing_shim_tag(self):
        site = self.build()
        text = (site / "app.html").read_text(encoding="utf-8")
        (site / "app.html").write_text(
            re.sub(r'<script src="/vendor/sentry/[^"]+"></script>', "", text),
            encoding="utf-8",
        )
        self.assertIn("browser.sentry-cdn.com", self.joined(self.prod(site).errors))

    def test_shim_must_block_and_come_first(self):
        site = self.build()
        text = (site / "app.html").read_text(encoding="utf-8")
        m = re.search(r'<script src="(/vendor/sentry/[^"]+)"></script>', text)
        text = text.replace(m.group(0), "").replace(
            "</body>", f'<script src="{m.group(1)}" async></script></body>'
        )
        (site / "app.html").write_text(text, encoding="utf-8")
        errors = self.joined(self.prod(site).errors)
        self.assertIn("plain blocking script", errors)
        self.assertIn("before flutter_bootstrap.js", errors)

    def test_shim_must_map_the_plugin_address_of_its_version(self):
        site = self.build()
        shim = self.shim(site)
        version = shim.parent.name
        shim.write_text(
            shim.read_text(encoding="utf-8").replace(
                f"sentry-cdn.com/{version}/", "sentry-cdn.com/0.0.1/"
            ),
            encoding="utf-8",
        )
        errors = self.joined(self.prod(site).errors)
        self.assertIn("must map exactly", errors)
        self.assertIn("sentry-self-host.js: does not match SHA256SUMS", errors)

    def test_bundle_must_be_shipped(self):
        site = self.build()
        (self.shim(site).parent / "bundle.tracing.min.js").unlink()
        errors = self.joined(self.prod(site).errors)
        self.assertIn("bundle.tracing.min.js is missing", errors)

    def test_the_cdn_is_never_a_policy_source(self):
        site = self.build()
        edit(
            site / "_headers",
            "script-src 'self' 'wasm-unsafe-eval'",
            "script-src 'self' 'wasm-unsafe-eval' https://browser.sentry-cdn.com",
        )
        self.assertIn("self-hosted since A10.7", self.joined(self.prod(site).errors))


class Beta(Base):
    """A10.3a: a closed beta may carry the draft legal pages (warnings);
    everything else is checked like production."""

    def beta(self, site: Path, url: str | None = SITE_URL) -> check_site.Report:
        return check_site.check_site(site, beta=True, site_url=url)

    def beta_site(self) -> Path:
        """landing/ as it is today (draft legal pages),
        with the _headers template rendered (build_site.ps1 -DefineFile)."""
        site = make_site(self.tmp)
        render_site_headers(site)
        return site

    def test_draft_legal_pages_only_warn(self):
        report = self.beta(self.beta_site())
        self.assertEqual(report.errors, [], self.joined(report.errors))
        text = self.joined(report.warnings)
        for needle in (
            "kvkk.html: placeholder [VERİ SORUMLUSU ADI]",
            "kosullar.html: placeholder [YAŞ SINIRI]",
            "kaynaklar.html: placeholder [KURUM LİSTESİ]",
            "kvkk.html: TASLAK (draft) banner",
        ):
            self.assertIn(needle, text)

    def test_placeholder_images_are_errors(self):
        site = self.beta_site()
        mark_png(site / "favicon.png", "PLACEHOLDER:ICONS")
        self.assertIn(
            "favicon.png: marker PLACEHOLDER:ICONS",
            self.joined(self.beta(site).errors),
        )

    def test_the_same_site_fails_a_production_build(self):
        report = self.prod(self.beta_site())
        text = self.joined(report.errors)
        for needle in ("[VERİ SORUMLUSU ADI]", "TASLAK"):
            self.assertIn(needle, text)

    def test_site_url_is_required(self):
        report = self.beta(self.beta_site(), url=None)
        self.assertIn("--site-url", self.joined(report.errors))

    def test_domain_placeholder_on_a_legal_page_is_an_error(self):
        site = self.beta_site()
        edit(site / "kvkk.html", "<h1>", "<h1>[ALAN ADI] ")
        self.assertIn(
            "kvkk.html: placeholder [ALAN ADI]", self.joined(self.beta(site).errors)
        )

    def test_placeholder_outside_the_legal_pages_is_an_error(self):
        site = self.beta_site()
        edit(site / "index.html", "<h1", "<p>[E-POSTA]</p><h1")
        self.assertIn(
            "index.html: placeholder [E-POSTA]", self.joined(self.beta(site).errors)
        )

    def test_draft_banner_outside_the_legal_pages_is_an_error(self):
        site = self.beta_site()
        edit(site / "index.html", "<main", '<p class="draft-banner">TASLAK</p>\n<main')
        self.assertIn(
            "index.html: TASLAK (draft) banner", self.joined(self.beta(site).errors)
        )

    def test_footer_placeholder_link_is_an_error(self):
        site = self.beta_site()
        edit(site / "index.html", 'href="/kvkk"', 'href="#PLACEHOLDER:LEGAL-kvkk"')
        self.assertIn("PLACEHOLDER:LEGAL-kvkk", self.joined(self.beta(site).errors))

    def test_missing_csp_source_is_an_error(self):
        site = make_site(self.tmp)
        render_site_headers(site, {**DEFINES, "SUPABASE_URL": ""})
        self.assertIn("not set (-DefineFile)", self.joined(self.beta(site).errors))

    def test_unrendered_headers_template_is_an_error(self):
        report = self.beta(make_site(self.tmp))
        self.assertIn("CSP template not rendered", self.joined(report.errors))

    def test_beta_and_production_are_exclusive(self):
        site = self.beta_site()
        with self.assertRaises(ValueError):
            check_site.check_site(site, production=True, beta=True)
        with self.assertRaises(SystemExit):
            check_site.main([str(site), "--beta", "--production"])

    def test_command_line(self):
        site = self.beta_site()
        self.assertEqual(check_site.main([str(site), "--beta", "--site-url", SITE_URL]), 0)
        self.assertEqual(check_site.main([str(site), "--beta"]), 1)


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
