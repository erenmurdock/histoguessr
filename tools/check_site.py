"""Checks the built static site (A9.2): `landing/` or the `site/` folder that
`tools/build_site.ps1` assembles.

    python tools/check_site.py <site-dir> [--site-url https://example.com]
                               [--production | --beta]

* Always (ERROR): page structure (lang, one h1, title, description, canonical,
  Open Graph / Twitter tags, img alt), internal links, no third-party request
  from the static pages, robots.txt (only `Allow: /` + `Sitemap:`, never a
  `Disallow`: that would advertise app paths), sitemap <-> noindex consistency
  (the sitemap lists only static pages, never a noindex one), the app page
  (`app.html`) is noindex and the home page is not.
* Static page scripts (A12.4a): only the analytics beacon and our own scripts
  listed in STATIC_SCRIPTS (the home page's `years.js`, the how-to page's `home.js`, `account.js` on
  both), each `defer` and free of network / storage / eval APIs (FORBIDDEN_JS;
  `account.js` may read the one key in ALLOWED_JS, once); srcset candidates count as
  requests; every local resource a static page loads must exist; root-level
  .css / .js files are no-cache.
* Headers (A10.7): each request is answered the way Cloudflare Pages does
  (`render_headers.pages_response`, measured with `wrangler pages dev`: rules
  match the requested path, every matching rule applies and same-name values
  join, *.html addresses and rewrites to them are 308-redirected to the clean
  address): every page and app route must be a 200 with the right file (a
  rewrite target `/app.html` would be a 308 to `/app`), no `_headers` rule may
  name a .html address, one Content-Security-Policy per document (static
  policy on the static pages and /404, app policy on /app and every
  `_redirects` route), no
  merged Cache-Control, long caching only on versioned folders, no-cache on the
  Flutter shell, the shared security headers, policy hygiene (no
  'unsafe-eval', no wildcard / http: / gstatic / unpkg source). Static pages
  carry no inline style or script (their policy forbids it).
* 404.html: present, noindex, not in the sitemap, absolute URLs only, its
  <meta> policy equals the static one.
* Flutter build (when `flutter_bootstrap.js` is there): CanvasKit from our own
  origin (`useLocalCanvasKit`), fallback fonts from `/flutter-fonts/`, the
  vendored MapLibre and Roboto files match their SHA256SUMS.
* Leftovers that must not reach production (WARNING normally, ERROR with
  `--production`): an unrendered `_headers` template or a missing app CSP
  source (`__X_ORIGIN__`), `[ALAN ADI]`-style placeholders, `PLACEHOLDER:` markers
  (hero, share image, app icons, footer links), a TASLAK (draft) banner, and a
  missing `--site-url`.
* `--beta` (A10.3a, closed beta): like `--production`, except that the
  bracket placeholders of the legal pages (not `[ALAN ADI]`) and the TASLAK
  banner on them stay WARNINGS. The domain, the CSP sources, every
  `PLACEHOLDER:*` marker and every other leftover are ERRORS.
* Share image and icons (A12.5): every static page and app.html carry the same
  og:image / twitter:image (absolute address of og-image.jpg, its real type and
  size, a text alternative) and link the same icon files, which must exist;
  app.html is shared as PastPin and names no og:url.

`--site-url` first replaces `https://[ALAN ADI]` in the text files. Standard
library only. Exit code 1 when there is an error.
"""

from __future__ import annotations

import argparse
import hashlib
import re
import sys
from dataclasses import dataclass, field
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import urlparse

import render_headers as rh

SITE_PLACEHOLDER = "https://[ALAN ADI]"

# Cloudflare Web Analytics (A10.2a): the ONE third-party script a static page
# may load, and only with a well-formed token. Never in the app page.
BEACON_URL = "https://static.cloudflareinsights.com/beacon.min.js"
BEACON_TOKEN = re.compile(r'"token"\s*:\s*"[0-9a-f]{32}"')
# A12.4a: our own scripts a static page may load (page file -> script files,
# site-relative). Each must be `defer` and must not touch the network or
# storage (FORBIDDEN_JS). Every other <script src> on a static page is an error.
STATIC_SCRIPTS = {
    "index.html": frozenset({"account.js", "years.js"}),
    "nasil-oynanir.html": frozenset({"account.js", "home.js"}),
}
# R1: the one storage access of the static pages, in this exact form: "is an
# account signed in" (no token, no id). Any other use stays an error.
ALLOWED_JS = {
    "account.js": "win.localStorage.getItem('flutter.histoguessr.account.v1')",
}
FORBIDDEN_JS = re.compile(
    r"\bfetch\s*\(|XMLHttpRequest|sendBeacon|WebSocket|EventSource"
    r"|document\.cookie|localStorage|sessionStorage|indexedDB|caches\."
    r"|\beval\s*\(|new\s+Function\b|\bFunction\s*\(|innerHTML|outerHTML"
    r"|insertAdjacentHTML|document\.write|importScripts|\bimport\s*\("
    r"|serviceWorker|postMessage|window\.open\s*\("
)

# [UPPERCASE WORDS] (also Turkish capitals); JSON arrays and Markdown-ish
# brackets with lowercase / digits do not match.
BRACKET_PLACEHOLDER = re.compile(r"\[[A-ZÇĞİÖŞÜ][A-ZÇĞİÖŞÜ0-9 _/.-]{2,}\]")
MARKER = re.compile(r"PLACEHOLDER:[A-Za-z0-9_-]+")
# Inside image bytes the marker is followed by arbitrary chunk bytes, so only the
# known names count there.
IMAGE_MARKER = re.compile(r"PLACEHOLDER:(?:HERO|OG|ICONS)")
DRAFT = re.compile(r"data-draft|draft-banner")
# A10.3a: what a closed beta may still carry (warnings with --beta): the draft
# legal pages (their placeholders except the domain, their TASLAK banner).
# Everything else stays an error.
LEGAL_PAGES = frozenset(
    {"kvkk.html", "gizlilik.html", "kosullar.html", "kaynaklar.html", "iletisim.html"}
)
DOMAIN_PLACEHOLDER = "[ALAN ADI]"

