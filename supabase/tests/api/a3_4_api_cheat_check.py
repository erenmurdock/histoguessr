#!/usr/bin/env python3
"""A3.4 - API cheat check: tries what a cheater would try through Supabase's HTTP API
(Auth + PostgREST) using only the publishable/anon key and anonymous users.

Run against the DEV project only, after supabase/dev_seed/a3_4_dev_seed.sql:

    $env:SUPABASE_URL = 'https://<ref>.supabase.co'
    $env:SUPABASE_PUBLISHABLE_KEY = '<publishable key>'
    python supabase\\tests\\api\\a3_4_api_cheat_check.py

Section l) (room mode) needs the A13.1-A13.3 migrations and plays one whole room game
with two guests (about 1 minute).

Only the Python standard library is used. The key is read from the environment, never
written to disk and never printed (at most its first 6 characters). A secret /
service_role key is refused immediately.

Output: one PASS/FAIL line per check, then "N passed, M failed" (exit code 1 on any
failure, 2 on a setup problem). The ids of the created anonymous users, games and
rounds are listed at the end for cleanup.
"""
import base64
import datetime
import json
import os
import re
import sys
import time
import urllib.error
import urllib.request
import uuid

try:
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
except Exception:  # pragma: no cover - old Python / odd stdout
    pass

# ---------------------------------------------------------------------------
# Constants that must stay in sync with supabase/dev_seed/a3_4_dev_seed.sql
# ---------------------------------------------------------------------------
SECRET_MARKER = "API_SECRET"          # every secret text value of the seed starts with this
HINT_MARKER = "API_HINT"              # hint texts: legitimate only after reveal_hint
SECRET_YEAR_BAND = (1873, 1949)       # all seed answer years lie in this band
SEED_ERA = "nineteenth_century"       # seed images 1-6 (>= 5 images)

SECRET_KEYS = {
    "year_min", "year_max", "lat", "lng", "acceptance_radius_km", "answer",
    "location_label_tr", "location_label_en", "result_title_tr", "result_title_en",
    "source_url", "author", "license", "ai_model", "ai_prompt", "ai_generated_on",
    "internal_title",
}

GAME_RPCS = {
    "count_free_game_images": {},
    "create_free_game": {},
    "start_round": {"p_game_id": "00000000-0000-4000-8000-000000000001"},
    "reveal_hint": {"p_round_id": "00000000-0000-4000-8000-000000000002"},
    "submit_guess": {"p_round_id": "00000000-0000-4000-8000-000000000003",
                     "p_year": 1900, "p_lat": 41.0, "p_lng": 29.0},
    "start_daily_game": {},
    "get_daily_status": {},
}
HIDDEN_TABLES = ["images", "image_answers", "image_hints", "daily_challenges",
                 "daily_challenge_images"]
PRIVATE_FUNCS = ["score_round", "score_round_with_scale", "haversine_km", "pick_image",
                 "build_daily_challenge", "free_filter_images", "answer_view",
                 "round_view", "game_view", "hint_view", "raise_error", "require_uid"]

STORAGE_KEY_RE = re.compile(r"^[0-9a-f]{32}\.(webp|jpg|jpeg|png|avif)$")

passed = 0
failed = 0
BASE = ""
KEY = ""


def check(name, ok, detail=""):
    global passed, failed
    if ok:
        passed += 1
        print(f"PASS  {name}")
    else:
        failed += 1
        extra = f"  [{str(detail)[:300]}]" if detail != "" else ""
        print(f"FAIL  {name}{extra}")
    return ok


def section(title):
    print(f"\n== {title}")


# ---------------------------------------------------------------------------
# HTTP
# ---------------------------------------------------------------------------
class Resp:
    def __init__(self, status, raw):
        self.status = status
        self.raw = raw or ""
        try:
            self.json = json.loads(self.raw) if self.raw else None
        except ValueError:
            self.json = None

    @property
    def code(self):
        return self.json.get("code") if isinstance(self.json, dict) else None

    @property
    def message(self):
        return self.json.get("message") if isinstance(self.json, dict) else None

    @property
    def ok(self):
        return 200 <= self.status < 300

    def brief(self):
        return f"{self.status} {self.raw[:200]}"


def http(method, path, token=None, body=None, headers=None, use_key=True):
    h = {"Content-Type": "application/json", "Accept": "application/json"}
    if use_key:
        h["apikey"] = KEY
    if token:
        h["Authorization"] = "Bearer " + token
    if headers:
        h.update(headers)
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(BASE + path, data=data, method=method, headers=h)
    try:
        with urllib.request.urlopen(req, timeout=40) as r:
            return Resp(r.status, r.read().decode("utf-8", "replace"))
    except urllib.error.HTTPError as e:
        return Resp(e.code, e.read().decode("utf-8", "replace"))
    except urllib.error.URLError as e:
        raise SystemExit(f"Network error: {e.reason}")


def rpc(name, args=None, token=None, use_key=True, headers=None):
    return http("POST", "/rest/v1/rpc/" + name, token=token, body=args or {},
                headers=headers, use_key=use_key)


def rest_get(table, query="", token=None, use_key=True, headers=None):
    return http("GET", f"/rest/v1/{table}{query}", token=token, headers=headers,
                use_key=use_key)


def is_err(r, code, message=None):
    return r.status >= 400 and r.code == code and (message is None or r.message == message)


def parse_ts(s):
    s = s.replace("Z", "+00:00")
    m = re.match(r"^(.*?T[\d:]+)(\.\d+)?(.*)$", s)
    if m:
        frac = (m.group(2) or ".0")[1:].ljust(6, "0")[:6]
        s = f"{m.group(1)}.{frac}{m.group(3)}"
    return datetime.datetime.fromisoformat(s)


# ---------------------------------------------------------------------------
# Leak scanner
# ---------------------------------------------------------------------------
def leaks(obj, raw, allow_hint=False, band=True):
    """Everything that must NOT appear in a response sent before the guess."""
    issues = []

    def walk(o):
        if isinstance(o, dict):
            for k, v in o.items():
                if k in SECRET_KEYS:
                    issues.append(f"secret key '{k}'")
                walk(v)
        elif isinstance(o, list):
            for v in o:
                walk(v)
        elif isinstance(o, bool):
            pass
        elif isinstance(o, float):
            issues.append(f"float value {o} (coordinates?)")
        elif isinstance(o, int) and band and SECRET_YEAR_BAND[0] <= o <= SECRET_YEAR_BAND[1]:
            issues.append(f"int {o} inside the secret year band")

    walk(obj)
    if SECRET_MARKER in raw:
        issues.append("secret marker API_SECRET in response")
    if not allow_hint and HINT_MARKER in raw:
        issues.append("hint text before reveal_hint")
    return issues


def no_leak(name, r, allow_hint=False, band=True, obj=None):
    ok = r.ok and r.json is not None
    iss = leaks(obj if obj is not None else r.json, r.raw, allow_hint, band) if ok else []
    return check(name, ok and not iss, r.brief() if not ok else "; ".join(iss))


def keys_eq(obj, expected):
    return isinstance(obj, dict) and set(obj.keys()) == set(expected)


def err_body_sig(r):
    j = r.json if isinstance(r.json, dict) else {}
    return (r.status, j.get("code"), j.get("message"), j.get("details"), j.get("hint"))


