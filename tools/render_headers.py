"""Content-Security-Policy and the `_headers` file of the built site (A10.7).

    python tools/render_headers.py <site-dir> [--define-file app/config/x.json]
                                   [--csp-report-only]

`landing/_headers` is a template: `__STATIC_CSP__` and `__APP_CSP__` stand for
the two policies below. They are written out here (one place; check_site.py and
the tests read them from this module). The app policy names the services the
app talks to; their addresses are never hard-coded: they come from the same
`--dart-define-from-file` JSON the Flutter build uses, and only these public
fields are read (keys and tokens never are):

    SUPABASE_URL        -> REST, Auth, Edge Functions (one origin) and the
                           same host as wss:// (Realtime, the room bell)
    R2_PUBLIC_BASE_URL  -> game images
    MAP_STYLE_URL       -> map style, tiles, glyphs, sprites (OpenFreeMap)
    SENTRY_DSN          -> error reports (only the host; optional)

A missing value leaves its `__X_ORIGIN__` marker in place; check_site.py then
warns (development) or fails (`--production`). `--csp-report-only` sends the
policies as Content-Security-Policy-Report-Only (preview / beta: violations
only show in the browser console, nothing is blocked).

The module also models how Cloudflare Pages applies `_headers` (every matching
rule applies, a header set twice is joined with ", ", `! Name` drops what an
earlier rule set) so the checks can compute the headers of any path.

Standard library only. Exit code 1 for an invalid define file value.
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from dataclasses import dataclass
from pathlib import Path
from urllib.parse import urlsplit

STATIC_TOKEN = "__STATIC_CSP__"
APP_TOKEN = "__APP_CSP__"
CSP = "Content-Security-Policy"
CSP_REPORT_ONLY = "Content-Security-Policy-Report-Only"

# Static pages (home, legal pages, 404). Only the Cloudflare Web Analytics
# beacon is third party (A10.2a): the script and where it reports to.
STATIC_CSP = (
    "default-src 'self'; "
    "script-src 'self' https://static.cloudflareinsights.com; "
    "connect-src 'self' https://cloudflareinsights.com; "
    "img-src 'self' data:; "
    "style-src 'self'; "
    "font-src 'self'; "
    "frame-ancestors 'none'; "
    "base-uri 'self'; "
    "form-action 'self'; "
    "object-src 'none'"
)

# The Flutter app (app.html, served at /app, and every route _redirects
# rewrites to /app).
# Why each source is there (see CLAUDE.md, A10.7):
#   'wasm-unsafe-eval'   CanvasKit compiles WebAssembly (nothing else: the
#                        dart2js output has no eval / new Function).
#   challenges.cloudflare.com  Turnstile api.js (script) and its iframe (frame).
#   style 'unsafe-inline'  the engine inserts <style> elements; a nonce would
#                        have to change per response, which static Pages
#                        headers cannot do.
#   img data: blob:      MapLibre decodes images through blob: URLs and its
#                        stylesheet uses data: SVGs; the engine's <img> codec
#                        path uses blob: too.
#   R2 (img + connect)   game images (Flutter web fetches and decodes them;
#                        img-src covers an <img> fallback).
#   worker-src 'self'    MapLibre's module worker, same origin (no blob:).
#   wss://<Supabase host>  the room bell (A13.7, Supabase Realtime); always the
#                        same host as the https source, never a bare wss:.
# No fonts.gstatic.com (the
# engine's fallback fonts are self-hosted, flutter-fonts/), no unpkg/gstatic.
APP_CSP = (
    "default-src 'self'; "
    "script-src 'self' 'wasm-unsafe-eval' https://challenges.cloudflare.com; "
    "style-src 'self' 'unsafe-inline'; "
    "img-src 'self' data: blob: __R2_ORIGIN__; "
    "font-src 'self'; "
    "connect-src 'self' __SUPABASE_ORIGIN__ __SUPABASE_WSS_ORIGIN__"
    " __R2_ORIGIN__ __MAP_ORIGIN__ __SENTRY_ORIGIN__; "
    "worker-src 'self'; "
    "frame-src https://challenges.cloudflare.com; "
    "frame-ancestors 'none'; "
    "base-uri 'self'; "
    "form-action 'self'; "
    "object-src 'none'"
)

# define-file key -> marker
ORIGIN_FIELDS = {
    "SUPABASE_URL": "__SUPABASE_ORIGIN__",
    "R2_PUBLIC_BASE_URL": "__R2_ORIGIN__",
    "MAP_STYLE_URL": "__MAP_ORIGIN__",
    "SENTRY_DSN": "__SENTRY_ORIGIN__",
}
OPTIONAL_FIELDS = {"SENTRY_DSN"}
# Derived from SUPABASE_URL: same host and port, for the web socket.
SUPABASE_WSS_MARKER = "__SUPABASE_WSS_ORIGIN__"
ORIGIN_MARKER = re.compile(r"__[A-Z0-9_]+?_ORIGIN__")
POLICY_MARKER = re.compile(r"__(?:STATIC|APP)_CSP__")

# Directive allowed in a meta tag? (frame-ancestors, report-uri, sandbox: no)
META_FORBIDDEN = ("frame-ancestors",)


class DefineError(ValueError):
    """A define-file value that is not a usable https address. The message
    names the field, never its value (a DSN carries a key)."""


def origin_of(field: str, value: str) -> str:
    """`https://host[:port]` of a define value (path, query, user info and a
    Sentry DSN's key dropped)."""
    try:
        parts = urlsplit(value.strip())
        host = parts.hostname
        port = parts.port
    except ValueError as e:
        raise DefineError(f"{field} is not a valid URL") from e
    if parts.scheme != "https" or not host:
        raise DefineError(f"{field} must be an https:// address")
    if not re.fullmatch(r"[a-z0-9.-]+", host):
        raise DefineError(f"{field} has an unexpected host name")
    return f"https://{host}" + (f":{port}" if port else "")


def origins_from_defines(defines: dict) -> dict[str, str]:
    """marker -> origin for every field with a value; an empty optional field
    (no Sentry) maps to "" (the source is simply left out)."""
    out: dict[str, str] = {}
    for field, marker in ORIGIN_FIELDS.items():
        value = defines.get(field)
        if not isinstance(value, str) or not value.strip():
            if field in OPTIONAL_FIELDS:
                out[marker] = ""
            continue
        out[marker] = origin_of(field, value)
        if field == "SUPABASE_URL":
            out[SUPABASE_WSS_MARKER] = "wss" + out[marker].removeprefix("https")
    return out


def active_text(text: str) -> str:
    """`_headers` without its comment lines."""
    return "\n".join(
        ln for ln in text.splitlines() if not ln.lstrip().startswith("#")
    )


def _tidy(policy: str) -> str:
    return re.sub(r" {2,}", " ", policy).replace(" ;", ";").strip()


def app_policy(origins: dict[str, str]) -> str:
    policy = APP_CSP
    for marker, origin in origins.items():
        policy = policy.replace(marker, origin)
    return _tidy(policy)


def meta_policy(policy: str) -> str:
    """The policy without the directives a <meta> tag may not carry."""
    keep = [
        d.strip()
        for d in policy.split(";")
        if d.strip() and d.split()[0] not in META_FORBIDDEN
    ]
    return "; ".join(keep)


def render(
    template: str, origins: dict[str, str], *, report_only: bool = False
) -> str:
    app = app_policy(origins)
    out = []
    for line in template.splitlines(keepends=True):
        if not line.lstrip().startswith("#"):  # comments stay as written
            line = line.replace(STATIC_TOKEN, STATIC_CSP).replace(APP_TOKEN, app)
            if report_only:
                line = re.sub(rf"^(\s+){CSP}:", rf"\1{CSP_REPORT_ONLY}:", line)
        out.append(line)
    return "".join(out)


# --- How Cloudflare Pages applies _headers ---------------------------------


@dataclass
class Rule:
    pattern: str
    set: list[tuple[str, str]]  # (name, value) in file order
    detach: list[str]  # lower-case names
    regex: re.Pattern


def _pattern_regex(pattern: str) -> re.Pattern:
    out = ""
    i = 0
    while i < len(pattern):
        ch = pattern[i]
        if ch == "*":
            out += "(.*)"
            i += 1
        elif ch == ":" and i + 1 < len(pattern) and pattern[i + 1].isalpha():
            m = re.match(r":[A-Za-z]\w*", pattern[i:])
            out += "([^/]+)"
            i += len(m.group(0))
        else:
            out += re.escape(ch)
            i += 1
    return re.compile(f"^{out}$")


def parse_headers(text: str) -> list[Rule]:
    rules: list[Rule] = []
    for raw in text.splitlines():
        if not raw.strip() or raw.lstrip().startswith("#"):
            continue
        if not raw[0].isspace():
            pat = raw.strip()
            rules.append(Rule(pat, [], [], _pattern_regex(pat)))
            continue
        if not rules:
            raise ValueError("_headers: header line before any URL pattern")
        line = raw.strip()
        if line.startswith("! "):
            rules[-1].detach.append(line[2:].strip().lower())
        else:
            name, _, value = line.partition(":")
            rules[-1].set.append((name.strip(), value.strip()))
    return rules


def headers_for(rules: list[Rule], path: str) -> dict[str, list[str]]:
    """lower-case name -> every value set for [path], in order (Pages joins
    them with ", "; more than one value is a merge)."""
    out: dict[str, list[str]] = {}
    for rule in rules:
        if not rule.regex.match(path):
            continue
        for name in rule.detach:
            out.pop(name, None)
        for name, value in rule.set:
            out.setdefault(name.lower(), []).append(value)
    return out


# --- How Cloudflare Pages answers a request (A10.7 fix) ----------------------
# Measured with `wrangler pages dev` (4.176), the docs being silent on it:
# * _headers rules match the REQUESTED path, on a _redirects rewrite too
#   (never the rewrite target);
# * every *.html address is answered with a 308 to its clean form
#   (/app.html -> /app, /x/index.html -> /x/, /404.html -> /404), and so is a
#   200 rewrite whose target is such an address: the browser gets the 308 and
#   lands on the clean path, which only matches its own rules;
# * /app serves app.html, /app/ -> 308 /app; /x -> 308 /x/ when only
#   x/index.html exists;
# * only the first matching _redirects line applies;
# * an unknown path gets 404.html with status 404 (no 404.html: the root
#   index.html with 200).


@dataclass
class Redirect:
    source: str
    target: str
    status: int
    regex: re.Pattern


@dataclass
class Response:
    status: int
    headers: dict[str, list[str]]
    file: str | None = None  # site-relative path of the body
    location: str | None = None


def parse_redirects(text: str) -> list[Redirect]:
    out: list[Redirect] = []
    for raw in text.splitlines():
        parts = raw.split()
        if not parts or parts[0].startswith("#"):
            continue
        status = int(parts[2]) if len(parts) > 2 else 302
        out.append(Redirect(parts[0], parts[1], status, _pattern_regex(parts[0])))
    return out


def clean_address(rel: str) -> str:
    """The address Pages serves the HTML file [rel] (site-relative) at."""
    clean = "/" + rel[: -len(".html")]
    if clean == "/index":
        return "/"
    if clean.endswith("/index"):
        return clean[: -len("index")]
    return clean


def _asset(files: set[str], path: str) -> tuple[int, str | None]:
    """(200, file) | (308, location) | (404, None) for a static asset path."""
    rel = path.lstrip("/")
    if rel.endswith(".html") and rel in files:
        return 308, clean_address(rel)
    if path.endswith("/"):
        base = rel.rstrip("/")
        index = f"{base}/index.html" if base else "index.html"
        if index in files:
            return 200, index
        if base and f"{base}.html" in files:
            return 308, "/" + base
        return 404, None
    if rel in files:
        return 200, rel
    if f"{rel}.html" in files:
        return 200, f"{rel}.html"
    if f"{rel}/index.html" in files:
        return 308, path + "/"
    return 404, None


def pages_response(
    files: set[str], rules: list[Rule], redirects: list[Redirect], path: str
) -> Response:
    """What Pages answers for [path], given the site's files (site-relative,
    '/'-separated), its _headers rules and its _redirects lines."""
    headers = headers_for(rules, path)
    target = path
    for rd in redirects:
        m = rd.regex.match(path)
        if not m:
            continue
        dst = rd.target.replace(":splat", m.group(1) if m.groups() else "")
        if rd.status != 200:
            return Response(rd.status, headers, location=dst)
        target = dst
        break
    status, where = _asset(files, target)
    if status == 200:
        return Response(200, headers, file=where)
    if status == 308:
        return Response(308, headers, location=where)
    if "404.html" in files:
        return Response(404, headers, file="404.html")
    return Response(200, headers, file="index.html")


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("site", type=Path)
    ap.add_argument("--define-file", type=Path)
    ap.add_argument("--csp-report-only", action="store_true")
    args = ap.parse_args(argv)

    origins: dict[str, str] = {}
    if args.define_file:
        try:
            defines = json.loads(args.define_file.read_text(encoding="utf-8"))
            if not isinstance(defines, dict):
                raise DefineError("the define file is not a JSON object")
            origins = origins_from_defines(defines)
        except (OSError, ValueError) as e:
            print(f"render_headers: {e}", file=sys.stderr)
            return 1

    path = args.site / "_headers"
    text = render(
        path.read_text(encoding="utf-8"), origins, report_only=args.csp_report_only
    )
    path.write_text(text, encoding="utf-8", newline="\n")
    missing = sorted(set(ORIGIN_MARKER.findall(active_text(text))))
    mode = "Report-Only" if args.csp_report_only else "enforced"
    print(
        f"_headers: CSP {mode}; "
        + (f"missing: {', '.join(missing)}" if missing else "all sources set")
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