# A12.5: the link preview image (docs/design/pastpin/simge/og-image.jpg).
SHARE_IMAGE = "og-image.jpg"
SHARE_IMAGE_SIZE = (1200, 630)
# <link> icons every page has: (rel, file, sizes).
PAGE_ICONS = (
    ("icon", "favicon.svg", ""),
    ("icon", "favicon-16.png", "16x16"),
    ("icon", "favicon-32.png", "32x32"),
    ("icon", "favicon-48.png", "48x48"),
    ("icon", "favicon.png", "64x64"),
    ("apple-touch-icon", "apple-touch-icon.png", ""),
)

TEXT_SUFFIXES = {".html", ".xml", ".txt", ".svg", ".json"}
IMAGE_DIRS = ("", "icons")

# Pages the Flutter app serves (rewritten to /app = app.html); links to them
# are fine.
APP_ROUTES = ("oyna", "gunluk", "giris", "profil", "admin", "oyun", "oda")

# Cloudflare Pages serves this for every unknown path (status 404).
NOT_FOUND = "404.html"
# The Flutter page and the clean address Pages serves it at (app.html itself
# is a 308 to it); every _redirects line rewrites here.
APP_PAGE = "app.html"
APP_ADDRESS = "/app"
# A path no file or rule matches (the 404 response's headers).
UNKNOWN_PATH = "/olmayan-yol"

LONG_CACHE = "public, max-age=31536000, immutable"
# Folders whose files may be cached for a year: their path carries a version
# (vendor/<library>/<version>/, flutter-fonts/<family>/v<n>/) or, for the
# static page fonts, a regenerated file gets a new name (A9.2).
LONG_CACHE_DIRS = ("vendor/", "flutter-fonts/", "fonts/")
# Flutter output without a hash in the name: always revalidated.
FLUTTER_SHELL = (
    "flutter_bootstrap.js",
    "flutter.js",
    "flutter_service_worker.js",
    "main.dart.js",
    "version.json",
    "manifest.json",
)
FLUTTER_SHELL_DIRS = ("assets/", "canvaskit/")
SHARED_HEADERS = {
    "x-content-type-options": "nosniff",
    "referrer-policy": "strict-origin-when-cross-origin",
    "x-frame-options": "DENY",
    "strict-transport-security": "max-age=31536000; includeSubDomains",
    "cross-origin-opener-policy": "same-origin",
}
# Powerful features no page uses; clipboard and fullscreen stay allowed (the
# app copies share text and score cards).
DENIED_FEATURES = ("camera", "microphone", "geolocation", "payment", "usb")
# Hosts that must never be a policy source again (A10.7 moved them in-house).
BANNED_SOURCES = ("gstatic.com", "unpkg.com", "googleapis.com", "sentry-cdn.com")
# A10.7: the Sentry JS SDK the plugin injects, rewritten to our copy by the
# shim app.html loads first (app/web/vendor/sentry/README.md).
SENTRY_CDN = "https://browser.sentry-cdn.com/{v}/bundle.tracing.min.js"
SENTRY_LOCAL = "/vendor/sentry/{v}/bundle.tracing.min.js"
SENTRY_SHIM = re.compile(r"^/vendor/sentry/(\d+\.\d+\.\d+)/sentry-self-host\.js$")
SCRIPT_TAG = re.compile(r"<script\b([^>]*)>", re.I)
ATTR = re.compile(r'([\w-]+)(?:\s*=\s*"([^"]*)")?')
FONT_FALLBACK_BASE = "/flutter-fonts/"
ROBOTO_PATH = "flutter-fonts/roboto/v32/KFOmCnqEu92Fr1Me4GZLCzYlKw.woff2"


@dataclass
class Report:
    errors: list[str] = field(default_factory=list)
    warnings: list[str] = field(default_factory=list)

    def error(self, msg: str) -> None:
        self.errors.append(msg)

    def leftover(self, msg: str, production: bool) -> None:
        (self.errors if production else self.warnings).append(msg)

    @property
    def ok(self) -> bool:
        return not self.errors