# ---------------------------------------------------------------------------
# Setup
# ---------------------------------------------------------------------------
def load_key():
    global BASE, KEY
    url = os.environ.get("SUPABASE_URL", "").strip().rstrip("/")
    key = os.environ.get("SUPABASE_PUBLISHABLE_KEY", "").strip()
    if not url or not key:
        raise SystemExit("Set SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY (see supabase/tests/README.md).")
    if not url.startswith("https://"):
        raise SystemExit("SUPABASE_URL must start with https://")
    if key.startswith("sb_secret_"):
        raise SystemExit("REFUSED: this looks like a secret key (sb_secret_...). Use the publishable/anon key.")
    if key.count(".") == 2:
        try:
            seg = key.split(".")[1]
            payload = json.loads(base64.urlsafe_b64decode(seg + "=" * (-len(seg) % 4)))
            if payload.get("role") == "service_role":
                raise SystemExit("REFUSED: this JWT has role=service_role. Use the anon/publishable key.")
        except SystemExit:
            raise
        except Exception:
            pass
    BASE, KEY = url, key
    print(f"Target: {BASE}  (key {KEY[:6]}...)")


def signup_anon(label):
    r = http("POST", "/auth/v1/signup", body={})
    if not r.ok or not isinstance(r.json, dict) or "access_token" not in r.json:
        hint = ""
        if r.json and "anonymous" in json.dumps(r.json).lower():
            hint = " Enable Authentication > Sign In / Providers > Anonymous sign-ins."
        raise SystemExit(f"Anonymous sign-in failed for {label}: {r.status} {r.raw[:200]}.{hint}")
    return {"label": label, "token": r.json["access_token"], "id": r.json["user"]["id"],
            "is_anonymous": r.json["user"].get("is_anonymous"), "games": [], "rounds": []}


# ---------------------------------------------------------------------------
# Sections
# ---------------------------------------------------------------------------
def sec_a_profile(A, B):
    section("a) profile row created at signup")
    check("a1 two distinct anonymous users", A["id"] != B["id"] and A["is_anonymous"] and B["is_anonymous"])
    r = rest_get("profiles", "?select=*", A["token"])
    ok = r.ok and isinstance(r.json, list) and len(r.json) == 1 and r.json[0].get("user_id") == A["id"]
    check("a2 A sees exactly their own auto-created profile", ok, r.brief())
    r = rest_get("profiles", "?select=*", B["token"])
    ok = r.ok and isinstance(r.json, list) and len(r.json) == 1 and r.json[0].get("user_id") == B["id"]
    check("a3 B sees exactly their own auto-created profile", ok, r.brief())


def sec_b_tables(A, B):
    section("b) hidden tables, no client writes, no foreign rows")
    for t in HIDDEN_TABLES:
        r = rest_get(t, "?select=*&limit=1", A["token"])
        check(f"b1 A cannot read {t}", r.status >= 400 and r.code in ("42501", "PGRST205"), r.brief())
        r = rest_get(t, "?select=*&limit=1")
        check(f"b2 key-only (anon) cannot read {t}", r.status >= 400 and r.code in ("42501", "PGRST205"), r.brief())
    fake_id = str(uuid.uuid4())
    # Only columns that really exist (otherwise PostgREST answers PGRST204 before the privilege check).
    inserts = {
        "games": {"user_id": A["id"], "mode": "free"},
        "rounds": {"game_id": fake_id, "round_number": 1, "image_id": fake_id},
        "guesses": {"round_id": fake_id, "hints_used": 0, "year_score": 5000, "location_score": 5000},
        "game_era_filters": {"game_id": fake_id, "era_id": "ancient"},
        "profiles": {"user_id": A["id"]},
        "user_roles": {"user_id": A["id"], "role": "admin"},
    }
    for t, body in inserts.items():
        r = http("POST", f"/rest/v1/{t}", A["token"], body=body)
        check(f"b3 A cannot INSERT into {t}", is_err(r, "42501"), r.brief())
    updates = {
        "games": ("id=not.is.null", {"total_score": 50000}),
        "rounds": ("id=not.is.null", {"hints_revealed": 0}),
        "guesses": ("round_id=not.is.null", {"year_score": 5000}),
        "game_era_filters": ("game_id=not.is.null", {"era_id": "ancient"}),
        "user_roles": ("user_id=not.is.null", {"role": "admin"}),
    }
    for t, (flt, body) in updates.items():
        r = http("PATCH", f"/rest/v1/{t}?{flt}", A["token"], body=body)
        check(f"b4 A cannot UPDATE {t}", is_err(r, "42501"), r.brief())
        r = http("DELETE", f"/rest/v1/{t}?{flt}", A["token"])
        check(f"b5 A cannot DELETE from {t}", is_err(r, "42501"), r.brief())
    r = http("PATCH", f"/rest/v1/profiles?user_id=eq.{A['id']}", A["token"], body={"display_name": "Hacker"},
             headers={"Prefer": "return=representation"})
    # A11.0a: nobody writes display_name directly any more (set_profile only).
    check("b6 guest cannot set display_name directly", r.status >= 400 and r.code == "42501", r.brief())
    r = http("PATCH", f"/rest/v1/profiles?user_id=eq.{A['id']}", A["token"], body={"user_id": B["id"]})
    check("b7 user_id column is not updatable", is_err(r, "42501"), r.brief())
    r = http("PATCH", f"/rest/v1/profiles?user_id=eq.{B['id']}", A["token"], body={"locale": "tr"},
             headers={"Prefer": "return=representation"})
    check("b8 A cannot update B's profile (0 rows)", r.ok and r.json == [], r.brief())
    r = rest_get("profiles", f"?select=*&user_id=eq.{B['id']}", A["token"])
    check("b9 A cannot see B's profile", r.ok and r.json == [], r.brief())
    r = rest_get("user_roles", "?select=*", A["token"])
    check("b10 A has no roles (own rows only)", r.ok and r.json == [], r.brief())
    for t in ("games", "rounds", "guesses", "game_era_filters"):
        r = rest_get(t, "?select=*", B["token"])
        check(f"b11 B (no games yet) sees no {t}", r.ok and r.json == [], r.brief())


def sec_c_rpc_access(A):
    section("c) RPC access without session, private schema")
    for name, args in GAME_RPCS.items():
        r = rpc(name, args, use_key=False)
        check(f"c1 {name}: no key, no user -> rejected", r.status in (401, 403), r.brief())
        r = rpc(name, args, token="not.a.jwt")
        check(f"c2 {name}: invalid bearer -> rejected", r.status in (401, 403), r.brief())
        r = rpc(name, args)
        check(f"c3 {name}: key only (anon role) -> 42501", r.status in (401, 403) and r.code == "42501", r.brief())
    for fn in PRIVATE_FUNCS:
        r = rpc(fn, {}, token=A["token"], headers={"Content-Profile": "private"})
        check(f"c4 private.{fn} not callable via API", r.status >= 400 and r.code in ("PGRST106", "PGRST202", "42501"), r.brief())
        r = rpc(fn, {}, token=A["token"])
        check(f"c5 {fn} does not exist in public", r.status >= 400 and r.code in ("PGRST202", "42501"), r.brief())
    r = rest_get("images", "?select=*", A["token"], headers={"Accept-Profile": "private"})
    check("c6 private schema tables not readable", r.status >= 400 and r.code in ("PGRST106", "PGRST205", "42501"), r.brief())


NICKNAME_PRIVATE_FUNCS = ["nickname_rule_problem", "nickname_block_kind", "nickname_filter_key",
                          "guest_nickname", "backfill_guest_nicknames", "profile_identity_view"]
NICKNAME_PRIVATE_TABLES = ["nickname_blocklist", "nickname_changes", "nickname_check_counters"]
GUEST_NAME_RE = re.compile(r"^Kâşif[0-9]{4}$")


