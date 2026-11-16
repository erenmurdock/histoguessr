"""A3.1 scoring test vectors (independent reference implementation).

Computes the expected outputs of private.score_round with the Python standard
library only and writes them into a3_1_scoring_tests.sql between the
"-- BEGIN GENERATED VECTORS" and "-- END GENERATED VECTORS" markers.

    python supabase\\tests\\a3_1_scoring_vectors.py          # (re)write the block
    python supabase\\tests\\a3_1_scoring_vectors.py --check  # verify it is up to date

Formula (CLAUDE.md "Puanlama"), written independently of the SQL:
  * years: astronomical numbering (1 BC = 0, 500 BC = -499)
  * year_error = distance of the guess to [year_min, year_max], 0 inside
  * k = max(5, (2026 - (year_min + year_max) / 2) * 0.05), fractional midpoint
  * year_score = round(5000 * e^(-year_error / k))
  * distance = haversine with R = 6371.0088 km
  * location_score = round(5000 * e^(-max(0, distance - radius) / 1500))
  * hint_penalty = 500 * hints; total = max(0, year + location - penalty)

Rounding mirrors Postgres `round(x::numeric)`: the double is first turned into
numeric with 15 significant digits (float8 -> numeric cast), then rounded half
away from zero. Python's built-in round() (banker's rounding) is NOT used.
"""

from __future__ import annotations

import math
import sys
from decimal import ROUND_HALF_UP, Decimal
from pathlib import Path

EARTH_RADIUS_KM = 6371.0088
REFERENCE_YEAR = 2026.0
K_FACTOR = 0.05
K_MIN = 5.0
DISTANCE_SCALE_KM = 1500.0
MAX_PART = 5000.0
HINT_COST = 500
MAX_EXPONENT = 50.0  # same underflow guard as the SQL (5000 * e^-50 rounds to 0)
HALF_TOLERANCE = 1e-6  # refuse vectors whose raw score is this close to x.5

SQL_FILE = Path(__file__).with_name("a3_1_scoring_tests.sql")
BEGIN_MARKER = "-- BEGIN GENERATED VECTORS"
END_MARKER = "-- END GENERATED VECTORS"

# Reference points
IST = (41.0082, 28.9784)  # Istanbul, Sultanahmet
ANKARA = (39.9334, 32.8597)
IST_ANTIPODE = (-41.0082, 28.9784 - 180.0)