class _Page(HTMLParser):
    """Collects what the checks need from one HTML file."""

    def __init__(self) -> None:
        super().__init__(convert_charrefs=True)
        self.lang: str | None = None
        self.h1 = 0
        self.title = ""
        self._in_title = False
        self.meta: dict[str, str] = {}
        self.canonical: str | None = None
        self.links: list[str] = []
        self.icons: list[tuple[str, str, str]] = []  # (rel, href, sizes)
        self.refs: list[tuple[str, str]] = []  # (tag, url) loaded resources
        self.ids: set[str] = set()
        self.img_without_alt = 0
        self.jsonld: list[str] = []
        self._in_jsonld = False
        self.beacons: list[str] = []  # data-cf-beacon values of beacon scripts
        self.scripts: list[tuple[str, bool]] = []  # (src, defer) of our scripts
        # A10.7: what a strict CSP (no 'unsafe-inline') would block.
        self.inline_styles = 0  # style="..." attributes and <style> elements
        self.inline_scripts = 0  # executable <script> without src
        self.event_handlers = 0  # on*="..." attributes
        self.meta_csp: list[str] = []
        self.urls: list[str] = []  # every href / src (for 404.html)

    def handle_starttag(self, tag, attrs):
        a = {k: (v or "") for k, v in attrs}
        if "style" in a:
            self.inline_styles += 1
        if tag == "style":
            self.inline_styles += 1
        self.event_handlers += sum(1 for k in a if k.startswith("on"))
        for k in ("href", "src"):
            if a.get(k):
                self.urls.append(a[k])
        if tag == "script" and not a.get("src"):
            if a.get("type", "") != "application/ld+json":
                self.inline_scripts += 1
        equiv = a.get("http-equiv", "").lower()
        if tag == "meta" and equiv == "content-security-policy":
            self.meta_csp.append(a.get("content", ""))
        if "id" in a:
            self.ids.add(a["id"])
        if tag == "html":
            self.lang = a.get("lang")
        elif tag == "h1":
            self.h1 += 1
        elif tag == "title":
            self._in_title = True
        elif tag == "meta":
            key = a.get("name") or a.get("property")
            if key:
                self.meta[key] = a.get("content", "")
        elif tag == "link":
            rel = a.get("rel", "")
            if rel == "canonical":
                self.canonical = a.get("href")
            elif rel in ("stylesheet", "preload", "icon", "apple-touch-icon"):
                self.refs.append(("link", a.get("href", "")))
                if rel in ("icon", "apple-touch-icon"):
                    self.icons.append((rel, a.get("href", ""), a.get("sizes", "")))
        elif tag == "a":
            if "href" in a:
                self.links.append(a["href"])
        elif tag == "script":
            if a.get("src") == BEACON_URL:
                self.beacons.append(a.get("data-cf-beacon", ""))
            elif a.get("src"):
                self.refs.append(("script", a["src"]))
                self.scripts.append((a["src"], "defer" in a))
            self._in_jsonld = a.get("type") == "application/ld+json"
            if self._in_jsonld:
                self.jsonld.append("")
        elif tag in ("img", "source", "iframe", "video", "audio"):
            if a.get("src"):
                self.refs.append((tag, a["src"]))
            # A12.4a: every srcset candidate is a request too.
            for candidate in a.get("srcset", "").split(","):
                url = candidate.strip().split(" ")[0] if candidate.strip() else ""
                if url:
                    self.refs.append((tag, url))
            if tag == "img" and "alt" not in a:
                self.img_without_alt += 1

    def handle_endtag(self, tag):
        if tag == "title":
            self._in_title = False
        if tag == "script":
            self._in_jsonld = False

    def handle_data(self, data):
        if self._in_title:
            self.title += data
        if self._in_jsonld and self.jsonld:
            self.jsonld[-1] += data


def _parse(path: Path) -> _Page:
    page = _Page()
    page.feed(path.read_text(encoding="utf-8"))
    return page


def static_pages(site: Path) -> list[Path]:
    """The indexable static pages: every .html in the site root except the
    Flutter app page."""
    return sorted(
        p for p in site.glob("*.html") if p.name not in (APP_PAGE, NOT_FOUND)
    )


def page_path(page: Path) -> str:
    """The address Pages serves a static page at (clean URL; 404.html at /404,
    /404.html is a 308 to it)."""
    return rh.clean_address(page.name)


def apply_site_url(site: Path, url: str) -> int:
    """Replaces `https://[ALAN ADI]` by [url] (no trailing slash) in the
    site's own text files; returns the number of files changed."""
    base = url.rstrip("/")
    changed = 0
    for path in _text_files(site):
        text = path.read_text(encoding="utf-8")
        if SITE_PLACEHOLDER in text:
            path.write_text(text.replace(SITE_PLACEHOLDER, base), encoding="utf-8")
            changed += 1
    return changed


def _text_files(site: Path) -> list[Path]:
    files = [
        p
        for p in site.iterdir()
        if p.is_file() and p.suffix in TEXT_SUFFIXES and p.name != "manifest.json"
    ]
    return sorted(files)


def _image_files(site: Path) -> list[Path]:
    out: list[Path] = []
    for d in IMAGE_DIRS:
        folder = site / d if d else site
        if folder.is_dir():
            out.extend(
                sorted(p for p in folder.iterdir() if p.suffix in (".png", ".jpg"))
            )
    return out


def jpeg_size(data: bytes) -> tuple[int, int] | None:
    """(width, height) from the frame header of a JPEG file, or None."""
    if data[:2] != b"\xff\xd8":
        return None
    i = 2
    while i + 9 <= len(data) and data[i] == 0xFF:
        kind = data[i + 1]
        if 0xC0 <= kind <= 0xCF and kind not in (0xC4, 0xC8, 0xCC):
            height = int.from_bytes(data[i + 5 : i + 7], "big")
            return int.from_bytes(data[i + 7 : i + 9], "big"), height
        i += 2 + int.from_bytes(data[i + 2 : i + 4], "big")
    return None


def _check_share_and_icons(
    rel: str, page: _Page, site: Path, site_url: str | None, r: Report
) -> None:
    """A12.5: one link preview image and one icon set on every page."""
    base = (site_url or SITE_PLACEHOLDER).rstrip("/")
    if site_url is None:
        # Checked again after an earlier --site-url: the address is filled in.
        m = re.fullmatch(
            rf"(https://[^/]+)/{re.escape(SHARE_IMAGE)}", page.meta.get("og:image", "")
        )
        base = m.group(1) if m else base
    if not base.startswith("https://"):
        r.error(f"{rel}: the share image needs an https address, not {base}")
    expected = {
        "og:image": f"{base}/{SHARE_IMAGE}",
        "og:image:type": "image/jpeg",
        "og:image:width": str(SHARE_IMAGE_SIZE[0]),
        "og:image:height": str(SHARE_IMAGE_SIZE[1]),
        "twitter:card": "summary_large_image",
        "twitter:image": f"{base}/{SHARE_IMAGE}",
    }
    for key, value in expected.items():
        if page.meta.get(key) != value:
            r.error(f"{rel}: meta {key} must be {value}")
    alt = page.meta.get("og:image:alt", "").strip()
    if not alt or page.meta.get("twitter:image:alt", "").strip() != alt:
        r.error(f"{rel}: og:image:alt and twitter:image:alt must carry one text")
    _check_icons(rel, page, site, r)