def sec_k_nickname(A):
    """A11.0a: a guest has an automatic name + avatar and cannot use the nickname RPCs."""
    section("k) nickname and avatar (A11.0a)")
    r = rest_get("profiles", "?select=display_name,avatar_id,nickname_set_at", A["token"])
    row = (r.json or [{}])[0] if r.ok and isinstance(r.json, list) else {}
    ok = bool(GUEST_NAME_RE.match(row.get("display_name") or "")) and row.get("avatar_id") in range(1, 13) \
        and row.get("nickname_set_at") is None
    check("k1 guest has an automatic Kâşif name, avatar 1-12, no setup time", ok, r.brief())
    for name, args in (("set_profile", {"p_display_name": "Kalici Olmak", "p_avatar_id": 3}),
                       ("check_nickname", {"p_name": "Kalici Olmak"})):
        r = rpc(name, args, A["token"])
        check(f"k2 guest: {name} -> 55000 not_permanent", is_err(r, "55000", "not_permanent"), r.brief())
        iss = leaks(r.json, r.raw, False, True)
        check(f"k3 {name} refusal leaks nothing", not iss and not (r.json or {}).get("details")
              and not (r.json or {}).get("hint"), "; ".join(iss))
        r = rpc(name, args, use_key=False)
        check(f"k4 {name}: no key, no user -> rejected", r.status in (401, 403), r.brief())
        r = rpc(name, args)
        check(f"k5 {name}: key only (anon role) -> 42501", r.status in (401, 403) and r.code == "42501", r.brief())
    for col, val in (("avatar_id", 5), ("nickname_key", "x"), ("nickname_set_at", "2026-01-01T00:00:00Z")):
        r = http("PATCH", f"/rest/v1/profiles?user_id=eq.{A['id']}", A["token"], body={col: val})
        check(f"k6 guest cannot write profiles.{col}", is_err(r, "42501"), r.brief())
    r = http("PATCH", f"/rest/v1/profiles?user_id=eq.{A['id']}", A["token"], body={"locale": "tr"},
             headers={"Prefer": "return=representation"})
    check("k7 guest still updates its own locale (named guest, A11.0a policy)", r.ok and isinstance(r.json, list)
          and len(r.json) == 1, r.brief())
    for fn in NICKNAME_PRIVATE_FUNCS:
        r = rpc(fn, {}, token=A["token"], headers={"Content-Profile": "private"})
        check(f"k8 private.{fn} not callable via API", r.status >= 400 and r.code in ("PGRST106", "PGRST202", "42501"), r.brief())
    for t in NICKNAME_PRIVATE_TABLES:
        r = rest_get(t, "?select=*", A["token"], headers={"Accept-Profile": "private"})
        check(f"k9 private.{t} not readable", r.status >= 400 and r.code in ("PGRST106", "PGRST205", "42501"), r.brief())


ADMIN_PRIVATE_FUNCS = ["require_admin", "is_admin", "mfa_enrolled", "session_aal", "write_admin_audit"]


def sec_i_admin(A):
    """A8.1: admin RPCs give nothing to a non-admin session (here: a guest)."""
    section("i) admin RPCs (A8.1)")
    r = rpc("get_admin_status", {}, A["token"])
    ok = r.ok and isinstance(r.json, dict) and keys_eq(r.json, {"is_admin", "mfa_enrolled", "aal"})         and r.json.get("is_admin") is False and r.json.get("mfa_enrolled") is False
    check("i1 guest: get_admin_status -> is_admin false, mfa_enrolled false, only 3 keys", ok, r.brief())
    no_leak("i2 get_admin_status leaks nothing", r)
    for label, args in (("defaults", {}), ("bad args", {"p_limit": -1, "p_offset": -1}),
                        ("max page", {"p_limit": 200, "p_offset": 0})):
        r = rpc("admin_list_images", args, A["token"])
        check(f"i3 guest: admin_list_images ({label}) -> 42501 admin_required",
              is_err(r, "42501", "admin_required"), r.brief())
        iss = leaks(r.json, r.raw, False, True)
        check(f"i4 admin_list_images ({label}) refusal leaks nothing",
              not iss and not (r.json or {}).get("details") and not (r.json or {}).get("hint"), "; ".join(iss))
    for name in ("get_admin_status", "admin_list_images"):
        r = rpc(name, {}, use_key=False)
        check(f"i5 {name}: no key, no user -> rejected", r.status in (401, 403), r.brief())
        r = rpc(name, {})
        check(f"i6 {name}: key only (anon role) -> 42501", r.status in (401, 403) and r.code == "42501", r.brief())
    for fn in ADMIN_PRIVATE_FUNCS:
        r = rpc(fn, {}, token=A["token"], headers={"Content-Profile": "private"})
        check(f"i7 private.{fn} not callable via API", r.status >= 400 and r.code in ("PGRST106", "PGRST202", "42501"), r.brief())
    r = rest_get("admin_audit", "?select=*", A["token"], headers={"Accept-Profile": "private"})
    check("i8 private.admin_audit not readable", r.status >= 400 and r.code in ("PGRST106", "PGRST205", "42501"), r.brief())
    r = rpc("grant_admin", {"p_user_id": A["id"]}, A["token"])
    check("i9 no role-granting RPC exists", r.status >= 400 and r.code in ("PGRST202", "42501"), r.brief())


def sec_g_openapi(A):
    section("g) OpenAPI document")
    for label, tok in (("key only", None), ("A's token", A["token"])):
        r = http("GET", "/rest/v1/", tok)
        if r.status >= 400 or not isinstance(r.json, dict):
            check(f"g1 OpenAPI ({label}) not served to client keys (even better)", r.status in (401, 403, 404), r.brief())
            continue
        paths = list((r.json.get("paths") or {}).keys())
        defs = list((r.json.get("definitions") or {}).keys())
        bad = [p for p in paths if p.strip("/").split("/")[0] in HIDDEN_TABLES]
        check(f"g2 OpenAPI ({label}) lists no hidden table paths", not bad, bad)
        bad = [d for d in defs if d in HIDDEN_TABLES]
        check(f"g3 OpenAPI ({label}) lists no hidden table definitions", not bad, bad)
        bad = [p for p in paths if "private" in p.lower() or p.replace("/rpc/", "") in PRIVATE_FUNCS]
        check(f"g4 OpenAPI ({label}) lists no private schema / private functions", not bad, bad)
        bad = [p for p in paths if SECRET_MARKER in p]
        check(f"g5 OpenAPI ({label}) has no secret markers in paths", not bad, bad)
        rpcs = sorted(p for p in paths if p.startswith("/rpc/"))
        print(f"INFO  OpenAPI ({label}) rpc paths: {rpcs}")


GAME_KEYS = {"game_id", "status", "total_score", "rounds_played", "round_count"}
ROUND_KEYS = {"round_id", "round_number", "started_at", "deadline_at", "server_now", "resumed",
              "hints_revealed", "hints_available", "hints", "image"}
IMAGE_KEYS = {"storage_key", "kind", "width", "height"}
HINT_KEYS = {"position", "title_tr", "title_en", "body_tr", "body_en"}
SCORE_KEYS = {"year_score", "location_score", "hint_penalty", "round_score", "year_error",
              "distance_km", "distance_scale_km"}
ANSWER_KEYS = {"year_min", "year_max", "lat", "lng", "acceptance_radius_km", "location_label_tr",
               "location_label_en", "result_title_tr", "result_title_en", "source_url", "author",
               "license", "ai_model", "ai_generated_on"}
GUESS_RESULT_KEYS = {"round_id", "round_number", "timed_out", "guess", "score", "answer", "game"}