# id, description, year_min, year_max, answer_lat, answer_lng, radius_km,
# guess_year, guess_lat, guess_lng, hints_used
VECTORS: list[tuple] = [
    # --- exact hit / year range --------------------------------------------
    ("V01", "exact hit: max score", 1900, 1910, *IST, 25.0, 1905, *IST, 0),
    ("V02", "year on range start", 1900, 1910, *IST, 25.0, 1900, *IST, 0),
    ("V03", "year on range end", 1900, 1910, *IST, 25.0, 1910, *IST, 0),
    ("V04", "year 1 below range", 1900, 1910, *IST, 25.0, 1899, *IST, 0),
    ("V05", "year 1 above range", 1900, 1910, *IST, 25.0, 1911, *IST, 0),
    ("V06", "year 20 above range", 1900, 1910, *IST, 25.0, 1930, *IST, 0),
    ("V07", "single-year range, 3 off", 1923, 1923, *IST, 25.0, 1926, *IST, 0),
    ("V08", "fractional midpoint 1902.5", 1900, 1905, *IST, 25.0, 1915, *IST, 0),
    # --- BC years (astronomical) --------------------------------------------
    ("V09", "BC range 500-401 BC, guess 450 BC", -499, -400, *IST, 25.0, -449, *IST, 0),
    ("V10", "BC range, guess 1 BC (=0)", -499, -400, *IST, 25.0, 0, *IST, 0),
    ("V11", "BC range, guess AD 1", -499, -400, *IST, 25.0, 1, *IST, 0),
    ("V12", "BC range, guess 501 BC (=-500)", -499, -400, *IST, 25.0, -500, *IST, 0),
    # --- k: very old (large k) vs recent (k floor 5) ---------------------------
    ("V13", "very old image, 200 years off (k~238.8)", -3000, -2500, *IST, 25.0, -3200, *IST, 0),
    ("V14", "very old image, 1000 years off", -3000, -2500, *IST, 25.0, -1500, *IST, 0),
    ("V15", "recent image, 3 years off (k=5)", 2000, 2010, *IST, 25.0, 2013, *IST, 0),
    ("V16", "recent image, 30 years off (k=5)", 2000, 2010, *IST, 25.0, 1970, *IST, 0),
    ("V17", "recent image, guess -9999 (score 0, no underflow)", 2000, 2010, *IST, 25.0, -9999, *IST, 0),
    ("V18", "future-year guess 2100", 2015, 2020, *IST, 25.0, 2100, *IST, 0),
    ("V19", "k just above floor (midpoint 1920)", 1915, 1925, *IST, 25.0, 1935, *IST, 0),
    # --- distance / acceptance radius -----------------------------------------
    ("V20", "distance 0, radius 0", 1900, 1910, *IST, 0.0, 1905, *IST, 0),
    ("V21", "inside radius (~8.4 km, r=10)", 1900, 1910, 41.0, 29.0, 10.0, 1905, 41.0, 29.1, 0),
    ("V22", "just outside radius (~8.4 km, r=8)", 1900, 1910, 41.0, 29.0, 8.0, 1905, 41.0, 29.1, 0),
    ("V23", "Istanbul -> Ankara, r=25", 1900, 1910, *IST, 25.0, 1905, *ANKARA, 0),
    ("V24", "date line 179 / -179", 1900, 1910, 0.0, 179.0, 0.0, 1905, 0.0, -179.0, 0),
    ("V25", "near the pole, opposite meridians", 1900, 1910, 89.9, 0.0, 0.0, 1905, 89.9, 180.0, 0),
    ("V26", "exact poles, different longitudes", 1900, 1910, 90.0, 10.0, 0.0, 1905, 90.0, -120.0, 0),
    ("V27", "antipode (location score 0)", 1900, 1910, *IST, 25.0, 1905, *IST_ANTIPODE, 0),
    ("V28", "big radius covers 1000 km", 1900, 1910, *IST, 1000.0, 1905, *ANKARA, 0),
    # --- hints ----------------------------------------------------------------
    ("V29", "1 hint on exact hit", 1900, 1910, *IST, 25.0, 1905, *IST, 1),
    ("V30", "2 hints, partial scores", 1900, 1910, *IST, 25.0, 1915, *ANKARA, 2),
    ("V31", "3 hints on exact hit", 1900, 1910, *IST, 25.0, 1905, *IST, 3),
    ("V32", "3 hints, far guess: total floors at 0", 1900, 1910, *IST, 25.0, 1700, *IST_ANTIPODE, 3),
    ("V33", "3 hints, total just above 0", 2000, 2010, *IST, 25.0, 2014, -33.8688, 151.2093, 3),
]


def pg_round(x: float) -> int:
    """Postgres round(x::numeric): 15 significant digits, then half away from zero."""
    return int(Decimal(format(x, ".15g")).quantize(Decimal(1), rounding=ROUND_HALF_UP))


def part_score(exponent: float, label: str, vid: str) -> int:
    if exponent > MAX_EXPONENT:
        return 0
    raw = MAX_PART * math.exp(-exponent)
    frac = raw - math.floor(raw)
    if abs(frac - 0.5) < HALF_TOLERANCE:
        sys.exit(f"{vid}: raw {label} score {raw!r} is too close to .5; pick other inputs")
    return pg_round(raw)


def haversine_km(lat1: float, lng1: float, lat2: float, lng2: float) -> float:
    # Same operation order as private.haversine_km.
    phi1 = math.radians(lat1)
    phi2 = math.radians(lat2)
    s_dphi = math.sin(math.radians(lat2 - lat1) / 2.0)
    s_dlambda = math.sin(math.radians(lng2 - lng1) / 2.0)
    h = s_dphi * s_dphi + math.cos(phi1) * math.cos(phi2) * s_dlambda * s_dlambda
    h = min(1.0, max(0.0, h))
    return 2.0 * EARTH_RADIUS_KM * math.asin(math.sqrt(h))