def _check_icons(rel: str, page: _Page, site: Path, r: Report) -> None:
    found = {(kind, href.lstrip("/"), sizes) for kind, href, sizes in page.icons}
    if found != set(PAGE_ICONS):
        r.error(f"{rel}: icon links differ from PAGE_ICONS")
    for _, name, _ in PAGE_ICONS:
        if not (site / name).is_file():
            r.error(f"{rel}: icon file missing from the site: {name}")


def _check_share_image(site: Path, r: Report) -> None:
    path = site / SHARE_IMAGE
    if not path.is_file():
        r.error(f"{SHARE_IMAGE} is missing")
    elif jpeg_size(path.read_bytes()) != SHARE_IMAGE_SIZE:
        r.error(f"{SHARE_IMAGE}: not a {SHARE_IMAGE_SIZE[0]}x{SHARE_IMAGE_SIZE[1]} JPEG")


def _check_page(
    path: Path, site: Path, pages: list[Path], site_url: str | None, r: Report
) -> None:
    rel = path.name
    page = _parse(path)
    if page.lang != "tr":
        r.error(f'{rel}: <html lang="tr"> is missing')
    if page.h1 != 1:
        r.error(f"{rel}: expected exactly one <h1>, found {page.h1}")
    if not page.title.strip():
        r.error(f"{rel}: <title> is empty")
    if not page.meta.get("description", "").strip():
        r.error(f"{rel}: meta description is missing")
    if not page.canonical:
        r.error(f"{rel}: canonical link is missing")
    for key in (
        "og:title",
        "og:description",
        "og:type",
        "og:url",
        "twitter:title",
    ):
        if not page.meta.get(key):
            r.error(f"{rel}: meta {key} is missing")
    _check_share_and_icons(rel, page, site, site_url, r)
    if "noindex" in page.meta.get("robots", ""):
        r.error(f"{rel}: a static page in the sitemap set must not be noindex")
    if page.img_without_alt:
        r.error(f"{rel}: {page.img_without_alt} <img> without alt")
    _check_inline(rel, page, r)
    for block in page.jsonld:
        import json

        try:
            json.loads(block)
        except ValueError as e:
            r.error(f"{rel}: JSON-LD is not valid JSON ({e})")
    if not page.jsonld:
        r.error(f"{rel}: JSON-LD (WebSite / VideoGame) is missing")

    for value in page.beacons:
        if not BEACON_TOKEN.search(value):
            r.error(f"{rel}: analytics beacon without a valid data-cf-beacon token")

    # No third-party request from a static page (the beacon is checked above).
    for tag, url in page.refs:
        host = urlparse(url).netloc
        if url.startswith("//") or (host and not host.startswith("[")):
            r.error(f"{rel}: third-party {tag} request: {url}")

    # A12.4a: only our own allowed scripts (deferred, network-free), and every
    # local resource must exist in the site.
    _check_static_scripts(rel, page, site, r)
    for tag, url in page.refs:
        parsed = urlparse(url)
        if parsed.scheme or parsed.netloc or url.startswith(("//", "#")):
            continue
        if not (site / parsed.path.lstrip("/")).is_file():
            r.error(f"{rel}: {tag} resource missing from the site: {url}")

    # Internal links.
    known = {p.name for p in pages}
    for href in page.links:
        if href.startswith("#PLACEHOLDER:") or href.startswith("mailto:"):
            continue
        if href.startswith("#"):
            if href[1:] not in page.ids:
                r.error(f"{rel}: link to missing id {href}")
            continue
        parsed = urlparse(href)
        if parsed.scheme or parsed.netloc:
            continue  # external (never a loaded resource, see above)
        path_part = parsed.path
        if path_part in ("", "/"):
            continue
        first = path_part.strip("/").split("/")[0]
        if first in APP_ROUTES:
            continue
        name = path_part.strip("/") + ".html"
        if name not in known and not (site / path_part.strip("/")).exists():
            r.error(f"{rel}: link to a page that does not exist: {href}")


def _check_static_scripts(rel: str, page: _Page, site: Path, r: Report) -> None:
    allowed = STATIC_SCRIPTS.get(rel, frozenset())
    for src, deferred in page.scripts:
        parsed = urlparse(src)
        name = parsed.path.lstrip("/")
        if parsed.scheme or parsed.netloc or src.startswith("//"):
            continue  # reported as a third-party request
        if name not in allowed:
            r.error(f"{rel}: script {src} is not allowed on this page")
            continue
        if not deferred:
            r.error(f"{rel}: script {src} must be loaded with defer")
        path = site / name
        if path.is_file():
            code = path.read_text("utf-8").replace(ALLOWED_JS.get(name, "\0"), "", 1)
            for m in sorted(set(FORBIDDEN_JS.findall(code))):
                r.error(f"{name}: forbidden API in a static page script: {m}")