def start_round(user, game_id, name, allow_hint=False):
    r = rpc("start_round", {"p_game_id": game_id}, user["token"])
    if r.ok and isinstance(r.json, dict) and isinstance(r.json.get("round"), dict):
        rd = r.json["round"]
        user["rounds"].append(rd.get("round_id"))
        allow = allow_hint or rd.get("hints_revealed", 0) > 0
        # The running game total is a legitimate number that may fall into the year band.
        scan = json.loads(r.raw)
        scan["game"]["total_score"] = 0
        no_leak(f"{name}: no answer / secret in start_round response", r, allow_hint=allow, obj=scan)
        check(f"{name}: start_round keys exact",
              keys_eq(r.json, {"game", "round"}) and keys_eq(r.json["game"], GAME_KEYS) and keys_eq(rd, ROUND_KEYS)
              and keys_eq(rd["image"], IMAGE_KEYS), r.brief())
        check(f"{name}: storage_key is anonymous hex",
              bool(STORAGE_KEY_RE.match(str(rd["image"].get("storage_key")))), rd["image"].get("storage_key"))
    else:
        check(f"{name}: start_round succeeded", False, r.brief())
    return r


def check_guess_result(name, r, expect_hints, scale=1500):
    ok = r.ok and isinstance(r.json, dict)
    if not check(f"{name}: submit_guess succeeded", ok, r.brief()):
        return None
    j = r.json
    check(f"{name}: result keys", set(j.keys()) >= GUESS_RESULT_KEYS and keys_eq(j["score"], SCORE_KEYS),
          sorted(j.keys()))
    s = j["score"]
    expected = max(0, s["year_score"] + s["location_score"] - 500 * expect_hints)
    check(f"{name}: round_score = max(0, year + location - 500*hints)", s["round_score"] == expected and s["hint_penalty"] == 500 * expect_hints, s)
    check(f"{name}: score components in range",
          0 <= s["year_score"] <= 5000 and 0 <= s["location_score"] <= 5000 and 0 <= s["round_score"] <= 10000, s)
    if scale is not None:
        check(f"{name}: world scale D = {scale}", s["distance_scale_km"] == scale, s["distance_scale_km"])
    a = j["answer"]
    check(f"{name}: answer present after guess", isinstance(a, dict) and ANSWER_KEYS <= set(a.keys()), a)
    check(f"{name}: ai_prompt / internal_title never returned",
          "ai_prompt" not in a and "internal_title" not in a
          and "API_SECRET_PROMPT" not in r.raw and "API_SECRET_INTERNAL" not in r.raw)
    return j


def sec_d_free(A, B, state):
    section("d) free game (A), with cheats")
    r = rpc("count_free_game_images", {}, A["token"])
    no_leak("d1 count_free_game_images: no leak", r)
    check("d2 count keys / enough consistent", r.ok and keys_eq(r.json, {"count", "enough"})
          and r.json["enough"] == (r.json["count"] >= 5), r.brief())
    # Today's 5 daily images are excluded from free play, so 12 seeds leave >= 7.
    check("d3 seed visible (count >= 7)", r.ok and r.json.get("count", 0) >= 7, r.brief())
    r = rpc("count_free_game_images", {"p_era_ids": [SEED_ERA]}, A["token"])
    check("d4 era-filtered count consistent with enough", r.ok and keys_eq(r.json, {"count", "enough"})
          and r.json["enough"] == (r.json["count"] >= 5), r.brief())
    check("d5 invalid kind -> invalid_kind", is_err(rpc("count_free_game_images", {"p_kind": "bogus"}, A["token"]), "22023", "invalid_kind"))
    check("d6 invalid region -> invalid_region", is_err(rpc("count_free_game_images", {"p_region_id": "atlantis"}, A["token"]), "22023", "invalid_region"))
    check("d7 invalid era -> invalid_era", is_err(rpc("count_free_game_images", {"p_era_ids": ["nope"]}, A["token"]), "22023", "invalid_era"))
    check("d8 time limit 45 -> invalid_time_limit", is_err(rpc("create_free_game", {"p_round_time_limit_seconds": 45}, A["token"]), "22023", "invalid_time_limit"))

    r = rpc("create_free_game", {}, A["token"])
    no_leak("d9 create_free_game: no leak", r)
    if not check("d10 create_free_game ok", r.ok and isinstance(r.json, dict), r.brief()):
        return
    g = r.json
    A["games"].append(g["game_id"])
    check("d11 create_free_game keys", keys_eq(g, {"game_id", "mode", "status", "round_count", "round_time_limit_seconds",
                                                   "filters", "total_score"}) and keys_eq(g["filters"], {"era_ids", "region_id", "kind"}), sorted(g))
    check("d12 free game starts in_progress with 0 points", g["status"] == "in_progress" and g["total_score"] == 0 and g["round_count"] == 5)
    gid = g["game_id"]
    state["free_game"] = gid

    round_scores = []
    for rn in range(1, 6):
        sr = start_round(A, gid, f"d13 round {rn}")
        if not sr.ok or not sr.json.get("round"):
            return
        rd = sr.json["round"]
        rid = rd["round_id"]
        check(f"d14 round {rn}: number, no hints yet", rd["round_number"] == rn and rd["hints_revealed"] == 0
              and rd["hints"] == [] and rd["resumed"] is False, rd)
        if rn == 1:
            state["free_round1"] = rid
            check("d15 hints_available = 3", rd["hints_available"] == 3, rd["hints_available"])
            sr2 = start_round(A, gid, "d16 repeat start_round")
            check("d17 repeat start_round resumes the same round",
                  sr2.ok and sr2.json["round"]["round_id"] == rid and sr2.json["round"]["resumed"] is True, sr2.brief())
            rr = rest_get("rounds", f"?select=*&id=eq.{rid}", A["token"])
            no_leak("d18 REST rounds row before guess: no leak", rr)
            check("d19 REST rounds row is A's open round", rr.ok and len(rr.json) == 1 and rr.json[0]["id"] == rid, rr.brief())
            rr = rest_get("guesses", f"?select=*&round_id=eq.{rid}", A["token"])
            check("d20 no guess row exists before guessing", rr.ok and rr.json == [], rr.brief())
            sec_f_foreign(A, B, gid, rid)
            sec_j_resume_open(A, B, gid, rid)

            for k in (1, 2, 3):
                h = rpc("reveal_hint", {"p_round_id": rid}, A["token"])
                no_leak(f"d21 hint {k}: no leak besides the hint", h, allow_hint=True)
                ok = h.ok and keys_eq(h.json, {"round_id", "hints_revealed", "hint"}) and keys_eq(h.json["hint"], HINT_KEYS) \
                    and h.json["hints_revealed"] == k and h.json["hint"]["position"] == k \
                    and HINT_MARKER in h.json["hint"]["title_en"]
                check(f"d22 hint {k} revealed in order, only this hint", ok, h.brief())
            check("d23 4th hint -> no_more_hints", is_err(rpc("reveal_hint", {"p_round_id": rid}, A["token"]), "55000", "no_more_hints"))
            sr3 = start_round(A, gid, "d24 resume with 3 hints")
            check("d25 resumed round lists exactly the 3 revealed hints",
                  sr3.ok and len(sr3.json["round"]["hints"]) == 3 and sr3.json["round"]["hints_revealed"] == 3, sr3.brief())

            def sg(args):
                return rpc("submit_guess", args, A["token"])
            check("d26 year 99999 -> invalid_year", is_err(sg({"p_round_id": rid, "p_year": 99999, "p_lat": 41, "p_lng": 29}), "22023", "invalid_year"))
            check("d27 lat 91 -> invalid_latitude", is_err(sg({"p_round_id": rid, "p_year": 1900, "p_lat": 91, "p_lng": 29}), "22023", "invalid_latitude"))
            check("d28 lng 181 -> invalid_longitude", is_err(sg({"p_round_id": rid, "p_year": 1900, "p_lat": 41, "p_lng": 181}), "22023", "invalid_longitude"))
            check("d29 missing lat -> guess_incomplete", is_err(sg({"p_round_id": rid, "p_year": 1900, "p_lat": None, "p_lng": 29}), "22023", "guess_incomplete"))
            check("d30 all-empty guess on an untimed round -> guess_incomplete", is_err(sg({"p_round_id": rid, "p_year": None, "p_lat": None, "p_lng": None}), "22023", "guess_incomplete"))
            r = sg({"p_round_id": rid, "p_year": "abc", "p_lat": 41, "p_lng": 29})
            check("d31 non-numeric year rejected", r.status >= 400, r.brief())
            for extra in ({"p_score": 10000}, {"p_hints_used": 0}, {"p_distance_scale_km": 100000}, {"p_user_id": B["id"]}):
                r = sg({"p_round_id": rid, "p_year": 1900, "p_lat": 41, "p_lng": 29, **extra})
                check(f"d32 extra parameter {list(extra)[0]} rejected (no such function)", r.status in (400, 404) and r.code == "PGRST202", r.brief())
            rr = rest_get("guesses", f"?select=*&round_id=eq.{rid}", A["token"])
            check("d33 rejected attempts did not consume the round", rr.ok and rr.json == [], rr.brief())

            r = sg({"p_round_id": rid, "p_year": 1000, "p_lat": 0, "p_lng": 0})
            j = check_guess_result("d34 round 1 (3 hints)", r, 3)
            if j:
                round_scores.append(j["score"]["round_score"])
                if SECRET_MARKER + "_LABEL" in r.raw:
                    state["seed_hits"] += 1
                check("d35 guess echoed back", j["guess"] == {"year": 1000, "lat": 0, "lng": 0}
                      or (j["guess"]["year"] == 1000), j["guess"])
            if j:
                sec_j_resume_closed(A, B, gid, j)
            check("d36 second guess -> round_already_guessed", is_err(sg({"p_round_id": rid, "p_year": 1900, "p_lat": 41, "p_lng": 29}), "55000", "round_already_guessed"))
            check("d37 hint after guess rejected", is_err(rpc("reveal_hint", {"p_round_id": rid}, A["token"]), "55000"))
            rr = rest_get("guesses", f"?select=*&round_id=eq.{rid}", A["token"])
            check("d38 REST guesses shows A's own guess now", rr.ok and len(rr.json) == 1, rr.brief())
            rb = rest_get("guesses", f"?select=*&round_id=eq.{rid}", B["token"])
            check("d39 B cannot see A's guess", rb.ok and rb.json == [], rb.brief())
        else:
            r = rpc("submit_guess", {"p_round_id": rid, "p_year": 1900, "p_lat": 45, "p_lng": 10}, A["token"])
            j = check_guess_result(f"d40 round {rn} (no hints)", r, 0)
            if j:
                round_scores.append(j["score"]["round_score"])
                if SECRET_MARKER + "_LABEL" in r.raw:
                    state["seed_hits"] += 1

    gr = rest_get("games", f"?select=*&id=eq.{gid}", A["token"])
    ok = gr.ok and len(gr.json) == 1 and gr.json[0]["status"] == "completed" \
        and gr.json[0]["total_score"] == sum(round_scores) and len(round_scores) == 5
    check("d41 game completed, total = sum of server round scores", ok, f"{gr.brief()} sum={sum(round_scores)}")
    check("d42 start_round on finished game -> game_finished", is_err(rpc("start_round", {"p_game_id": gid}, A["token"]), "55000", "game_finished"))
    r = rpc("resume_game", {"p_game_id": gid}, A["token"])
    no_leak("j9 resume_game on the completed game: no answer data", r, band=False)
    check("j10 completed game: state completed, keys state + game only",
          r.ok and keys_eq(r.json, {"state", "game"}) and r.json["state"] == "completed", r.brief())
    state["free_total"] = sum(round_scores)


