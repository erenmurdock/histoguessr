"""Checks the live (production / closed beta) build configuration (A10.3a):
the `--dart-define-from-file` JSON that `tools/build_site.ps1 -Beta` and
`-Production` build with (normally `app/config/prod.local.json`, git-ignored).

    python tools/check_prod_config.py <file> [--domain pastpin.app]
                                      [--dev-config app/config/dev.local.json]

The output names only KEYS and RULES, never a value (the file holds public
keys, but the same habit keeps a pasted secret out of terminals and logs).
Exit code 1 when there is an error. Standard library only.

Rules (ERROR unless marked):
* the file is a JSON object of strings with exactly the keys of
  `app/config/prod.example.json` (a missing key is an error, an extra one a
  WARNING);
* every address is https, without user info (except the Sentry DSN's public
  key), query or fragment;
* APP_PUBLIC_URL is exactly `https://<domain>`;
* SUPABASE_URL is `https://<ref>.supabase.co` and not the dev project (the dev
  file is compared when present; WARNING when it is missing);
* SUPABASE_PUBLISHABLE_KEY is set, not a secret key (`sb_secret_`), not a
  service_role JWT, and not the dev key; no value anywhere contains
  `sb_secret_` or `service_role`;
* R2_PUBLIC_BASE_URL is a subdomain of <domain>: never `*.r2.dev` (dev only)
  and not the dev host;
* MAP_STYLE_URL is set;
* TURNSTILE_SITE_KEY is set, not a Cloudflare test key and not secret-like
  (the app's rule: 32+ characters);
* SENTRY_DSN: empty is a WARNING (no error reports); otherwise the app's DSN
  shape `https://<public key>@<host>/<project id>`;
* SENTRY_ENVIRONMENT other than `prod` is a WARNING;
* the file is not tracked by git (and a WARNING when git does not ignore it).
"""

from __future__ import annotations

import argparse
import base64
import binascii
import json
import re
import subprocess
import sys
from dataclasses import dataclass, field
from pathlib import Path
from urllib.parse import urlsplit

ROOT = Path(__file__).resolve().parents[1]
EXAMPLE = ROOT / "app" / "config" / "prod.example.json"
DEV_CONFIG = ROOT / "app" / "config" / "dev.local.json"
DOMAIN = "pastpin.app"

URL_KEYS = (
    "SUPABASE_URL",
    "R2_PUBLIC_BASE_URL",
    "MAP_STYLE_URL",
    "APP_PUBLIC_URL",
    "SENTRY_DSN",
)
SUPABASE_HOST = re.compile(r"^([a-z0-9]{20})\.supabase\.co$")
# Cloudflare's documented always-pass / always-fail / interactive SITE keys.
TURNSTILE_TEST_KEY = re.compile(r"^[123]x0{20}[A-F]{2}$")
TURNSTILE_SECRET_MIN_LENGTH = 32  # lib/core/captcha/captcha_config.dart
FORBIDDEN = ("sb_secret_", "service_role")


@dataclass
class Report:
    errors: list[str] = field(default_factory=list)
    warnings: list[str] = field(default_factory=list)

    def error(self, key: str, rule: str) -> None:
        self.errors.append(f"{key}: {rule}" if key else rule)

    def warning(self, key: str, rule: str) -> None:
        self.warnings.append(f"{key}: {rule}" if key else rule)

    @property
    def ok(self) -> bool:
        return not self.errors


def _host(value: str) -> str:
    try:
        return (urlsplit(value).hostname or "").lower()
    except ValueError:
        return ""


def _jwt_role(value: str) -> str | None:
    """The `role` claim of a JWT-shaped key (legacy anon / service_role keys);
    None when the value is not a JWT."""
    parts = value.split(".")
    if len(parts) != 3:
        return None
    payload = parts[1] + "=" * (-len(parts[1]) % 4)
    try:
        claims = json.loads(base64.urlsafe_b64decode(payload))
    except (binascii.Error, ValueError):
        return None
    role = claims.get("role") if isinstance(claims, dict) else None
    return role if isinstance(role, str) else None


