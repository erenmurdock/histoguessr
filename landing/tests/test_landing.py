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
import render_headers  # noqa: E402

try:
    from fontTools.ttLib import TTFont  # type: ignore
except ImportError:  # pragma: no cover
    TTFont = None

LEGAL = ("kaynaklar", "kvkk", "gizlilik", "kosullar", "iletisim")
HOME = (LANDING / "index.html").read_text(encoding="utf-8")
# The playable page: the home page of A12.4a, since A12.4b at /nasil-oynanir.
INDEX = (LANDING / "nasil-oynanir.html").read_text(encoding="utf-8")
FILM_CSS = (LANDING / "film.css").read_text(encoding="utf-8")
CSS = (LANDING / "styles.css").read_text(encoding="utf-8")

# The film strip's nine photos, in order. None of them may enter the game pool.
STRIP_PHOTOS = [
    "sidney",
    "ny",
    "strip-1",
    "strip-2",
    "berlin",
    "strip-3",
    "strip-4",
    "strip-5",
    "strip-6",
]


def webp_size(path: Path) -> tuple[int, int]:
    """Width and height of a lossy WebP (`VP8 ` chunk)."""
    data = path.read_bytes()
    assert data[12:16] == b"VP8 ", path.name
    return (
        int.from_bytes(data[26:28], "little") & 0x3FFF,
        int.from_bytes(data[28:30], "little") & 0x3FFF,
    )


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

    def test_content_follows_the_design(self):
        # docs/design/pastpin/ana_sayfa/ANA_SAYFA.md: six parts, in order.
        order = [
            "Bu fotoğraf hangi yıl çekildi?",
            "Hemen dene, üye olman gerekmez.",
            "Oyunda bir de yerini haritada buluyorsun. Bir oyun 5 fotoğraf, en çok 50.000 puan.",
            "Her fotoğraf kendini ele verir",
            "İğneni bırak, mesafeni gör",
            "Nasıl oynamak istersin?",
            "Sonucunu at, cevabı ele verme",
            "İlk kare seni bekliyor",
        ]
        positions = [INDEX.index(text) for text in order]
        self.assertEqual(positions, sorted(positions))
        self.assertNotRegex(INDEX, r">\s*(EN|TR\s*·\s*EN)\s*<")

    def test_app_links(self):
        for href in ("/oyna", "/gunluk", "/giris"):
            self.assertIn(f'href="{href}"', INDEX)

    def test_buttons_lead_to_the_right_routes(self):
        for label, href in (
            ("Gerçek oyuna geç", "/oyna"),
            ("Oyununu kur", "/oyna"),
            ("Oynamaya başla", "/oyna"),
            ("Bugünün oyunu", "/gunluk"),
            ("Giriş yap", "/giris"),
        ):
            with self.subTest(label):
                self.assertRegex(
                    INDEX, rf'<a [^>]*href="{href}"[^>]*>(?:<[^>]+>)*{label}<'
                )

    def test_play_form_works_without_script(self):
        # No script (or home.js failed): the button opens the game, and the
        # address gets no query (no field has a name).
        form = INDEX[INDEX.index('id="play-form"') :]
        form = form[: form.index("</form>")]
        self.assertRegex(form, r'^id="play-form" action="/oyna"')
        self.assertRegex(form, r'^id="play-form"[^>]*method="get"')
        self.assertNotRegex(form, r"\sname=")
        self.assertIn('type="submit"', form)
        self.assertIn('<span class="no-js-only">Oyna</span>', form)
        self.assertIn('<noscript><link rel="stylesheet" href="nojs.css"></noscript>', INDEX)
        nojs = (LANDING / "nojs.css").read_text(encoding="utf-8")
        self.assertRegex(nojs, r"\.needs-js\s*\{\s*display:\s*none")

    def test_one_deferred_script_of_our_own(self):
        scripts = re.findall(r"<script\b[^>]*\bsrc=\"([^\"]+)\"[^>]*>", INDEX)
        self.assertEqual(scripts, ["account.js", "home.js"])
        self.assertIn('<script src="home.js" defer></script>', INDEX)

    def test_slider_and_result_are_accessible(self):
        self.assertRegex(
            INDEX,
            r'<input [^>]*type="range"[^>]*min="1900"[^>]*max="2026"[^>]*'
            r'aria-valuetext="1950"',
        )
        self.assertRegex(INDEX, r'aria-label="Yıl tahmini"')
        self.assertRegex(INDEX, r'id="play-status"[^>]*aria-live="polite"')
        # Focus goes to the verdict after a guess (not to a link).
        self.assertIn('id="result-verdict" tabindex="-1"', INDEX)

    def test_images_are_sized_and_lazy_below_the_fold(self):
        imgs = re.findall(r"<img\b[^>]*>", INDEX)
        self.assertGreaterEqual(len(imgs), 3)
        for tag in imgs:
            self.assertRegex(tag, r'width="\d+"', tag)
            self.assertRegex(tag, r'height="\d+"', tag)
            self.assertIn("alt=", tag)
        first, rest = imgs[0], imgs[1:]
        self.assertIn('fetchpriority="high"', first)
        self.assertNotIn('loading="lazy"', first)
        for tag in rest:
            self.assertIn('loading="lazy"', tag)
        # Phones get the 800 px file, desktops the 1600 px one.
        self.assertIn('media="(max-width: 899px)" srcset="home/ny-800.webp"', INDEX)
        self.assertIn('src="home/ny-1600.webp"', INDEX)
        # The second photo is only fetched by the "one more photo" button.
        self.assertNotIn("sidney", INDEX)
        js = (LANDING / "home.js").read_text(encoding="utf-8")
        self.assertIn("home/sidney-800.webp", js)
        self.assertIn("home/sidney-1600.webp", js)

    def test_berlin_photo_is_credited_under_the_photo(self):
        credit = INDEX[INDEX.index('class="photo-credit"') :]
        credit = credit[: credit.index("</p>")]
        for needle in (
            "Aad van der Drift",
            'href="https://creativecommons.org/licenses/by/2.0/"',
            "CC BY 2.0",
            "kırpıldı, işaretler eklendi",
            'href="/kaynaklar#ana-sayfa"',
        ):
            self.assertIn(needle, credit)

    def test_hero_placeholder_is_gone(self):
        self.assertNotIn("PLACEHOLDER:HERO", INDEX)

    def test_narrow_nav_stays_simple(self):
        # Below 560 px "Nasıl oynanır?" is hidden behind nav-extra.
        self.assertRegex(CSS, r"\.home-nav \.nav-extra\s*\{\s*display:\s*none")
        self.assertRegex(CSS, r"@media \(min-width: 560px\)[^@]*\.home-nav \.nav-extra")
        self.assertEqual(INDEX.count("nav-extra"), 1)

    def test_short_footer_names(self):
        footer = INDEX[INDEX.index('<footer class="home-footer') :]
        for name, href in (
            ("Koşullar", "/kosullar"),
            ("Gizlilik", "/gizlilik"),
            ("KVKK", "/kvkk"),
            ("Kaynaklar", "/kaynaklar"),
            ("İletişim", "/iletisim"),
        ):
            self.assertIn(f'<a href="{href}">{name}</a>', footer)

    def test_reduced_motion_turns_animation_off(self):
        m = re.search(r"@media \(prefers-reduced-motion: reduce\)\s*\{", CSS)
        self.assertIsNotNone(m)
        block = CSS[m.end() : m.end() + 600]
        self.assertRegex(block, r"animation:\s*none")
        self.assertRegex(block, r"transition:\s*none")
        js = (LANDING / "home.js").read_text(encoding="utf-8")
        self.assertIn("prefers-reduced-motion: reduce", js)

    def test_home_script_never_reaches_the_network_or_storage(self):
        js = (LANDING / "home.js").read_text(encoding="utf-8")
        self.assertEqual(check_site.FORBIDDEN_JS.findall(js), [])