def _check_robots_and_sitemap(site: Path, pages: list[Path], r: Report) -> None:
    robots = site / "robots.txt"
    if not robots.exists():
        r.error("robots.txt is missing")
    else:
        lines = [
            ln.strip() for ln in robots.read_text(encoding="utf-8").splitlines()
        ]
        rules = [ln for ln in lines if ln and not ln.startswith("#")]
        if any(ln.lower().startswith("disallow") for ln in rules):
            r.error(
                "robots.txt must not contain Disallow (it would list app paths); "
                "privacy comes from noindex in app.html"
            )
        if not any(ln.lower().replace(" ", "") == "allow:/" for ln in rules):
            r.error("robots.txt needs 'Allow: /'")
        if not any(ln.lower().startswith("sitemap:") for ln in rules):
            r.error("robots.txt needs a Sitemap: line")

    sitemap = site / "sitemap.xml"
    if not sitemap.exists():
        r.error("sitemap.xml is missing")
        return
    text = sitemap.read_text(encoding="utf-8")
    locs = re.findall(r"<loc>\s*([^<]+?)\s*</loc>", text)
    if not locs:
        r.error("sitemap.xml lists no page")
    names = {p.name for p in pages}
    for loc in locs:
        path = re.sub(r"^https?://[^/]+", "", loc)  # not urlparse: [ALAN ADI]
        first = path.strip("/").split("/")[0]
        if first in APP_ROUTES:
            r.error(f"sitemap.xml lists an app (noindex) route: {loc}")
            continue
        name = "index.html" if path in ("", "/") else path.strip("/") + ".html"
        if name not in names:
            r.error(f"sitemap.xml lists a page that does not exist: {loc}")
        elif "noindex" in _parse(site / name).meta.get("robots", ""):
            r.error(f"sitemap.xml lists a noindex page: {loc}")


def _check_app_page(site: Path, site_url: str | None, r: Report) -> None:
    app = site / "app.html"
    if not app.exists():
        return  # landing/ alone has no app page
    page = _parse(app)
    if "noindex" not in page.meta.get("robots", ""):
        r.error("app.html must carry <meta name=\"robots\" content=\"noindex\">")
    if page.beacons or "beacon.min.js" in app.read_text(encoding="utf-8"):
        r.error("app.html must not load the analytics beacon (game urls carry ids)")
    # Links to /oyna, /gunluk and /oyun/... are previewed from this page.
    _check_share_and_icons("app.html", page, site, site_url, r)
    if not page.meta.get("og:title", "").startswith("PastPin"):
        r.error("app.html: og:title must start with PastPin")
    if "og:url" in page.meta:
        r.error("app.html: no og:url (it serves many addresses)")


def _check_inline(rel: str, page: _Page, r: Report) -> None:
    """The static policy has no 'unsafe-inline': inline code would not run."""
    if page.inline_styles:
        r.error(f"{rel}: {page.inline_styles} inline style(s) (style-src 'self')")
    if page.inline_scripts:
        r.error(f"{rel}: {page.inline_scripts} inline script(s) (script-src)")
    if page.event_handlers:
        r.error(f"{rel}: {page.event_handlers} on* event handler attribute(s)")


def _check_not_found(site: Path, r: Report) -> None:
    path = site / NOT_FOUND
    if not path.exists():
        r.error(f"{NOT_FOUND} is missing (unknown paths would get no CSP)")
        return
    page = _parse(path)
    if page.lang != "tr":
        r.error(f'{NOT_FOUND}: <html lang="tr"> is missing')
    if page.h1 != 1:
        r.error(f"{NOT_FOUND}: expected exactly one <h1>, found {page.h1}")
    if "noindex" not in page.meta.get("robots", ""):
        r.error(f"{NOT_FOUND} must be noindex")
    if page.canonical:
        r.error(f"{NOT_FOUND} must not have a canonical link")
    _check_inline(NOT_FOUND, page, r)
    _check_icons(NOT_FOUND, page, site, r)
    # Served under any path: a relative URL would resolve below it.
    for url in page.urls:
        if not (url.startswith("/") or url.startswith("#") or urlparse(url).scheme):
            r.error(f"{NOT_FOUND}: relative URL {url} (use an absolute path)")
        if url.startswith("//") or (urlparse(url).netloc and url != BEACON_URL):
            r.error(f"{NOT_FOUND}: third-party URL {url}")
    expected = rh.meta_policy(rh.STATIC_CSP)
    if page.meta_csp != [expected]:
        r.error(
            f"{NOT_FOUND}: <meta> Content-Security-Policy must be exactly the "
            f"static policy without frame-ancestors: {expected}"
        )


def _sources(policy: str) -> dict[str, list[str]]:
    out: dict[str, list[str]] = {}
    for part in policy.split(";"):
        words = part.split()
        if words:
            out[words[0]] = words[1:]
    return out


def _check_policy(kind: str, policy: str, r: Report) -> None:
    """Hygiene of one Content-Security-Policy value."""
    d = _sources(policy)
    for name in ("default-src", "object-src", "base-uri", "frame-ancestors"):
        if name not in d:
            r.error(f"{kind} CSP: {name} is missing")
    if d.get("object-src") != ["'none'"]:
        r.error(f"{kind} CSP: object-src must be 'none'")
    if d.get("frame-ancestors") != ["'none'"]:
        r.error(f"{kind} CSP: frame-ancestors must be 'none'")
    for name, values in d.items():
        for v in values:
            low = v.lower()
            if low in ("'unsafe-eval'", "*", "http:", "https:"):
                r.error(f"{kind} CSP: {name} allows {v}")
            if low in ("data:", "blob:") and name != "img-src":
                r.error(f"{kind} CSP: {name} allows {v} (only img-src may)")
            if low.startswith("http://"):
                r.error(f"{kind} CSP: {name} allows plain http ({v})")
            if "*" in low and low != "*":
                r.error(f"{kind} CSP: {name} has a wildcard source ({v})")
            if any(b in low for b in BANNED_SOURCES):
                r.error(f"{kind} CSP: {name} allows {v} (self-hosted since A10.7)")
    if "'unsafe-inline'" in d.get("script-src", []):
        r.error(f"{kind} CSP: script-src allows 'unsafe-inline'")
    _check_sockets(kind, d, r)