def _check_url(r: Report, key: str, value: str, *, user_info: bool = False) -> bool:
    """Shared address rules; True when the value is a usable https URL."""
    try:
        parts = urlsplit(value)
        host = parts.hostname
        parts.port  # noqa: B018 - raises on a bad port
    except ValueError:
        r.error(key, "not a valid URL")
        return False
    good = True
    if parts.scheme != "https":
        r.error(key, "must be an https:// address")
        good = False
    if not host:
        r.error(key, "has no host")
        good = False
    if (parts.username is not None or parts.password is not None) and not user_info:
        r.error(key, "must not carry user info (user:password@)")
        good = False
    if parts.query or parts.fragment or "?" in value or "#" in value:
        r.error(key, "must not carry a query or fragment")
        good = False
    if any(ch.isspace() for ch in value):
        r.error(key, "contains whitespace")
        good = False
    return good


def check_config(
    values: object,
    *,
    expected_keys: set[str],
    domain: str = DOMAIN,
    dev: dict | None = None,
) -> Report:
    """Pure rules over the parsed file (see the module docstring). `dev` is
    the parsed dev file, or None when there is none."""
    r = Report()
    if not isinstance(values, dict):
        r.error("", "the file must hold a JSON object")
        return r
    domain = domain.lower().strip(".")

    for key in sorted(expected_keys - values.keys()):
        r.error(key, "missing (copy the key list from prod.example.json)")
    for key in sorted(values.keys() - expected_keys):
        r.warning(key, "not in prod.example.json (unused by the app?)")
    v: dict[str, str] = {}
    for key, value in values.items():
        if not isinstance(value, str):
            r.error(key, "must be a string")
            continue
        v[key] = value.strip()
        if value != value.strip():
            r.warning(key, "has leading or trailing whitespace")
        low = value.lower()
        for word in FORBIDDEN:
            if word in low:
                r.error(key, f"contains '{word}': a server secret must never reach the app")

    if dev is None:
        r.warning("", "no dev config to compare with (cannot rule out the dev project)")
        dev = {}
    dev_str = {k: x.strip() for k, x in dev.items() if isinstance(x, str)}

    def required(key: str) -> str | None:
        value = v.get(key)
        if key in values and not value:
            r.error(key, "is empty")
        return value or None

    # Addresses.
    for key in URL_KEYS:
        value = v.get(key)
        if value:
            _check_url(r, key, value, user_info=key == "SENTRY_DSN")

    app_url = required("APP_PUBLIC_URL")
    if app_url and app_url != f"https://{domain}":
        r.error("APP_PUBLIC_URL", f"must be exactly https://{domain} (no path, no trailing slash)")

    supabase = required("SUPABASE_URL")
    if supabase:
        match = SUPABASE_HOST.match(_host(supabase))
        if not match or urlsplit(supabase).path not in ("", "/"):
            r.error("SUPABASE_URL", "must be https://<project ref>.supabase.co")
        dev_supabase = dev_str.get("SUPABASE_URL")
        if dev_supabase and _host(dev_supabase) == _host(supabase):
            r.error("SUPABASE_URL", "points at the DEV project")

    key = required("SUPABASE_PUBLISHABLE_KEY")
    if key:
        if key.startswith("sb_secret_"):
            r.error("SUPABASE_PUBLISHABLE_KEY", "is a SECRET key (sb_secret_); use the publishable key")
        elif key.startswith("sb_publishable_"):
            pass
        elif _jwt_role(key) is not None:
            if _jwt_role(key) != "anon":
                r.error("SUPABASE_PUBLISHABLE_KEY", "is a JWT whose role is not 'anon'")
        else:
            r.warning("SUPABASE_PUBLISHABLE_KEY", "is neither sb_publishable_... nor an anon JWT")
        if dev_str.get("SUPABASE_PUBLISHABLE_KEY") == key:
            r.error("SUPABASE_PUBLISHABLE_KEY", "is the DEV project's key")

    r2 = required("R2_PUBLIC_BASE_URL")
    if r2:
        host = _host(r2)
        if host.endswith(".r2.dev"):
            r.error("R2_PUBLIC_BASE_URL", "is an r2.dev address (dev only; use the custom domain)")
        elif not host.endswith(f".{domain}"):
            r.error("R2_PUBLIC_BASE_URL", f"must be a subdomain of {domain} (e.g. img.{domain})")
        dev_r2 = dev_str.get("R2_PUBLIC_BASE_URL")
        if dev_r2 and _host(dev_r2) == host:
            r.error("R2_PUBLIC_BASE_URL", "is the DEV bucket's address")

    required("MAP_STYLE_URL")

    turnstile = required("TURNSTILE_SITE_KEY")
    if turnstile:
        if TURNSTILE_TEST_KEY.match(turnstile):
            r.error("TURNSTILE_SITE_KEY", "is a Cloudflare TEST key (use the live widget's site key)")
        elif len(turnstile) >= TURNSTILE_SECRET_MIN_LENGTH:
            r.error("TURNSTILE_SITE_KEY", "looks like the SECRET key (32+ characters); use the site key")

    dsn = v.get("SENTRY_DSN")
    if "SENTRY_DSN" in v and not dsn:
        r.warning("SENTRY_DSN", "is empty: no error reports from the live site")
    elif dsn:
        parts = urlsplit(dsn) if _host(dsn) else None
        segments = [s for s in parts.path.split("/")] if parts else []
        if not (
            parts
            and parts.scheme == "https"
            and parts.username
            and parts.password is None
            and segments
            and segments[-1]
        ):
            r.error("SENTRY_DSN", "is not a DSN (https://<public key>@<host>/<project id>)")

    env = v.get("SENTRY_ENVIRONMENT")
    if "SENTRY_ENVIRONMENT" in v and env != "prod":
        r.warning("SENTRY_ENVIRONMENT", "is not 'prod' (empty means 'prod' in a release build)")
    return r


