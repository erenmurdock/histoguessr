"""Checks the built static site (A9.2): `landing/` or the `site/` folder that
`tools/build_site.ps1` assembles.

    python tools/check_site.py <site-dir> [--site-url https://example.com]
                               [--production]

* Always (ERROR): page structure (lang, one h1, title, description, canonical,
  Open Graph / Twitter tags, img alt), internal links, no third-party request
  from the static pages, robots.txt (only `Allow: /` + `Sitemap:`, never a
  `Disallow`: that would advertise app paths), sitemap <-> noindex consistency
  (the sitemap lists only static pages, never a noindex one), the app page
  (`app.html`) is noindex and the home page is not.
* Leftovers that must not reach production (WARNING normally, ERROR with
  `--production`): `[ALAN ADI]`-style placeholders, `PLACEHOLDER:` markers
  (hero, share image, app icons, footer links), a TASLAK (draft) banner, and a
  missing `--site-url`.

`--site-url` first replaces `https://[ALAN ADI]` in the text files. Standard
library only. Exit code 1 when there is an error.
"""

from __future__ import annotations

import argparse
import re
import sys
from dataclasses import dataclass, field
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import urlparse

SITE_PLACEHOLDER = "https://[ALAN ADI]"

# Cloudflare Web Analytics (A10.2a): the ONE third-party script a static page
# may load, and only with a well-formed token. Never in the app page.
BEACON_URL = "https://static.cloudflareinsights.com/beacon.min.js"
BEACON_TOKEN = re.compile(r'"token"\s*:\s*"[0-9a-f]{32}"')

# [UPPERCASE WORDS] (also Turkish capitals); JSON arrays and Markdown-ish
# brackets with lowercase / digits do not match.
BRACKET_PLACEHOLDER = re.compile(r"\[[A-ZÇĞİÖŞÜ][A-ZÇĞİÖŞÜ0-9 _/.-]{2,}\]")
MARKER = re.compile(r"PLACEHOLDER:[A-Za-z0-9_-]+")
# Inside PNG bytes the marker is followed by arbitrary chunk bytes, so only the
# known names count there.
PNG_MARKER = re.compile(r"PLACEHOLDER:(?:HERO|OG|ICONS)")
DRAFT = re.compile(r"data-draft|draft-banner")

TEXT_SUFFIXES = {".html", ".xml", ".txt", ".svg", ".json"}
PNG_DIRS = ("", "icons")

# Pages the Flutter app serves (rewritten to app.html); links to them are fine.
APP_ROUTES = ("oyna", "gunluk", "giris", "profil", "admin", "oyun")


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
        self.refs: list[tuple[str, str]] = []  # (tag, url) loaded resources
        self.ids: set[str] = set()
        self.img_without_alt = 0
        self.jsonld: list[str] = []
        self._in_jsonld = False
        self.beacons: list[str] = []  # data-cf-beacon values of beacon scripts

    def handle_starttag(self, tag, attrs):
        a = {k: (v or "") for k, v in attrs}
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
        elif tag == "a":
            if "href" in a:
                self.links.append(a["href"])
        elif tag == "script":
            if a.get("src") == BEACON_URL:
                self.beacons.append(a.get("data-cf-beacon", ""))
            elif a.get("src"):
                self.refs.append(("script", a["src"]))
            self._in_jsonld = a.get("type") == "application/ld+json"
            if self._in_jsonld:
                self.jsonld.append("")
        elif tag in ("img", "source", "iframe", "video", "audio"):
            if a.get("src"):
                self.refs.append((tag, a["src"]))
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
    return sorted(p for p in site.glob("*.html") if p.name != "app.html")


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


def _png_files(site: Path) -> list[Path]:
    out: list[Path] = []
    for d in PNG_DIRS:
        folder = site / d if d else site
        if folder.is_dir():
            out.extend(sorted(folder.glob("*.png")))
    return out


def _check_page(path: Path, site: Path, pages: list[Path], r: Report) -> None:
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
        "og:image",
        "twitter:card",
        "twitter:title",
        "twitter:image",
    ):
        if not page.meta.get(key):
            r.error(f"{rel}: meta {key} is missing")
    if "noindex" in page.meta.get("robots", ""):
        r.error(f"{rel}: a static page in the sitemap set must not be noindex")
    if page.img_without_alt:
        r.error(f"{rel}: {page.img_without_alt} <img> without alt")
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


def _check_app_page(site: Path, r: Report) -> None:
    app = site / "app.html"
    if not app.exists():
        return  # landing/ alone has no app page
    page = _parse(app)
    if "noindex" not in page.meta.get("robots", ""):
        r.error("app.html must carry <meta name=\"robots\" content=\"noindex\">")
    if page.beacons or "beacon.min.js" in app.read_text(encoding="utf-8"):
        r.error("app.html must not load the analytics beacon (game urls carry ids)")


def check_site(
    site: Path, *, production: bool = False, site_url: str | None = None
) -> Report:
    report = Report()
    if not (site / "index.html").exists():
        report.error("index.html is missing")
        return report

    if site_url:
        apply_site_url(site, site_url)
    elif production:
        report.error("--site-url is required for a production build")

    pages = static_pages(site)
    for page in pages:
        _check_page(page, site, pages, report)
    _check_robots_and_sitemap(site, pages, report)
    _check_app_page(site, report)
    if production and not any(_parse(p).beacons for p in pages):
        # Optional: only a reminder.
        report.warnings.append(
            "no analytics beacon on the static pages (build_site -AnalyticsToken)"
        )

    # Leftovers.
    for path in _text_files(site):
        text = path.read_text(encoding="utf-8")
        for m in sorted(set(BRACKET_PLACEHOLDER.findall(text))):
            report.leftover(f"{path.name}: placeholder {m}", production)
        for m in sorted(set(MARKER.findall(text))):
            report.leftover(f"{path.name}: marker {m}", production)
        if path.suffix == ".html" and DRAFT.search(text):
            report.leftover(f"{path.name}: TASLAK (draft) banner", production)
    for path in _png_files(site):
        data = path.read_bytes()
        for m in sorted(set(PNG_MARKER.findall(data.decode("latin-1")))):
            rel = path.relative_to(site).as_posix()
            report.leftover(f"{rel}: marker {m}", production)
    return report


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("site", type=Path)
    ap.add_argument("--production", action="store_true")
    ap.add_argument("--site-url")
    args = ap.parse_args(argv)
    report = check_site(
        args.site, production=args.production, site_url=args.site_url
    )
    for w in report.warnings:
        print(f"WARNING  {w}")
    for e in report.errors:
        print(f"ERROR    {e}")
    mode = "production" if args.production else "development"
    print(
        f"{len(report.errors)} error(s), {len(report.warnings)} warning(s) ({mode})"
    )
    return 0 if report.ok else 1


if __name__ == "__main__":
    sys.exit(main())
