"""Adds the Cloudflare Web Analytics beacon to the STATIC pages of the built
site (A10.2a): every `*.html` in the site root except the Flutter app page
`app.html`. The game app is never measured here (its addresses carry ids; game
statistics come from our own database, A10.2b).

    CF_ANALYTICS_TOKEN=<32 hex> python tools/inject_analytics.py <site-dir>

The token comes from the environment (never printed). Without a token nothing
is changed. Running it twice changes nothing the second time. Standard library
only. Exit code 1 for a malformed token.
"""

from __future__ import annotations

import json
import os
import re
import sys
from pathlib import Path

BEACON_URL = "https://static.cloudflareinsights.com/beacon.min.js"
TOKEN = re.compile(r"^[0-9a-f]{32}$")


def beacon_tag(token: str) -> str:
    data = json.dumps({"token": token}, separators=(",", ":"))
    return f"<script defer src=\"{BEACON_URL}\" data-cf-beacon='{data}'></script>\n"


def inject(site: Path, token: str) -> int:
    """Returns the number of pages changed."""
    if not TOKEN.match(token):
        raise ValueError("the analytics token must be 32 lowercase hex characters")
    changed = 0
    for path in sorted(site.glob("*.html")):
        if path.name == "app.html":
            continue
        text = path.read_text(encoding="utf-8")
        if "beacon.min.js" in text or "</body>" not in text:
            continue
        path.write_text(
            text.replace("</body>", beacon_tag(token) + "</body>", 1),
            encoding="utf-8",
        )
        changed += 1
    return changed


def main(argv: list[str] | None = None) -> int:
    args = sys.argv[1:] if argv is None else argv
    if len(args) != 1:
        print("usage: inject_analytics.py <site-dir>", file=sys.stderr)
        return 2
    token = os.environ.get("CF_ANALYTICS_TOKEN", "").strip()
    if not token:
        print("inject_analytics: no token, nothing added")
        return 0
    try:
        n = inject(Path(args[0]), token)
    except ValueError as e:
        print(f"inject_analytics: {e}", file=sys.stderr)
        return 1
    print(f"inject_analytics: beacon added to {n} static page(s)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