def sec_j_resume_open(A, B, gid, rid):
    """A11.1: resume_game on an OPEN round returns no answer, hint or story."""
    section("j) resume_game (A11.1), open round")
    r = rpc("resume_game", {"p_game_id": gid}, A["token"])
    no_leak("j1 resume_game on an open round: no leak", r)
    ok = r.ok and keys_eq(r.json, {"state", "game", "round"}) and r.json["state"] == "open"         and r.json["round"]["round_id"] == rid and r.json["round"]["resumed"] is True
    check("j2 open round: state open, the same round, keys state/game/round", ok, r.brief())
    check("j3 open round: no result / story / answer keys",
          r.ok and all(f'"{k}"' not in r.raw for k in ("result", "story", "story_tr", "answer")), r.brief())
    rb = rpc("resume_game", {"p_game_id": gid}, B["token"])
    rg = rpc("resume_game", {"p_game_id": str(uuid.uuid4())}, B["token"])
    check("j4 B on A's game -> P0002 game_not_found, like a non-existent id",
          is_err(rb, "P0002", "game_not_found") and err_body_sig(rb) == err_body_sig(rg), rb.brief())
    r = rpc("resume_game", {"p_game_id": gid}, None)
    check("j5 resume_game without a session (anon) -> rejected, no data",
          r.status in (401, 403, 404) and SECRET_MARKER not in r.raw and rid not in r.raw, r.brief())


def sec_j_resume_closed(A, B, gid, submitted):
    """A11.1: after the guess resume_game returns exactly the submit_guess
    result (all hints, story); never to B."""
    section("j) resume_game (A11.1), closed round")
    r = rpc("resume_game", {"p_game_id": gid}, A["token"])
    ok = r.ok and keys_eq(r.json, {"state", "game", "round", "result"}) and r.json["state"] == "result"
    check("j6 closed round: state result, keys state/game/round/result", ok, r.brief())
    check("j7 result = the submit_guess response (scores, answer, all hints, story)",
          ok and r.json["result"] == submitted, r.brief())
    rb = rpc("resume_game", {"p_game_id": gid}, B["token"])
    check("j8 B on A's game with a closed round -> P0002, nothing of A's round",
          is_err(rb, "P0002", "game_not_found") and SECRET_MARKER not in rb.raw and HINT_MARKER not in rb.raw,
          rb.brief())


def sec_f_foreign(A, B, gid, rid):
    section("f) B uses A's ids")
    ghost_g, ghost_r = str(uuid.uuid4()), str(uuid.uuid4())
    pairs = (
        ("start_round", {"p_game_id": gid}, {"p_game_id": ghost_g}, "game_not_found"),
        ("reveal_hint", {"p_round_id": rid}, {"p_round_id": ghost_r}, "round_not_found"),
        ("submit_guess", {"p_round_id": rid, "p_year": 1900, "p_lat": 41, "p_lng": 29},
         {"p_round_id": ghost_r, "p_year": 1900, "p_lat": 41, "p_lng": 29}, "round_not_found"),
    )
    for name, real, ghost, msg in pairs:
        rb = rpc(name, real, B["token"])
        rg = rpc(name, ghost, B["token"])
        check(f"f1 B cannot {name} on A's id -> P0002 {msg}", is_err(rb, "P0002", msg), rb.brief())
        check(f"f2 {name}: A's id answers exactly like a non-existent id", err_body_sig(rb) == err_body_sig(rg),
              f"{err_body_sig(rb)} vs {err_body_sig(rg)}")
        j = rb.json if isinstance(rb.json, dict) else {}
        check(f"f3 {name}: error carries no detail / hint / ids", not j.get("details") and not j.get("hint")
              and gid not in rb.raw and rid not in rb.raw, rb.brief())
    rr = rest_get("rounds", f"?select=*&id=eq.{rid}", B["token"])
    check("f4 B cannot read A's round via REST", rr.ok and rr.json == [], rr.brief())
    rr = rest_get("games", f"?select=*&id=eq.{gid}", B["token"])
    check("f5 B cannot read A's game via REST", rr.ok and rr.json == [], rr.brief())
    r = rpc("start_round", {"p_game_id": gid}, A["token"])
    ok = r.ok and r.json["round"]["round_id"] == rid and r.json["round"]["hints_revealed"] == 0
    check("f6 A's round untouched by B (still open, 0 hints)", ok, r.brief())