class FilmHome(unittest.TestCase):
    """The film strip home page (A12.4b, kalan_ekranlar 08)."""

    def test_content_follows_the_design(self):
        order = [
            "Bu fotoğraf nerede,",
            "Oynamaya başla",
            "Üye olmadan oynayabilirsin.",
            "Bir tur nasıl geçer?",
            "Fotoğrafa bak",
            "Yılı seç",
            "İğneyi bırak",
            "Her gün 5 yeni kare,",
            "Bugünün oyunu",
            "Günlük oyun · örnek sonuç",
        ]
        main = HOME[HOME.index("<main") :]
        positions = [main.index(text) for text in order]
        self.assertEqual(positions, sorted(positions))

    def test_structure(self):
        self.assertIn('class="skip" href="#icerik"', HOME)
        self.assertIn('<main id="icerik">', HOME)
        levels = [int(n) for n in re.findall(r"<h([1-6])", HOME)]
        self.assertEqual(levels, [1, 2, 3, 3, 3, 2])

    def test_links(self):
        for label, href in (
            ("Oynamaya başla", "/oyna"),
            ("Bugünün oyunu", "/gunluk"),
            ("Giriş yap", "/giris"),
        ):
            self.assertRegex(HOME, rf'<a [^>]*href="{href}"[^>]*>{label}<')
        # In the menu; on a phone, where it has no room, in the footer.
        self.assertEqual(HOME.count('href="/nasil-oynanir">Nasıl oynanır?</a>'), 2)

    def test_each_page_has_its_own_address_and_title(self):
        for html, path in ((HOME, ""), (INDEX, "nasil-oynanir")):
            url = f"https://[ALAN ADI]/{path}"
            self.assertIn(f'<link rel="canonical" href="{url}">', html)
            self.assertIn(f'<meta property="og:url" content="{url}">', html)
        titles = [re.search(r"<title>(.+)</title>", h).group(1) for h in (HOME, INDEX)]
        self.assertNotEqual(*titles)

    def test_berlin_credit_is_reachable(self):
        self.assertIn('href="/kaynaklar#ana-sayfa">Kaynaklar</a>', HOME)

    def test_strip_is_decoration_and_images_are_sized(self):
        strip = HOME[HOME.index('class="fh-film"') : HOME.index('class="fh-steps"')]
        self.assertTrue(strip.startswith('class="fh-film" aria-hidden="true"'))
        # Only the first two photos load with the page; years.js adds the rest.
        self.assertEqual(
            re.findall(r'<img src="home/([\w-]+)-800\.webp"', strip),
            STRIP_PHOTOS[:2],
        )
        self.assertEqual(strip.count("<img "), 2)
        self.assertEqual(strip.count('alt=""'), 2)
        self.assertEqual(strip.count(" sizes="), 2)
        # Large screens get the 1600 px file, so the photo stays sharp.
        for name in STRIP_PHOTOS[:2]:
            self.assertEqual(strip.count(f"home/{name}-1600.webp 1600w"), 1)
        for tag in re.findall(r"<img\b[^>]*>", HOME):
            self.assertRegex(tag, r'width="\d+" height="\d+"')
            self.assertIn("alt=", tag)

    def test_one_deferred_script_without_network_or_storage(self):
        self.assertEqual(
            re.findall(r"<script\b[^>]*\bsrc=[^>]*>", HOME),
            ['<script src="account.js" defer>', '<script src="years.js" defer>'],
        )
        js = (LANDING / "years.js").read_text(encoding="utf-8")
        self.assertEqual(check_site.FORBIDDEN_JS.findall(js), [])
        self.assertIn("prefers-reduced-motion: reduce", js)

    def test_loop_is_one_set_of_photos(self):
        # Three equal sets; every cell holds a whole number of holes ("round").
        # The browser test (test_home_layout.py) measures the seam itself.
        strip = HOME[HOME.index('class="fh-film"') : HOME.index('class="fh-steps"')]
        names = re.findall(r'data-photo="([\w-]+)"', strip)
        self.assertEqual(names, STRIP_PHOTOS * 3)
        self.assertEqual(len(set(names)), 9)
        self.assertIn("width: calc(27 * var(--cell))", FILM_CSS)
        self.assertIn("translateX(calc(-100% / 3))", FILM_CSS)
        # 38 s for three photos before: the same speed for nine.
        self.assertIn("fh-run 114s linear", FILM_CSS)
        self.assertRegex(FILM_CSS, r"hole\.svg[^;]*\bround;")

    def test_strip_photo_files(self):
        for name in STRIP_PHOTOS:
            for width in (800, 1600):
                path = LANDING / "home" / f"{name}-{width}.webp"
                with self.subTest(path.name):
                    w, h = webp_size(path)
                    self.assertEqual(w, width)
                    self.assertAlmostEqual(w / h, 1.5, delta=0.02)
                    data = path.read_bytes()
                    for chunk in (b"EXIF", b"XMP ", b"ICCP"):
                        self.assertNotIn(chunk, data[:64])
                    if name.startswith("strip-"):
                        limit = 30_000 if width == 800 else 92_160
                        self.assertLessEqual(path.stat().st_size, limit)

    def test_every_strip_photo_has_a_small_preview(self):
        for name in STRIP_PHOTOS:
            m = re.search(
                rf'\[data-photo="{name}"\] \{{\s*background-image: '
                r'url\("data:image/webp;base64,([^"]+)"\)',
                FILM_CSS,
            )
            self.assertIsNotNone(m, name)
            self.assertLess(len(m.group(1)), 400, name)

    def test_strip_photos_are_credited(self):
        text = (LANDING / "kaynaklar.html").read_text(encoding="utf-8")
        part = text[text.index('id="ana-sayfa"') :]
        for needle in (
            "loc.gov/item/2001699426/",
            "loc.gov/item/2011630941/",
            "loc.gov/item/2019705706/",
            "images.nasa.gov/details/201204210001HQ",
            "loc.gov/item/2019705636/",
            "loc.gov/item/2017881795/",
            "Photoglob Co.",
            "Carol M. Highsmith",
            "Matson Photo Service",
        ):
            self.assertIn(needle, part)

    def test_reduced_motion_stops_the_strip(self):
        block = FILM_CSS[FILM_CSS.index("prefers-reduced-motion: reduce") :]
        self.assertRegex(block, r"\.fh-strip\s*\{\s*animation:\s*none")

    def test_touch_targets(self):
        for selector in (r"\.fh-nav a", r"\.fh-logo", r"\.fh-btn", r"\.fh-footer a"):
            m = re.search(
                r"(?m)^" + selector + r"\s*\{[^}]*min-height:\s*(\d+)px", FILM_CSS
            )
            self.assertIsNotNone(m, selector)
            self.assertGreaterEqual(int(m.group(1)), 44, selector)