def _check_sockets(kind: str, d: dict[str, list[str]], r: Report) -> None:
    """A13.7: the app's only web socket is Supabase Realtime, on the host of
    the Supabase https source; static pages have none."""
    sockets = []
    for name, values in d.items():
        for v in values:
            low = v.lower()
            if low in ("wss:", "ws:") or low.startswith("ws://"):
                r.error(f"{kind} CSP: {name} allows {v}")
            elif low.startswith("wss://"):
                if kind != "app" or name != "connect-src":
                    r.error(f"{kind} CSP: {name} allows a web socket ({v})")
                else:
                    sockets.append(low)
    if kind != "app":
        return
    if rh.SUPABASE_WSS_MARKER in d.get("connect-src", []):
        return  # SUPABASE_URL is missing: reported with the other markers
    if len(sockets) != 1:
        r.error(
            f"app CSP: connect-src needs exactly one wss:// source, found {len(sockets)}"
        )
        return
    https = "https" + sockets[0].removeprefix("wss")
    # The Supabase origin comes first after 'self' (render_headers.APP_CSP).
    if d["connect-src"][1:3] != [https, sockets[0]]:
        r.error("app CSP: the wss:// source is not the Supabase host")


def _redirect_sources(site: Path) -> list[str]:
    path = site / "_redirects"
    if not path.exists():
        return []
    out = []
    for ln in path.read_text(encoding="utf-8").splitlines():
        parts = ln.split()
        if parts and not parts[0].startswith("#"):
            out.append(parts[0])
    return out


def _check_redirects(site: Path, r: Report) -> None:
    for ln in (site / "_redirects").read_text(encoding="utf-8").splitlines():
        parts = ln.split()
        if not parts or parts[0].startswith("#"):
            continue
        src = parts[0]
        if parts[1:] != [APP_ADDRESS, "200"]:
            r.error(
                f"_redirects: {src} must rewrite to {APP_ADDRESS} 200 (Pages "
                f"answers a rewrite to /{APP_PAGE} with a 308 to {APP_ADDRESS})"
            )
        if src in ("/", "/*") or src.startswith("/404"):
            r.error(f"_redirects: {src} would hide 404.html or the home page")
        first = src.strip("/").split("/")[0]
        if first not in APP_ROUTES:
            r.error(f"_redirects: {src} is not an app route")


def _site_files(site: Path, *, all_files: bool = False) -> list[str]:
    return sorted(
        p.relative_to(site).as_posix()
        for p in site.rglob("*")
        if p.is_file() and (all_files or not p.name.startswith("_"))
    )