def git_state(path: Path) -> tuple[bool | None, bool | None]:
    """(tracked, ignored) for [path]; None when git cannot tell."""
    def run(*args: str) -> int | None:
        try:
            return subprocess.run(
                ["git", "-C", str(path.parent), *args],
                capture_output=True,
                timeout=30,
            ).returncode
        except (OSError, subprocess.SubprocessError):
            return None

    if not path.parent.is_dir() or run("rev-parse", "--is-inside-work-tree") != 0:
        return None, None
    tracked = run("ls-files", "--error-unmatch", "--", path.name)
    ignored = run("check-ignore", "-q", "--", path.name)
    return (
        None if tracked is None else tracked == 0,
        None if ignored is None else ignored == 0,
    )


def _load(path: Path, r: Report, what: str) -> object | None:
    try:
        text = path.read_text(encoding="utf-8-sig")
    except OSError:
        r.error("", f"{what} cannot be read")
        return None
    try:
        return json.loads(text)
    except json.JSONDecodeError as e:
        # Only the position: the message never quotes the file.
        r.error("", f"{what} is not valid JSON (line {e.lineno}, column {e.colno})")
        return None


def run_checks(path: Path, *, domain: str, dev_config: Path) -> Report:
    pre = Report()
    example = _load(EXAMPLE, pre, "prod.example.json")
    if not path.exists():
        pre.error("", "the config file does not exist")
        return pre
    values = _load(path, pre, "the config file")
    if pre.ok and not isinstance(example, dict):
        pre.error("", "prod.example.json must hold a JSON object")
    if not pre.ok:
        return pre

    dev: dict | None = None
    if dev_config.exists():
        # A broken dev file only weakens the comparison.
        loaded = _load(dev_config, Report(), "the dev config")
        dev = loaded if isinstance(loaded, dict) else None
        if dev is None:
            pre.warning("", "the dev config cannot be parsed (not compared)")

    report = check_config(values, expected_keys=set(example), domain=domain, dev=dev)
    report.errors[:0] = pre.errors
    report.warnings[:0] = pre.warnings
    if path.resolve() == EXAMPLE.resolve():
        report.error("", "this is the template; copy it to prod.local.json and fill that")
    tracked, ignored = git_state(path.resolve())
    if tracked:
        report.error("", "the file is tracked by git; remove it from the index (git rm --cached)")
    elif ignored is False:
        report.warning("", "git does not ignore the file (add it to .gitignore)")
    return report


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("file", type=Path)
    ap.add_argument("--domain", default=DOMAIN)
    ap.add_argument("--dev-config", type=Path, default=DEV_CONFIG)
    args = ap.parse_args(argv)
    report = run_checks(args.file, domain=args.domain, dev_config=args.dev_config)
    for w in report.warnings:
        print(f"WARNING  {w}")
    for e in report.errors:
        print(f"ERROR    {e}")
    print(f"{len(report.errors)} error(s), {len(report.warnings)} warning(s) (live config)")
    return 0 if report.ok else 1


if __name__ == "__main__":
    sys.exit(main())