def sec_b2_after_play(A, state):
    section("b) write attempts against A's real rows")
    gid = state.get("free_game")
    if not gid:
        return
    before = rest_get("games", f"?select=*&id=eq.{gid}", A["token"])
    r = http("PATCH", f"/rest/v1/games?id=eq.{gid}", A["token"], body={"total_score": 50000})
    check("b12 A cannot raise own total_score", is_err(r, "42501"), r.brief())
    r = http("PATCH", f"/rest/v1/guesses?round_id=eq.{state['free_round1']}", A["token"],
             body={"year_score": 5000, "location_score": 5000, "hints_used": 0})
    check("b13 A cannot edit own guess scores", is_err(r, "42501"), r.brief())
    r = http("DELETE", f"/rest/v1/guesses?round_id=eq.{state['free_round1']}", A["token"])
    check("b14 A cannot delete own guess to re-guess", is_err(r, "42501"), r.brief())
    r = http("DELETE", f"/rest/v1/rounds?id=eq.{state['free_round1']}", A["token"])
    check("b15 A cannot delete own round", is_err(r, "42501"), r.brief())
    after = rest_get("games", f"?select=*&id=eq.{gid}", A["token"])
    g2 = rest_get("guesses", f"?select=*&round_id=eq.{state['free_round1']}", A["token"])
    check("b16 game row and guess row unchanged", before.json == after.json and len(g2.json or []) == 1,
          f"{before.brief()} / {after.brief()}")


def sec_e_daily(A, B, state):
    section("e) daily challenge")
    r = rpc("get_daily_status", {}, A["token"])
    no_leak("e1 get_daily_status (not started): no leak", r, band=False)
    daily_status_keys = {"daily_date", "status", "total_score", "round_count", "rounds", "next_daily_starts_at", "server_now"}
    check("e2 not_started, exact keys, no game_id", r.ok and keys_eq(r.json, daily_status_keys) and r.json["status"] == "not_started", r.brief())
    r = rpc("start_daily_game", {}, A["token"])
    no_leak("e3 start_daily_game: no leak", r)
    if not check("e4 start_daily_game ok", r.ok and isinstance(r.json, dict), r.brief()):
        return
    d = r.json
    A["games"].append(d["game_id"])
    check("e5 daily game keys", keys_eq(d, {"game_id", "mode", "status", "daily_date", "round_count",
                                             "round_time_limit_seconds", "total_score", "rounds_played", "existing"}), sorted(d))
    check("e6 new daily: mode daily, 120 s, not existing", d["mode"] == "daily" and d["round_time_limit_seconds"] == 120
          and d["existing"] is False and d["rounds_played"] == 0, d)
    r2 = rpc("start_daily_game", {}, A["token"])
    check("e7 second start_daily_game returns the same game (existing)", r2.ok and r2.json["game_id"] == d["game_id"]
          and r2.json["existing"] is True, r2.brief())
    sr = start_round(A, d["game_id"], "e8 daily round 1")
    if not sr.ok or not sr.json.get("round"):
        return
    rd = sr.json["round"]
    check("e9 daily: hints_available 0", rd["hints_available"] == 0, rd["hints_available"])
    left = (parse_ts(rd["deadline_at"]) - parse_ts(rd["server_now"])).total_seconds()
    check("e10 daily round deadline is ~120 s from server_now", 110 <= left <= 121, left)
    r = rpc("reveal_hint", {"p_round_id": rd["round_id"]}, A["token"])
    check("e11 daily reveal_hint -> hints_disabled", is_err(r, "55000", "hints_disabled"), r.brief())
    r = rpc("submit_guess", {"p_round_id": rd["round_id"], "p_year": 1900, "p_lat": 45, "p_lng": 10}, A["token"])
    j = check_guess_result("e12 daily round 1", r, 0)
    if j and SECRET_MARKER + "_LABEL" in r.raw:
        state["seed_hits"] += 1
    st = rpc("get_daily_status", {}, A["token"])
    no_leak("e13 get_daily_status (in progress): no leak", st, band=False)
    ok = st.ok and keys_eq(st.json, daily_status_keys) and st.json["status"] == "in_progress" and len(st.json["rounds"]) == 1 \
        and keys_eq(st.json["rounds"][0], {"round_number", "year_score", "location_score", "round_score", "timed_out"}) \
        and d["game_id"] not in st.raw and rd["round_id"] not in st.raw
    check("e14 status: only the guessed round, no ids / answer", ok, st.brief())

    rb = rpc("get_daily_status", {}, B["token"])
    check("e15 B's status is independent (not_started)", rb.ok and rb.json["status"] == "not_started", rb.brief())
    db = rpc("start_daily_game", {}, B["token"])
    if not check("e16 B starts their own daily game", db.ok and db.json["game_id"] != d["game_id"] and db.json["existing"] is False, db.brief()):
        return
    B["games"].append(db.json["game_id"])
    sb = start_round(B, db.json["game_id"], "e17 B daily round 1")
    if sb.ok and sb.json.get("round"):
        check("e18 same first image for everyone (daily)", sb.json["round"]["image"]["storage_key"] == rd["image"]["storage_key"])
    r = rpc("start_round", {"p_game_id": d["game_id"]}, B["token"])
    check("e19 B cannot use A's daily game id", is_err(r, "P0002", "game_not_found"), r.brief())
    r = rpc("start_daily_game", {}, A["token"])
    check("e20 A's daily is still the same single game", r.ok and r.json["game_id"] == d["game_id"] and r.json["rounds_played"] == 1, r.brief())


def sec_h_timeout(A, state):
    section("h) server-side round timer (30 s game, waits ~35 s)")
    r = rpc("create_free_game", {"p_round_time_limit_seconds": 30}, A["token"])
    if not check("h1 create 30 s game", r.ok, r.brief()):
        return
    gid = r.json["game_id"]
    A["games"].append(gid)
    check("h2 round_time_limit_seconds = 30", r.json["round_time_limit_seconds"] == 30, r.json)
    sr = start_round(A, gid, "h3 timed round")
    if not sr.ok or not sr.json.get("round"):
        return
    rd = sr.json["round"]
    rid = rd["round_id"]
    left = (parse_ts(rd["deadline_at"]) - parse_ts(rd["server_now"])).total_seconds()
    check("h4 deadline is ~30 s after server_now", 25 <= left <= 31, left)
    r = rpc("submit_guess", {"p_round_id": rid, "p_year": None, "p_lat": None, "p_lng": None}, A["token"])
    check("h5 empty 'time is up' guess before the deadline rejected", is_err(r, "22023", "guess_incomplete"), r.brief())
    wait = left + 3 + 2.5
    print(f"INFO  waiting {wait:.0f} s (deadline + 3 s tolerance + margin) ...")
    time.sleep(wait)
    r = rpc("submit_guess", {"p_round_id": rid, "p_year": 1900, "p_lat": 41, "p_lng": 29}, A["token"])
    if not check("h6 late guess answered (not an error)", r.ok and isinstance(r.json, dict), r.brief()):
        return
    j = r.json
    s = j["score"]
    check("h7 late guess is timed_out", j["timed_out"] is True, j["timed_out"])
    check("h8 late guess scores 0 / 0 / 0", s["year_score"] == 0 and s["location_score"] == 0 and s["round_score"] == 0, s)
    gr = rest_get("guesses", f"?select=*&round_id=eq.{rid}", A["token"])
    ok = gr.ok and len(gr.json) == 1 and gr.json[0]["timed_out"] is True and gr.json[0]["guessed_year"] is None \
        and gr.json[0]["round_score"] == 0
    check("h9 stored guess is timed_out with the client's values discarded", ok, gr.brief())
    r = rpc("submit_guess", {"p_round_id": rid, "p_year": 1900, "p_lat": 41, "p_lng": 29}, A["token"])
    check("h10 no second guess after timeout", is_err(r, "55000", "round_already_guessed"), r.brief())