def _check_headers(site: Path, production: bool, r: Report) -> None:
    path = site / "_headers"
    if not path.exists():
        r.error("_headers is missing")
        return
    text = path.read_text(encoding="utf-8")
    for n, line in enumerate(text.splitlines(), 1):
        if len(line) > 2000:
            r.error(f"_headers:{n}: longer than 2000 characters (Pages limit)")
    if rh.POLICY_MARKER.search(rh.active_text(text)):
        r.leftover("_headers: CSP template not rendered (build_site.ps1)", production)
        text = rh.render(text, {})
    for m in sorted(set(rh.ORIGIN_MARKER.findall(rh.active_text(text)))):
        r.leftover(f"_headers: app CSP source {m} not set (-DefineFile)", production)
    try:
        rules = rh.parse_headers(text)
    except ValueError as e:
        r.error(str(e))
        return
    if len(rules) > 100:
        r.error(f"_headers: {len(rules)} rules (Pages allows 100)")
    for rule in rules:
        if rule.pattern.endswith(".html"):
            r.error(
                f"_headers: rule {rule.pattern} only reaches a 308 (Pages "
                f"redirects *.html to the clean address, e.g. "
                f"{rh.clean_address(rule.pattern.lstrip('/').replace('*', 'x'))}"
                f"); name that path instead"
            )
    redirects_path = site / "_redirects"
    redirects = rh.parse_redirects(
        redirects_path.read_text(encoding="utf-8") if redirects_path.exists() else ""
    )
    # The landing/ source has no app.html yet (build_site.ps1 adds it): model
    # the built site.
    files = set(_site_files(site, all_files=True)) | {APP_PAGE}
    if rh.CSP_REPORT_ONLY in rh.active_text(text) and production:
        r.warnings.append(
            "_headers: CSP is Report-Only (nothing is blocked; drop -CspReportOnly "
            "for the public launch)"
        )

    def csp_of(h: dict[str, list[str]]) -> list[str]:
        return h.get(rh.CSP.lower(), []) + h.get(rh.CSP_REPORT_ONLY.lower(), [])

    def one(where: str, h: dict[str, list[str]], name: str) -> str | None:
        values = h.get(name, [])
        if len(values) > 1:
            r.error(f"{where}: {len(values)} {name} values would be merged")
        return values[0] if len(values) == 1 else None

    def shared(where: str, h: dict[str, list[str]]) -> None:
        for name, value in SHARED_HEADERS.items():
            if h.get(name) != [value]:
                r.error(f"{where}: {name} must be '{value}'")
        pp = h.get("permissions-policy", [])
        if len(pp) != 1:
            r.error(f"{where}: one Permissions-Policy expected")
        else:
            for feature in DENIED_FEATURES:
                if f"{feature}=()" not in pp[0]:
                    r.error(f"{where}: Permissions-Policy must deny {feature}")
            for feature in ("clipboard-write", "fullscreen"):
                if feature in pp[0]:
                    r.error(f"{where}: Permissions-Policy must not touch {feature}")

    # Documents: (address, the file Pages must answer it with).
    static_docs = [(page_path(p), p.name) for p in static_pages(site)]
    if (site / NOT_FOUND).exists():
        static_docs.append((page_path(site / NOT_FOUND), NOT_FOUND))
    app_docs = [(APP_ADDRESS, APP_PAGE)] + [
        (src.replace("*", "x"), APP_PAGE) for src in _redirect_sources(site)
    ]
    policies: dict[str, set[str]] = {"static": set(), "app": set()}
    for kind, docs in (("static", static_docs), ("app", app_docs)):
        for doc, expected in docs:
            resp = rh.pages_response(files, rules, redirects, doc)
            if resp.status != 200 or resp.file != expected:
                answer = (
                    f"{resp.status} -> {resp.location}"
                    if resp.location
                    else f"{resp.status} {resp.file}"
                )
                r.error(
                    f"{doc}: Pages answers {answer}, not 200 {expected} (the "
                    f"browser would land on a path without this rule)"
                )
                continue
            h = resp.headers
            shared(doc, h)
            csp = csp_of(h)
            if len(csp) != 1:
                r.error(f"{doc}: expected one {kind} CSP, found {len(csp)}")
            else:
                policies[kind].add(csp[0])
            if one(doc, h, "cache-control") != "no-cache":
                r.error(f"{doc}: Cache-Control must be no-cache")
    for kind, found in policies.items():
        if len(found) > 1:
            r.error(f"{kind} documents do not share one CSP")
        for policy in found:
            _check_policy(kind, policy, r)
    if policies["static"] and policies["static"] != {rh.STATIC_CSP}:
        r.error("static CSP differs from render_headers.STATIC_CSP")
    for policy in policies["static"]:
        d = _sources(policy)
        if "'unsafe-inline'" in policy:
            r.error("static CSP: 'unsafe-inline' is not allowed")
        external = {
            v for vs in d.values() for v in vs if v.startswith("https://")
        }
        if external - {
            "https://static.cloudflareinsights.com",
            "https://cloudflareinsights.com",
        }:
            r.error(f"static CSP: unexpected third party {sorted(external)}")
    if policies["static"] & policies["app"]:
        r.error("app routes carry the static CSP")
    # Unknown paths: 404.html with the shared headers only (its policy is in
    # its <meta> tag); a header CSP there would merge with nothing but must be
    # the static one if a rule ever adds it.
    resp = rh.pages_response(files, rules, redirects, UNKNOWN_PATH)
    if (site / NOT_FOUND).exists() and (resp.status, resp.file) != (404, NOT_FOUND):
        r.error(f"{UNKNOWN_PATH}: expected 404 {NOT_FOUND}, got {resp.status}")
    shared(UNKNOWN_PATH, resp.headers)
    if any(p != rh.STATIC_CSP for p in csp_of(resp.headers)):
        r.error(f"{UNKNOWN_PATH}: a 404 response carries a non-static CSP")

    # Files.
    for rel in _site_files(site):
        where = "/" + rel
        h = rh.headers_for(rules, where)
        if csp_of(h) and not rel.endswith(".html"):
            r.error(f"{where}: a CSP on a non-document (a worker would inherit it)")
        cache = one(where, h, "cache-control")
        if cache == LONG_CACHE and not rel.startswith(LONG_CACHE_DIRS):
            r.error(f"{where}: cached for a year but its name has no version")
        if rel.startswith(("vendor/", "flutter-fonts/")) and cache != LONG_CACHE:
            r.error(f"{where}: versioned file should be cached long ({LONG_CACHE})")
        if (rel in FLUTTER_SHELL or rel.startswith(FLUTTER_SHELL_DIRS)) and (
            cache != "no-cache"
        ):
            r.error(f"{where}: Flutter file without a hash must be no-cache")
        # A12.4a: the static pages' own style and script files have no version
        # in their name: revalidate on every load so they never lag the HTML.
        if "/" not in rel and rel.endswith((".css", ".js")) and cache != "no-cache":
            r.error(f"{where}: unversioned style/script must be no-cache")
        if rel.endswith(".mjs") and not (
            h.get("content-type", [""])[0].startswith("text/javascript")
        ):
            r.error(f"{where}: .mjs must be served as text/javascript")


def _check_checksums(site: Path, r: Report) -> None:
    for sums in sorted(site.rglob("SHA256SUMS")):
        folder = sums.parent
        rel = folder.relative_to(site).as_posix()
        for line in sums.read_text(encoding="utf-8").splitlines():
            if not line.strip():
                continue
            digest, _, name = line.partition("  ")
            target = folder / name.strip()
            if not target.exists():
                r.error(f"{rel}/SHA256SUMS: {name} is missing")
            elif hashlib.sha256(target.read_bytes()).hexdigest() != digest.strip():
                r.error(f"{rel}/{name}: does not match SHA256SUMS")


def _check_flutter_build(site: Path, r: Report) -> None:
    """Only for a real build (flutter_bootstrap.js present)."""
    boot = site / "flutter_bootstrap.js"
    if not (site / "app.html").exists() or not boot.exists():
        return
    text = boot.read_text(encoding="utf-8")
    if '"useLocalCanvasKit":true' not in text.replace(" ", ""):
        r.error(
            "flutter_bootstrap.js: CanvasKit would load from www.gstatic.com "
            "(build with --no-web-resources-cdn)"
        )
    if not (site / "canvaskit" / "canvaskit.wasm").exists():
        r.error("canvaskit/canvaskit.wasm is missing")
    if f'fontFallbackBaseUrl: "{FONT_FALLBACK_BASE}"' not in text:
        r.error(
            "flutter_bootstrap.js: fontFallbackBaseUrl is not "
            f"{FONT_FALLBACK_BASE} (fonts would load from fonts.gstatic.com)"
        )
    if not (site / ROBOTO_PATH).exists():
        r.error(f"{ROBOTO_PATH} is missing (the engine loads it at start-up)")
    if not list(site.glob("vendor/maplibre-gl/*/maplibre-gl.mjs")):
        r.error("vendor/maplibre-gl/<version>/maplibre-gl.mjs is missing")
    page = _parse(site / "app.html")
    if page.inline_scripts:
        r.error("app.html: inline script (script-src has no 'unsafe-inline')")
    _check_sentry_self_host(site, r)