class FinalTouch(unittest.TestCase):
    """The A12.4a finishing rules (no stray gaps)."""

    def test_headings_are_balanced(self):
        self.assertRegex(
            CSS, r"\.home h1,\s*\.home h2,\s*\.home h3\s*\{\s*text-wrap:\s*balance"
        )

    def test_content_width_is_capped_at_1680(self):
        self.assertIn("max-width: calc(1680px + 2 * 48px)", CSS)
        self.assertRegex(CSS, r"padding-left:\s*48px;\s*padding-right:\s*48px")

    def test_answer_card_is_as_wide_as_its_content(self):
        rule = re.search(r"\.answer-card\s*\{[^}]*\}", CSS)
        self.assertIsNotNone(rule)
        self.assertIn("width: fit-content", rule.group(0))
        self.assertNotRegex(rule.group(0), r"(?<![\w-])right:")

    def test_guess_and_result_share_one_cell(self):
        html = (LANDING / "nasil-oynanir.html").read_text(encoding="utf-8")
        stage = html.index('class="play-stage"')
        self.assertLess(stage, html.index('id="play-guess"'))
        self.assertLess(stage, html.index('id="play-result"'))
        self.assertRegex(CSS, r"\.play-stage > \*\s*\{\s*grid-area:\s*1 / 1")
        nojs = (LANDING / "nojs.css").read_text(encoding="utf-8")
        self.assertRegex(
            nojs, r"\.play-stage > \[hidden\]\s*\{\s*display:\s*none !important"
        )

    def test_help_text_is_short_on_phones_and_follows_the_photo(self):
        html = (LANDING / "nasil-oynanir.html").read_text(encoding="utf-8")
        self.assertIn(
            '<span class="help-hint" id="play-hint">Arabalara, kıyafetlere,'
            " tabelalara bak. </span>Yılı kaydır, tahminini gönder.",
            html,
        )
        self.assertRegex(CSS, r"\.help-hint\s*\{\s*display:\s*none")
        js = (LANDING / "home.js").read_text(encoding="utf-8")
        self.assertIn("hint: 'Köprüye ve gemilere bak. '", js)
        self.assertIn("$('play-hint').textContent = next.hint", js)

    def test_final_call_is_centred(self):
        self.assertRegex(
            CSS, r"\.final-row\s*\{[^}]*justify-content:\s*center[^}]*gap:\s*20px 48px"
        )