ROOM_PRIVATE_TABLES = ["rooms", "room_players", "room_games", "room_rounds", "room_guesses",
                       "room_game_players", "room_attempts", "room_reactions"]
ROOM_PRIVATE_FUNCS = ["room_state_view", "room_game_view", "room_round_result", "room_round_story",
                      "room_close_round", "room_step", "room_copy_results", "room_purge", "cleanup_rooms"]
ROOM_PLAYING_KEYS = {"game_no", "round_count", "players", "round_number", "image", "started_at",
                     "deadline_at", "submitted_seats", "my_guess", "standings"}


def room_open_leaks(r):
    """Leaks in a room answer while the round is open. The caller's own guess is
    the only place where a year / coordinates are allowed."""
    if not r.ok or not isinstance(r.json, dict):
        return [r.brief()]
    obj = json.loads(json.dumps(r.json))
    game = obj.get("game")
    if isinstance(game, dict):
        game.pop("my_guess", None)
    iss = leaks(obj, r.raw)
    for key in ("results", "closest_seats", "story", "rounds", "time_ms", "user_id", "channel_key"):
        if f'"{key}"' in r.raw:
            iss.append(f"key '{key}'")
    return iss


def wait_room(room_id, user, phase, round_number=None, timeout=20):
    """Polls once a second, as the client does without Realtime."""
    end = time.monotonic() + timeout
    while True:
        r = rpc("get_room_state", {"p_room_id": room_id}, user["token"])
        j = r.json if r.ok and isinstance(r.json, dict) else {}
        if (j.get("room") or {}).get("phase") == phase and (
                round_number is None or j["game"].get("round_number") == round_number):
            return r
        if time.monotonic() > end:
            return r
        time.sleep(1)