def _check_sentry_self_host(site: Path, r: Report) -> None:
    """The Sentry JS SDK comes from our own origin: app.html loads the shim
    (a plain, blocking script) before flutter_bootstrap.js, the shim maps
    exactly the plugin's CDN address of that version to our copy, and the
    copy is listed in the version folder's SHA256SUMS."""
    html = (site / "app.html").read_text(encoding="utf-8")
    tags = [
        {k.lower(): (v or "") for k, v in ATTR.findall(m.group(1))}
        for m in SCRIPT_TAG.finditer(html)
    ]
    srcs = [tag.get("src", "") for tag in tags]
    shims = [i for i, s in enumerate(srcs) if SENTRY_SHIM.match(s)]
    if len(shims) != 1:
        r.error(
            "app.html: expected one <script src=\"/vendor/sentry/<version>/"
            "sentry-self-host.js\"> (the Sentry JS SDK would load from "
            "browser.sentry-cdn.com, which the CSP blocks)"
        )
        return
    i = shims[0]
    tag = tags[i]
    if "async" in tag or "defer" in tag or tag.get("type") == "module":
        r.error("app.html: the Sentry shim must be a plain blocking script")
    boot = [j for j, s in enumerate(srcs) if s.endswith("flutter_bootstrap.js")]
    if not boot or boot[0] < i:
        r.error("app.html: the Sentry shim must come before flutter_bootstrap.js")
    version = SENTRY_SHIM.match(srcs[i]).group(1)
    folder = site / "vendor" / "sentry" / version
    shim = folder / "sentry-self-host.js"
    if not shim.exists():
        r.error(f"{srcs[i]} is missing")
        return
    pairs = re.findall(r'"(https://[^"]+)"\s*:\s*"([^"]+)"', shim.read_text("utf-8"))
    expected = (SENTRY_CDN.format(v=version), SENTRY_LOCAL.format(v=version))
    if pairs != [expected]:
        r.error(
            f"{srcs[i]}: must map exactly {expected[0]} -> {expected[1]} "
            f"(found {pairs})"
        )
    bundle = site / expected[1].lstrip("/")
    if not bundle.exists():
        r.error(f"{expected[1]} is missing (Sentry would not load)")
    sums = folder / "SHA256SUMS"
    listed = (
        {ln.partition("  ")[2].strip() for ln in sums.read_text("utf-8").splitlines()}
        if sums.exists()
        else set()
    )
    for name in ("bundle.tracing.min.js", "sentry-self-host.js"):
        if name not in listed:
            r.error(f"vendor/sentry/{version}/SHA256SUMS does not list {name}")


def check_site(
    site: Path,
    *,
    production: bool = False,
    beta: bool = False,
    site_url: str | None = None,
) -> Report:
    if production and beta:
        raise ValueError("production and beta are exclusive")
    # Beta is checked like production; only the leftovers it tolerates (see
    # the module docstring) are downgraded to warnings below.
    strict = production or beta
    report = Report()
    if not (site / "index.html").exists():
        report.error("index.html is missing")
        return report

    if site_url:
        apply_site_url(site, site_url)
    elif strict:
        report.error("--site-url is required for a production or beta build")

    pages = static_pages(site)
    for page in pages:
        _check_page(page, site, pages, site_url, report)
    _check_robots_and_sitemap(site, pages, report)
    _check_app_page(site, site_url, report)
    _check_share_image(site, report)
    _check_not_found(site, report)
    if (site / "_redirects").exists():
        _check_redirects(site, report)
    _check_headers(site, strict, report)
    _check_checksums(site, report)
    _check_flutter_build(site, report)
    if strict and not any(_parse(p).beacons for p in pages):
        # Optional: only a reminder.
        report.warnings.append(
            "no analytics beacon on the static pages (build_site -AnalyticsToken)"
        )

    # Leftovers.
    for path in _text_files(site):
        text = path.read_text(encoding="utf-8")
        legal = path.name in LEGAL_PAGES
        for m in sorted(set(BRACKET_PLACEHOLDER.findall(text))):
            ok_in_beta = legal and m != DOMAIN_PLACEHOLDER
            report.leftover(
                f"{path.name}: placeholder {m}", strict and not (beta and ok_in_beta)
            )
        for m in sorted(set(MARKER.findall(text))):
            report.leftover(f"{path.name}: marker {m}", strict)
        if path.suffix == ".html" and DRAFT.search(text):
            report.leftover(
                f"{path.name}: TASLAK (draft) banner", strict and not (beta and legal)
            )
    for path in _image_files(site):
        data = path.read_bytes()
        for m in sorted(set(IMAGE_MARKER.findall(data.decode("latin-1")))):
            rel = path.relative_to(site).as_posix()
            report.leftover(f"{rel}: marker {m}", strict)
    return report


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("site", type=Path)
    mode_group = ap.add_mutually_exclusive_group()
    mode_group.add_argument("--production", action="store_true")
    mode_group.add_argument("--beta", action="store_true")
    ap.add_argument("--site-url")
    args = ap.parse_args(argv)
    report = check_site(
        args.site,
        production=args.production,
        beta=args.beta,
        site_url=args.site_url,
    )
    for w in report.warnings:
        print(f"WARNING  {w}")
    for e in report.errors:
        print(f"ERROR    {e}")
    mode = (
        "production" if args.production else "beta" if args.beta else "development"
    )
    print(
        f"{len(report.errors)} error(s), {len(report.warnings)} warning(s) ({mode})"
    )
    return 0 if report.ok else 1


if __name__ == "__main__":
    sys.exit(main())