class NoHorizontalOverflow(unittest.TestCase):
    """A browser is not run here; these rules are what keeps 360 / 390 / 768
    and a sideways 932x430 phone free of a horizontal scrollbar. The real
    measurement is in the A12.4a report (headless Chrome)."""

    def base_rules(self) -> str:
        """The CSS outside every @media and @container block."""
        return re.sub(
            r"@(?:media|container)[^{]+\{(?:[^{}]|\{[^{}]*\})*\}", "", CSS
        )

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

    def test_play_area_stacks_below_900(self):
        base = self.base_rules()
        self.assertRegex(base, r"\.play-row\s*\{[^}]*flex-wrap:\s*wrap")
        self.assertRegex(CSS, r"@media \(min-width: 900px\)")

    def test_touch_targets_in_css(self):
        for selector in (
            r"\.home-nav a",
            r"\.home-footer a",
            r"\.btn-final",
            r"\.btn-card",
            r"\.btn-mid",
            r"\.btn-big",
            r"\.photo-credit a",
            r"\.nav a",
            r"\.btn",
            r"\.site-footer a",
        ):
            m = re.search(r"(?m)^" + selector + r"\s*\{[^}]*min-height:\s*(\d+)px", CSS)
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
        for name in ("barlow-condensed-700", "barlow-500"):
            self.assertRegex(
                INDEX,
                rf'<link rel="preload" href="fonts/{name}\.woff2" as="font" '
                r'type="font/woff2" crossorigin>',
            )

    def test_licences_are_shipped(self):
        for name in ("OFL-Barlow.txt", "OFL-BarlowCondensed.txt"):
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
            "Strict-Transport-Security: max-age=31536000; includeSubDomains",
            "Cross-Origin-Opener-Policy: same-origin",
        ):
            self.assertIn(line, text)
        # A10.7: the source is a template; the policies live in
        # tools/render_headers.py and no address is written here.
        active = render_headers.active_text(text)
        self.assertIn("__STATIC_CSP__", active)
        self.assertIn("__APP_CSP__", active)
        self.assertNotIn("supabase.co", active)
        self.assertNotIn("r2.dev", active)
        self.assertNotIn("Cross-Origin-Embedder-Policy", active)

    def test_rules_per_page_kind(self):
        rules = render_headers.parse_headers(
            render_headers.render(
                (LANDING / "_headers").read_text(encoding="utf-8"), {}
            )
        )

        def get(path: str, name: str) -> list[str]:
            return render_headers.headers_for(rules, path).get(name.lower(), [])

        csp = "Content-Security-Policy"
        for page in ("/", "/nasil-oynanir", "/404", *(f"/{n}" for n in LEGAL)):
            self.assertEqual(get(page, csp), [render_headers.STATIC_CSP], page)
            self.assertEqual(get(page, "Cache-Control"), ["no-cache"], page)
        for route in ("/app", "/oyna", "/gunluk", "/giris", "/giris/donus",
                      "/profil", "/admin", "/admin/gorsel/yeni", "/oyun/abc",
                      "/oda", "/oda/ABC234"):
            [policy] = get(route, csp)
            self.assertIn("'wasm-unsafe-eval'", policy, route)
            self.assertEqual(get(route, "Cache-Control"), ["no-cache"], route)
        for path in ("/main.dart.js", "/flutter_bootstrap.js", "/version.json",
                     "/flutter_service_worker.js", "/canvaskit/canvaskit.wasm",
                     "/assets/AssetManifest.bin"):
            self.assertEqual(get(path, "Cache-Control"), ["no-cache"], path)
        for path in ("/vendor/maplibre-gl/6.16.0/maplibre-gl.mjs",
                     "/flutter-fonts/roboto/v32/x.woff2", "/fonts/barlow-500.woff2"):
            self.assertEqual(
                get(path, "Cache-Control"),
                ["public, max-age=31536000, immutable"],
                path,
            )
        self.assertEqual(
            get("/vendor/maplibre-gl/6.16.0/maplibre-gl.mjs", "Content-Type"),
            ["text/javascript; charset=utf-8"],
        )
        # A worker gets the CSP of its own script response: none here.
        worker = "/vendor/maplibre-gl/6.16.0/maplibre-gl-worker.mjs"
        self.assertEqual(get(worker, csp), [])

    def test_every_route_is_answered_like_pages_does(self):
        """The Pages model (measured with wrangler pages dev): rules match the
        requested path, *.html addresses are 308s to their clean form."""
        rules = render_headers.parse_headers(
            render_headers.render(
                (LANDING / "_headers").read_text(encoding="utf-8"), {}
            )
        )
        redirects = render_headers.parse_redirects(
            (LANDING / "_redirects").read_text(encoding="utf-8")
        )
        files = {
            p.relative_to(LANDING).as_posix()
            for p in LANDING.rglob("*")
            if p.is_file() and "tests" not in p.parts
        } | {"app.html"}  # added by build_site.ps1

        def get(path):
            return render_headers.pages_response(files, rules, redirects, path)

        csp = "content-security-policy"
        for route in ("/app", "/oyna", "/gunluk", "/giris", "/giris/donus",
                      "/profil", "/admin", "/admin/gorsel/yeni", "/oyun/abc",
                      "/oda", "/oda/ABC234"):
            resp = get(route)
            self.assertEqual((resp.status, resp.file), (200, "app.html"), route)
            [policy] = resp.headers[csp]
            self.assertIn("'wasm-unsafe-eval'", policy, route)
        for page, file in (("/", "index.html"),
                           ("/nasil-oynanir", "nasil-oynanir.html"),
                           ("/kvkk", "kvkk.html"),
                           ("/404", "404.html")):
            resp = get(page)
            self.assertEqual((resp.status, resp.file), (200, file), page)
            self.assertEqual(resp.headers[csp], [render_headers.STATIC_CSP])
        for old, clean in (("/app.html", "/app"), ("/kvkk.html", "/kvkk"),
                           ("/404.html", "/404"), ("/index.html", "/"),
                           ("/app/", "/app")):
            resp = get(old)
            self.assertEqual((resp.status, resp.location), (308, clean), old)
        missing = get("/olmayan-yol")
        self.assertEqual((missing.status, missing.file), (404, "404.html"))
        self.assertNotIn(csp, missing.headers)  # 404.html: <meta> policy
        for rule in rules:
            self.assertFalse(rule.pattern.endswith(".html"), rule.pattern)

    def test_redirects_rewrite_every_app_route_to_the_app_page(self):
        rules = [
            ln.split()
            for ln in (LANDING / "_redirects").read_text(encoding="utf-8").splitlines()
            if ln.strip() and not ln.startswith("#")
        ]
        for src, dst, status in rules:
            # Not /app.html: Pages would answer the rewrite with a 308 to /app.
            self.assertEqual((dst, status), ("/app", "200"), src)
        sources = {r[0] for r in rules}
        for route in ("/oyna", "/gunluk", "/giris", "/giris/*", "/profil",
                      "/admin", "/admin/*", "/oyun/*", "/oda", "/oda/*"):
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

    def test_sitemap_lists_the_home_page_and_the_legal_pages_only(self):
        locs = re.findall(
            r"<loc>([^<]+)</loc>", (LANDING / "sitemap.xml").read_text(encoding="utf-8")
        )
        self.assertEqual(
            locs,
            ["https://[ALAN ADI]/", "https://[ALAN ADI]/nasil-oynanir"]
            + [f"https://[ALAN ADI]/{s}" for s in LEGAL],
        )