def sec_l_rooms(A, B):
    """A13: while a round is open nobody gets the answer or a score, on any path.
    Then the game is finished and each player has only the own copy."""
    section("l) room mode (A13.1-A13.3)")
    guess = {"p_year": 1900, "p_lat": 41.0, "p_lng": 29.0}
    r = rpc("create_room", {"p_round_time_limit_seconds": 60}, A["token"])
    if not check("l1 guest A opens a room", r.ok and (r.json or {}).get("status") == "ok", r.brief()):
        return
    room, code = r.json["room"]["room_id"], r.json["room"]["code"]
    A["rooms"] = [room]
    rx = rpc("get_room_state", {"p_room_id": room}, B["token"])
    rg = rpc("get_room_state", {"p_room_id": str(uuid.uuid4())}, B["token"])
    check("l2 B is not in the room: P0002, exactly like a room that does not exist",
          is_err(rx, "P0002", "room_not_found") and err_body_sig(rx) == err_body_sig(rg), rx.brief())
    r = rpc("join_room", {"p_code": code}, B["token"])
    if not check("l3 B joins with the code", r.ok and (r.json or {}).get("status") == "ok", r.brief()):
        return
    check("l4 lobby: no user id of anybody", A["id"] not in r.raw and B["id"] not in r.raw, r.brief())
    check("l5 B is not the owner and cannot start",
          is_err(rpc("start_room", {"p_room_id": room}, B["token"]), "55000", "not_room_owner"))
    r = rpc("start_room", {"p_room_id": room}, A["token"])
    ok = r.ok and r.json["room"]["phase"] == "countdown"
    if not check("l6 A starts: countdown, no photo yet", ok and "storage_key" not in r.raw
                 and not room_open_leaks(r), r.brief()):
        return

    # ---- round 1 is open -------------------------------------------------
    r = wait_room(room, A, "playing", 1)
    if not check("l7 round 1 opens", r.ok and r.json["room"]["phase"] == "playing", r.brief()):
        return
    iss = room_open_leaks(r)
    check("l8 open round, A before the guess: no answer, no score", not iss, "; ".join(iss))
    check("l9 open round: exactly the planned keys", keys_eq(r.json["game"], ROOM_PLAYING_KEYS), sorted(r.json["game"]))
    check("l10 the photo key is opaque", bool(STORAGE_KEY_RE.match(r.json["game"]["image"]["storage_key"])))
    r = rpc("submit_room_guess", {"p_room_id": room, "p_round": 1, **guess}, A["token"])
    check("l11 A submits: the answer is exactly {accepted: true}", r.ok and r.json == {"accepted": True}, r.brief())
    r = rpc("submit_room_guess", {"p_room_id": room, "p_round": 1, **guess}, A["token"])
    check("l12 second guess refused, without data",
          is_err(r, "55000", "round_already_guessed") and not r.json.get("details") and not r.json.get("hint"), r.brief())
    r = rpc("submit_room_guess", {"p_room_id": room, "p_round": 2, **guess}, B["token"])
    check("l13 guess for a round that is not open refused", is_err(r, "55000", "round_closed"), r.brief())
    r = rpc("skip_room_result", {"p_room_id": room, "p_round": 1}, A["token"])
    iss = room_open_leaks(r)
    check("l14 the owner cannot skip out of an open round",
          r.ok and r.json["room"]["phase"] == "playing" and not iss, "; ".join(iss))
    for u in (A, B):
        n = u["label"]
        for name, args in (("get_room_state", {"p_room_id": room}), ("join_room", {"p_code": code})):
            r = rpc(name, args, u["token"])
            iss = room_open_leaks(r)
            check(f"l15 {name} by {n} after A's guess: no answer, no score", not iss, "; ".join(iss))
            check(f"l16 {name} by {n}: round still open, A's seat marked",
                  r.ok and r.json["room"]["phase"] == "playing" and r.json["game"]["submitted_seats"] == [1], r.brief())
            mine = r.json["game"]["my_guess"] if r.ok else "?"
            check(f"l17 {name} by {n}: only the own guess", mine == ({"year": 1900, "lat": 41.0, "lng": 29.0} if u is A else None), mine)
        for name, args, sql, msg in (
                ("start_round", {"p_game_id": room}, "P0002", "game_not_found"),
                ("resume_game", {"p_game_id": room}, "P0002", "game_not_found"),
                ("get_game_summary", {"p_game_id": room}, "P0002", "game_not_found"),
                ("reveal_hint", {"p_round_id": room}, "P0002", "round_not_found"),
                ("submit_guess", {"p_round_id": room, **guess}, "P0002", "round_not_found"),
                ("export_my_data", {}, "55000", "not_permanent"),
                ("get_profile_overview", {}, "55000", "not_permanent")):
            r = rpc(name, args, u["token"])
            check(f"l18 {name} by {n} gives nothing about the room", is_err(r, sql, msg), r.brief())
        r = rest_get("games", "?select=*&is_room=eq.true", u["token"])
        check(f"l19 {n} has no room game row while the game runs", r.ok and r.json == [], r.brief())
        for t in ROOM_PRIVATE_TABLES:
            for headers in ({"Accept-Profile": "private"}, None):
                r = rest_get(t, "?select=*", u["token"], headers=headers)
                check(f"l20 {t} not readable by {n} ({'private' if headers else 'public'})",
                      r.status >= 400 and r.code in ("PGRST106", "PGRST205", "42501"), r.brief())
    for fn in ROOM_PRIVATE_FUNCS:
        r = rpc(fn, {}, A["token"], headers={"Content-Profile": "private"})
        check(f"l21 private.{fn} not callable via API",
              r.status >= 400 and r.code in ("PGRST106", "PGRST202", "42501"), r.brief())
        r = rpc(fn, {}, A["token"])
        check(f"l22 {fn} does not exist in public", r.status >= 400 and r.code in ("PGRST202", "42501"), r.brief())
    r = rpc("get_room_state", {"p_room_id": room})
    check("l23 room state without a session -> rejected", r.status in (401, 403) and r.code == "42501", r.brief())

    # ---- all five rounds -------------------------------------------------
    for n in range(1, 6):
        if n > 1:
            r = wait_room(room, A, "playing", n)
            iss = room_open_leaks(r)
            check(f"l24 round {n} open: no answer, no score of this round", not iss, "; ".join(iss))
            r = rpc("submit_room_guess", {"p_room_id": room, "p_round": n, **guess}, A["token"])
            check(f"l25 round {n}: A accepted", r.json == {"accepted": True}, r.brief())
        r = rpc("submit_room_guess", {"p_room_id": room, "p_round": n, "p_year": 1950, "p_lat": 0.0, "p_lng": 0.0}, B["token"])
        check(f"l26 round {n}: the LAST guess also gets only {{accepted: true}}", r.ok and r.json == {"accepted": True}, r.brief())
        r = rpc("get_room_state", {"p_room_id": room}, B["token"])
        ok = r.ok and r.json["room"]["phase"] == "result" and r.json["game"]["round_number"] == n
        # Without this the scans above would prove nothing.
        check(f"l27 round {n} closed: now the answer and both scores are there",
              ok and "year_min" in r.json["game"]["answer"] and len(r.json["game"]["results"]) == 2, r.brief())
        check(f"l28 round {n} result: no story yet, no internal fields, no user id",
              ok and all(k not in r.raw for k in ('"story', '"ai_prompt"', '"internal_title"', A["id"], B["id"])), r.brief())
        if not ok:
            return
        if n == 1:
            r = rpc("skip_room_result", {"p_room_id": room, "p_round": 1}, B["token"])
            check("l29 B cannot skip the result", is_err(r, "55000", "not_room_owner"), r.brief())
            r = rpc("skip_room_result", {"p_room_id": room, "p_round": 1}, A["token"])
            check("l30 not even the owner in the first 5 s", is_err(r, "55000", "too_early"), r.brief())
        time.sleep(5.2)
        rpc("skip_room_result", {"p_room_id": room, "p_round": n}, A["token"])

    # ---- finished: one private copy per player -----------------------------
    r = wait_room(room, A, "finished")
    if not check("l31 the game is finished", r.ok and r.json["room"]["phase"] == "finished", r.brief()):
        return
    total = {s["seat"]: s["total_score"] for s in r.json["game"]["standings"]}
    ids = {}
    for u, seat in ((A, 1), (B, 2)):
        n = u["label"]
        r = rest_get("games", "?select=*&is_room=eq.true", u["token"])
        ok = r.ok and isinstance(r.json, list) and len(r.json) == 1
        if not check(f"l32 {n} sees exactly one room game, the own one", ok and r.json[0]["user_id"] == u["id"], r.brief()):
            continue
        g = r.json[0]
        ids[n] = g["id"]
        u["games"].append(g["id"])
        check(f"l33 {n}: the copy is a finished Free Play game with the room's total",
              g["mode"] == "free" and g["status"] == "completed" and g["total_score"] == total[seat], f"{g['total_score']} / {total}")
        r = rpc("get_game_summary", {"p_game_id": g["id"]}, u["token"])
        check(f"l34 {n}: the summary has 5 rounds that add up",
              r.ok and len(r.json["rounds"]) == 5
              and sum(x["score"]["round_score"] for x in r.json["rounds"]) == total[seat], r.brief())
        r = http("PATCH", f"/rest/v1/games?id=eq.{g['id']}", u["token"], body={"is_room": False})
        check(f"l35 {n} cannot change is_room", is_err(r, "42501"), r.brief())
    if len(ids) == 2:
        r = rpc("get_game_summary", {"p_game_id": ids["A"]}, B["token"])
        check("l36 B cannot open A's copy", is_err(r, "P0002", "game_not_found"), r.brief())
        r = rest_get("games", f"?select=*&id=eq.{ids['A']}", B["token"])
        check("l37 B cannot read A's copy via REST", r.ok and r.json == [], r.brief())
    for u in (A, B):
        rpc("leave_room", {"p_room_id": room}, u["token"])
    r = rpc("get_room_state", {"p_room_id": room}, A["token"])
    check("l38 after leaving nothing can be read any more", is_err(r, "P0002", "room_not_found")
          or (r.ok and r.json == {"status": "closed"}), r.brief())


def main():
    load_key()
    state = {"seed_hits": 0}
    users = []
    try:
        A = signup_anon("A")
        B = signup_anon("B")
        users = [A, B]
        sec_a_profile(A, B)
        sec_b_tables(A, B)
        sec_c_rpc_access(A)
        sec_d_free(A, B, state)
        sec_b2_after_play(A, state)
        sec_e_daily(A, B, state)
        sec_g_openapi(A)
        sec_i_admin(A)
        sec_k_nickname(A)
        sec_l_rooms(A, B)
        check("seed images were actually served (leak scan was meaningful)", state["seed_hits"] >= 1,
              "run supabase/dev_seed/a3_4_dev_seed.sql first")
        sec_h_timeout(A, state)
    except SystemExit:
        raise
    except Exception as e:  # noqa: BLE001 - report instead of hiding the cleanup list
        import traceback
        check("script ran without an unexpected error", False, repr(e))
        traceback.print_exc()
    finally:
        print(f"\n{passed} passed, {failed} failed")
        print("\nCreated for cleanup:")
        for u in users:
            print(f"  anonymous user {u['label']}: {u['id']}")
            for g in u["games"]:
                print(f"    game {g}")
            for rid in dict.fromkeys(u["rounds"]):
                print(f"    round {rid}")
            for room in u.get("rooms", []):
                print(f"    room {room}")
        if users:
            ids = ", ".join(f"'{u['id']}'" for u in users)
            print("\nOptional SQL Editor cleanup of these users (cascades to profile, games, rounds, guesses):")
            print(f"  delete from auth.users where id in ({ids});")
            rooms = ", ".join(f"'{room}'" for u in users for room in u.get("rooms", []))
            if rooms:
                print("\nBefore a3_4_dev_seed_cleanup.sql (the room still points at seed photos; it would go by itself after 12 hours):")
                print(f"  delete from private.rooms where id in ({rooms});")
    return 1 if failed else 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except SystemExit as e:
        if isinstance(e.code, str):  # setup problem / refused key
            print(e.code, file=sys.stderr)
            sys.exit(2)
        raise