def score(v: tuple) -> dict:
    vid, _, ymin, ymax, alat, alng, radius, gyear, glat, glng, hints = v
    if gyear < ymin:
        year_error = ymin - gyear
    elif gyear > ymax:
        year_error = gyear - ymax
    else:
        year_error = 0
    k = max(K_MIN, (REFERENCE_YEAR - (float(ymin) + float(ymax)) / 2.0) * K_FACTOR)
    year_score = part_score(year_error / k, "year", vid)

    distance = haversine_km(alat, alng, glat, glng)
    effective = max(0.0, distance - radius)
    location_score = part_score(effective / DISTANCE_SCALE_KM, "location", vid)

    penalty = HINT_COST * hints
    total = max(0, year_score + location_score - penalty)
    return {
        "year_score": year_score,
        "location_score": location_score,
        "hint_penalty": penalty,
        "total_score": total,
        "year_error": year_error,
        "distance_km": distance,
        "k": k,
    }


def sql_str(s: str) -> str:
    return "'" + s.replace("'", "''") + "'"


def sql_num(x: float | int) -> str:
    return repr(float(x)) if isinstance(x, float) else str(x)


def build_block(indent: str) -> list[str]:
    rows = []
    for v in VECTORS:
        vid, desc, ymin, ymax, alat, alng, radius, gyear, glat, glng, hints = v
        r = score(v)
        cols = [
            sql_str(vid), sql_str(desc),
            str(ymin), str(ymax), sql_num(alat), sql_num(alng), sql_num(radius),
            str(gyear), sql_num(glat), sql_num(glng), str(hints),
            str(r["year_score"]), str(r["location_score"]), str(r["hint_penalty"]),
            str(r["total_score"]), str(r["year_error"]), repr(r["distance_km"]),
        ]
        rows.append(indent + "(" + ", ".join(cols) + ")")
    return [row + ("," if i < len(rows) - 1 else "") for i, row in enumerate(rows)]


def main() -> int:
    check = "--check" in sys.argv[1:]
    ids = [v[0] for v in VECTORS]
    if len(set(ids)) != len(ids):
        sys.exit("duplicate vector ids")

    raw = SQL_FILE.read_bytes().decode("utf-8")
    newline = "\r\n" if "\r\n" in raw else "\n"  # keep the file's line endings
    text = raw
    lines = text.splitlines()
    try:
        b = next(i for i, l in enumerate(lines) if l.strip() == BEGIN_MARKER)
        e = next(i for i, l in enumerate(lines) if l.strip() == END_MARKER)
    except StopIteration:
        sys.exit(f"markers not found in {SQL_FILE.name}")
    indent = lines[b][: len(lines[b]) - len(lines[b].lstrip())]
    new_lines = lines[: b + 1] + build_block(indent) + lines[e:]
    new_text = newline.join(new_lines) + newline

    print(f"{'id':4} {'year':>5} {'loc':>5} {'pen':>5} {'total':>6} {'yerr':>6} {'k':>8} {'km':>12}  description")
    for v in VECTORS:
        r = score(v)
        print(f"{v[0]:4} {r['year_score']:5} {r['location_score']:5} {r['hint_penalty']:5} "
              f"{r['total_score']:6} {r['year_error']:6} {r['k']:8.3f} {r['distance_km']:12.4f}  {v[1]}")

    if check:
        if new_text != text:
            print(f"OUT OF DATE: {SQL_FILE.name} differs from the generated vectors; run without --check")
            return 1
        print(f"up to date, {len(VECTORS)} vectors")
        return 0

    if new_text != text:
        SQL_FILE.write_bytes(new_text.encode("utf-8"))
        print(f"wrote {len(VECTORS)} vectors to {SQL_FILE.name}")
    else:
        print(f"unchanged, {len(VECTORS)} vectors")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