# ---- legal pages (A9.3) ---------------------------------------------------

APP_ROUTES = check_site.APP_ROUTES


def read_page(slug: str) -> str:
    return (LANDING / f"{slug}.html").read_text(encoding="utf-8")


def visible_text(html: str) -> str:
    body = html[html.index("<body>") :]
    return re.sub(r"\s+", " ", re.sub(r"<[^>]+>", " ", body))


class LegalPages(unittest.TestCase):
    def test_the_five_pages_exist_with_one_h1_and_the_draft_banner_twice(self):
        for slug in LEGAL:
            with self.subTest(slug=slug):
                html = read_page(slug)
                self.assertEqual(len(re.findall(r"<h1[ >]", html)), 1)
                self.assertEqual(html.count('class="draft-banner" data-draft'), 2)
                self.assertIn("avukat", visible_text(html))
                self.assertIn("hukuki tavsiye değildir", visible_text(html))
                self.assertIn('<main id="icerik">', html)
                self.assertIn('class="skip" href="#icerik"', html)

    def test_heading_levels_do_not_jump(self):
        for slug in LEGAL:
            with self.subTest(slug=slug):
                previous = 1
                for level in [int(n) for n in re.findall(r"<h([1-6])", read_page(slug))]:
                    self.assertLessEqual(level, previous + 1)
                    previous = level

    def test_footer_links_on_every_page_point_to_the_real_pages(self):
        for slug in ("index", "nasil-oynanir") + LEGAL:
            with self.subTest(page=slug):
                html = read_page(slug)
                self.assertNotIn("PLACEHOLDER:LEGAL", html)
                footer = html[html.index("<footer class=") :]
                for target in LEGAL:
                    # The home page's sources link jumps to its own photos.
                    self.assertRegex(footer, rf'<a href="/{target}(#ana-sayfa)?">')

    def test_clean_urls_resolve_to_the_html_files(self):
        """/kvkk is served by Cloudflare Pages from kvkk.html. Every internal
        link (and #fragment) of the static pages has to resolve that way; the
        plain python http.server preview does NOT do this."""
        hrefs = 0
        for slug in ("index", "nasil-oynanir") + LEGAL:
            html = read_page(slug)
            for href in re.findall(r'href="(/[^"]*)"', html):
                path, _, frag = href.partition("#")
                first = path.strip("/").split("/")[0]
                if path == "/" or first in APP_ROUTES:
                    continue
                hrefs += 1
                target = LANDING / f"{path.strip('/')}.html"
                self.assertTrue(target.exists(), f"{slug}: {href} -> no {target.name}")
                if frag:
                    self.assertIn(f'id="{frag}"', target.read_text(encoding="utf-8"))
        self.assertGreater(hrefs, 20)

    def test_canonical_and_sitemap_use_the_clean_address(self):
        sitemap = (LANDING / "sitemap.xml").read_text(encoding="utf-8")
        for slug in LEGAL:
            self.assertIn(
                f'<link rel="canonical" href="https://[ALAN ADI]/{slug}">',
                read_page(slug),
            )
            self.assertIn(f"<loc>https://[ALAN ADI]/{slug}</loc>", sitemap)
            self.assertNotIn(f"/{slug}.html", sitemap)
            self.assertNotIn("noindex", read_page(slug))

    def test_each_placeholder_has_one_meaning_and_its_place(self):
        homes = {
            "[KURUM LİSTESİ]": {"kaynaklar"},
            "[E-POSTA SAĞLAYICISI]": {"kvkk"},
            "[AVUKAT KONTROLÜ]": {"kvkk", "gizlilik"},
            "[YAŞ SINIRI]": {"kosullar"},
            "[YETKİLİ MAHKEME]": {"kosullar"},
            "[VERBİS DURUMU]": {"kvkk"},
            "[VERGİ/MERSİS NO]": {"kvkk"},
        }
        for placeholder, expected in homes.items():
            with self.subTest(placeholder=placeholder):
                found = {s for s in LEGAL if placeholder in read_page(s)}
                self.assertEqual(found, expected)
        everywhere = (
            "[VERİ SORUMLUSU ADI]",
            "[ADRES]",
            "[E-POSTA]",
            "[YÜRÜRLÜK TARİHİ]",
        )
        for placeholder in everywhere:
            self.assertTrue(any(placeholder in read_page(s) for s in LEGAL), placeholder)
        known = set(homes) | set(everywhere) | {"[ALAN ADI]"}
        for slug in LEGAL:
            for found in set(check_site.BRACKET_PLACEHOLDER.findall(read_page(slug))):
                self.assertIn(found, known, f"{slug}: unknown placeholder {found}")

    def test_guest_clean_up_is_stated_as_implemented(self):
        # A10.6: guests inactive for 30 days are deleted
        # (private.guest_retention_days() in the A10.6 migration). The number
        # must match the database; only kvkk and kosullar make the claim.
        migration = (
            ROOT / "supabase" / "migrations" / "20261126100000_a10_6_guest_cleanup.sql"
        ).read_text(encoding="utf-8")
        days = re.search(
            r"function private\.guest_retention_days\(\).*?select (\d+)", migration, re.S
        ).group(1)
        self.assertEqual(days, "30")
        self.assertIn(
            f"Misafir (anonim) hesaplar, {days} gün boyunca hiç oynanmazsa profil, oyun, "
            "tur ve tahminleriyle birlikte otomatik olarak silinir.",
            read_page("kvkk"),
        )
        self.assertIn(
            f"{days} gün boyunca hiç oynanmayan misafir hesapları, oyunlarıyla birlikte "
            "otomatik olarak silinir.",
            read_page("kosullar"),
        )
        for slug in LEGAL:
            self.assertNotIn("[SAKLAMA SÜRESİ]", read_page(slug))
            if slug in ("kvkk", "kosullar"):
                continue
            text = visible_text(read_page(slug)).lower()
            self.assertNotRegex(text, r"misafir[^.]{0,80}(otomatik|silinir|temizlen)", slug)
            self.assertNotRegex(text, r"\b30 gün\b", slug)

    def test_local_storage_list_matches_the_code(self):
        keys = set()
        lib = ROOT / "app" / "lib"
        for dart in lib.rglob("*.dart"):
            if dart.relative_to(lib).parts[0] == "dev":
                continue
            keys |= set(
                re.findall(r"histoguessr\.[a-z_]+\.v1", dart.read_text(encoding="utf-8"))
            )
        self.assertEqual(
            keys,
            {
                "histoguessr.account.v1",
                "histoguessr.locale.v1",
                "histoguessr.play_setup.v1",
                "histoguessr.login_intent.v1",
                "histoguessr.merge_ticket.v1",
                "histoguessr.onboarding_tour.v1",
                "histoguessr.pending_code.v1",
                "histoguessr.room_identity.v1",
            },
            "a new browser storage key: update gizlilik.html and this test",
        )
        table = read_page("gizlilik").split("<tbody>")[1].split("</tbody>")[0]
        # + the Supabase session, - pending_code (sessionStorage, own sentence)
        self.assertEqual(table.count("<tr>"), len(keys) + 1 - 1)
        text = visible_text(read_page("gizlilik"))
        self.assertIn("kimlik, ad, e-posta ya da oturum anahtarı içermez", text)
        self.assertRegex(text, r"sessionStorage\) en çok 15 dakika")
        self.assertIn("kodun kendisi saklanmaz", text)
        self.assertIn("kendi çerezlerini ayarlamaz", read_page("gizlilik"))

    def test_third_parties_are_listed(self):
        text = visible_text(read_page("gizlilik"))
        for needle in (
            "Supabase",
            "Frankfurt",
            "Cloudflare",
            "challenges.cloudflare.com",
            "OpenFreeMap",
            "Google",
            "Sentry",
            "cloudflareinsights.com",
            "kendi alan adımızdan sunulur",
        ):
            self.assertIn(needle, text)
        # A10.7: CanvasKit, MapLibre and the engine's fonts are self-hosted.
        for gone in ("gstatic", "unpkg", "taşınacaktır"):
            self.assertNotIn(gone, text)
        kvkk = visible_text(read_page("kvkk"))
        for needle in (
            "Supabase",
            "Cloudflare",
            "OpenFreeMap",
            "Google",
            "[E-POSTA SAĞLAYICISI]",
            "Sentry",
            "Web Analytics",
        ):
            self.assertIn(needle, kvkk)

    def test_analytics_and_error_tracking_wording_matches_the_build(self):
        # A10.2a: the beacon is only on the static pages, never in the app;
        # Sentry only in the app. The legal text must say the same.
        text = visible_text(read_page("gizlilik"))
        self.assertIn("yalnızca ana sayfa ve bilgi sayfaları", text)
        self.assertIn("Oyun uygulamasında", text)
        self.assertIn("çerez", text)
        self.assertIn("Avrupa Birliği (Almanya)", visible_text(read_page("kvkk")))
        self.assertIn("Avrupa Birliği'nde (Almanya)", text)
        for private in ("kullanıcı kimliği", "e-posta", "IP adresi", "oyun cevapları"):
            self.assertIn(private.lower(), text.lower())
        self.assertNotIn("üçüncü taraf bir sunucuya istek atmaz. Oyun", text)
        # No script of any kind in the source (the beacon is added at build time).
        for slug in LEGAL:
            self.assertNotIn("<script src", read_page(slug))

    def test_rights_match_what_the_app_offers(self):
        kvkk = visible_text(read_page("kvkk"))
        arb = (ROOT / "app" / "lib" / "l10n" / "app_tr.arb").read_text(encoding="utf-8")
        for label in ("Verilerimi indir", "Hesabımı sil"):
            self.assertIn(label, kvkk)
            self.assertIn(f'"{label}"', arb)
        self.assertIn('href="/profil"', read_page("kvkk"))
        self.assertIn("otuz gün", kvkk)
        self.assertIn("m. 11", kvkk)
        for basis in ("m. 5/2-c", "m. 5/2-f", "m. 5/2-ç"):
            self.assertIn(basis, kvkk)

    def test_nickname_and_avatar_are_public_but_not_the_email(self):
        """A11.0a: the nickname / avatar may be shown to other players; the
        automatic guest name and the change limit match the database."""
        sentence = "diğer oyunculara açıkça görünebilir; e-posta adresin görünmez"
        mig = (
            ROOT / "supabase" / "migrations" / "20261127100000_a11_0a_profile_identity.sql"
        ).read_text(encoding="utf-8")
        for slug in ("gizlilik", "kvkk"):
            with self.subTest(slug=slug):
                text = visible_text(read_page(slug))
                self.assertIn(sentence, text)
                self.assertIn("Kâşif4821", text)
                self.assertNotIn("görünen ad", text.lower())
        self.assertIn("'Kâşif' || lpad", mig)
        kvkk = visible_text(read_page("kvkk"))
        self.assertIn("30 günde en çok 3 kez", kvkk)
        self.assertIn("if v_used >= 3 then", mig)
        self.assertIn("interval '30 days'", mig)

    def test_sources_page_matches_the_rules(self):
        text = visible_text(read_page("kaynaklar"))
        for needle in (
            "Public Domain",
            "CC0",
            "CC BY-SA",
            "NC",
            "ND",
            "AI canlandırma",
            "OpenStreetMap",
        ):
            self.assertIn(needle, text)

    def test_sources_page_credits_the_home_page_photos(self):
        html = read_page("kaynaklar")
        self.assertIn('<h2 id="ana-sayfa">Ana sayfadaki fotoğraflar</h2>', html)
        part = html[html.index('id="ana-sayfa"') :]
        part = part[: part.index("</ul>")]
        for needle in (
            "Dan McCoy",
            "NARA",
            "https://commons.wikimedia.org/wiki/File:6th_Avenue_and_32nd_Street,_New_York._-_NARA_-_554293.jpg",
            "1 Ekim 1930",
            "Aad van der Drift (avddrift)",
            "https://flickr.com/photos/26365338@N05/14285486046",
            "https://creativecommons.org/licenses/by/2.0/",
            "Kırpıldı, işaretler eklendi",
            "Natural Earth",
        ):
            self.assertIn(needle, part)
        # The Sydney photo has no link (text only).
        sydney = part[part.index("Sidney") :]
        sydney = sydney[: sydney.index("</li>")]
        self.assertNotIn("<a ", sydney)
        self.assertIn("oyunda çıkmaz", html)

    def test_no_third_party_request_from_legal_pages(self):
        # Loaded resources stay on our origin; plain links (<a>) may point to
        # the photo sources and the licence (kaynaklar, A12.4a).
        link_hosts = {
            "flickr.com",
            "creativecommons.org",
            "commons.wikimedia.org",
            "www.loc.gov",
            "images.nasa.gov",
        }
        for slug in ("index", "nasil-oynanir") + LEGAL:
            page = check_site._parse(LANDING / f"{slug}.html")
            for tag, url in page.refs:
                self.assertFalse(re.match(r"(https?:)?//", url), f"{slug}: {tag} {url}")
            for url in page.links:
                if url.startswith("https://[ALAN ADI]") or not re.match(r"https?://", url):
                    continue
                host = re.match(r"https?://([^/]+)", url).group(1)
                self.assertIn(host, link_hosts, f"{slug}: {url}")

    def test_legal_css_is_responsive(self):
        block = CSS[CSS.index("legal pages (A9.3") :]
        self.assertNotRegex(block, r"(?<![-\w])width:\s*[4-9]\d\dpx")
        self.assertIn("table-layout: fixed", block)


class NotFoundPage(unittest.TestCase):
    """A10.7: Cloudflare Pages serves 404.html (status 404) for unknown paths;
    without it Pages would fall back to the home page with no CSP."""

    HTML = (LANDING / "404.html").read_text(encoding="utf-8")

    def test_bilingual_and_links_home_and_play(self):
        text = visible_text(self.HTML)
        self.assertIn("Sayfa bulunamadı", text)
        self.assertIn("Page not found", text)
        self.assertIn('href="/"', self.HTML)
        self.assertIn('href="/oyna"', self.HTML)
        self.assertIn('lang="en"', self.HTML)

    def test_noindex_and_not_in_the_sitemap(self):
        self.assertIn('<meta name="robots" content="noindex">', self.HTML)
        self.assertNotIn("canonical", self.HTML)
        sitemap = (LANDING / "sitemap.xml").read_text(encoding="utf-8")
        self.assertNotIn("404", sitemap)

    def test_uses_the_static_page_design_with_absolute_urls(self):
        self.assertIn('href="/styles.css"', self.HTML)
        self.assertIn('class="site-header"', self.HTML)
        self.assertIn('class="site-footer"', self.HTML)
        for url in re.findall(r'(?:src|href)="([^"]+)"', self.HTML):
            self.assertTrue(url.startswith(("/", "#")), url)

    def test_meta_policy_is_the_static_policy(self):
        page = check_site._parse(LANDING / "404.html")
        self.assertEqual(
            page.meta_csp, [render_headers.meta_policy(render_headers.STATIC_CSP)]
        )

    def test_no_catch_all_rewrite(self):
        redirects = (LANDING / "_redirects").read_text(encoding="utf-8")
        sources = [
            ln.split()[0]
            for ln in redirects.splitlines()
            if ln.strip() and not ln.startswith("#")
        ]
        self.assertNotIn("/*", sources)
        self.assertFalse(any(s.startswith("/404") for s in sources))


class StrictStaticPages(unittest.TestCase):
    """The static policy (style-src 'self', no 'unsafe-inline'): no inline
    style, script or event handler on any static page."""

    def test_no_inline_code(self):
        for path in sorted(LANDING.glob("*.html")):
            page = check_site._parse(path)
            self.assertEqual(page.inline_styles, 0, path.name)
            self.assertEqual(page.inline_scripts, 0, path.name)
            self.assertEqual(page.event_handlers, 0, path.name)

    def test_play_photo_frame_is_in_css(self):
        self.assertNotIn("style=", INDEX)
        block = CSS[CSS.index(".play-photo {") :]
        self.assertIn("margin: 0;", block[: block.index("}")])

if __name__ == "__main__":
    unittest.main()
