"""A3.1/A3.2/A3.5 scoring test vectors (independent reference implementation).

Computes the expected outputs of the scoring functions with the Python
standard library only and writes them between the
"-- BEGIN GENERATED VECTORS" and "-- END GENERATED VECTORS" markers of:
  * a3_1_scoring_tests.sql         private.score_round (world, D = 1500): VECTORS
  * a3_2_scoring_scale_tests.sql   private.score_round_with_scale (D as input):
                                   SCALED_VECTORS + every VECTORS entry at D = 1500

    python supabase\\tests\\a3_1_scoring_vectors.py          # (re)write both blocks
    python supabase\\tests\\a3_1_scoring_vectors.py --check  # verify both are up to date

Formula (CLAUDE.md "Puanlama"), written independently of the SQL:
  * years: astronomical numbering (1 BC = 0, 500 BC = -499)
  * year_error = distance of the guess to [year_min, year_max], 0 inside
  * k = max(12, (2026 - (year_min + year_max) / 2) * 0.10), fractional midpoint (A3.5)
  * year_score = round(5000 * e^(-((year_error / k) ^ 1.5))) (A3.5)
  * distance = haversine with R = 6371.0088 km
  * location_score = round(5000 * e^(-max(0, distance - radius) / D)),
    D = 1500 for the world, regions.scoring_scale_km for a region (A3.2)
  * hint_penalty = 500 * hints; total = max(0, year + location - penalty)

Rounding mirrors Postgres `round(x::numeric)`: the double is first turned into
numeric with 15 significant digits (float8 -> numeric cast), then rounded half
away from zero. Python's built-in round() (banker's rounding) is NOT used.

Every run (also --check) first verifies the approved A3.5 values and the
properties of the year curve: 5000 at error 0, never rising with the error,
always within 0..5000.
"""

from __future__ import annotations

import math
import sys
from decimal import ROUND_HALF_UP, Decimal
from pathlib import Path

EARTH_RADIUS_KM = 6371.0088
REFERENCE_YEAR = 2026.0
K_FACTOR = 0.10
K_MIN = 12.0
YEAR_EXPONENT = 1.5  # the SQL writes x * sqrt(x)
DISTANCE_SCALE_KM = 1500.0
MAX_PART = 5000.0
HINT_COST = 500
MAX_EXPONENT = 50.0  # same underflow guard as the SQL (5000 * e^-50 rounds to 0)
HALF_TOLERANCE = 1e-6  # refuse vectors whose raw score is this close to x.5

SQL_FILE = Path(__file__).with_name("a3_1_scoring_tests.sql")
SCALED_SQL_FILE = Path(__file__).with_name("a3_2_scoring_scale_tests.sql")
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
    # --- k: very old (large k) vs recent (k floor 12) ---------------------------
    ("V13", "very old image, 200 years off (k~477.6)", -3000, -2500, *IST, 25.0, -3200, *IST, 0),
    ("V14", "very old image, 1000 years off", -3000, -2500, *IST, 25.0, -1500, *IST, 0),
    ("V15", "recent image, 3 years off (k=12)", 2000, 2010, *IST, 25.0, 2013, *IST, 0),
    ("V16", "recent image, 30 years off (k=12)", 2000, 2010, *IST, 25.0, 1970, *IST, 0),
    ("V17", "recent image, guess -9999 (score 0, no underflow)", 2000, 2010, *IST, 25.0, -9999, *IST, 0),
    ("V18", "future-year guess 2100", 2015, 2020, *IST, 25.0, 2100, *IST, 0),
    ("V19", "k on the floor (midpoint 1920)", 1915, 1925, *IST, 25.0, 1935, *IST, 0),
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
    ("V33", "3 hints, total just above 0", 2000, 2010, *IST, 25.0, 2023, -33.8688, 151.2093, 3),
    # --- A3.5 curve: k transition (floor 12 from midpoint 1906 on), ranges -----
    ("V34", "midpoint 1905 (k=12.1), 12 off", 1905, 1905, *IST, 25.0, 1917, *IST, 0),
    ("V35", "midpoint 1906 (k=12, transition), 12 off", 1906, 1906, *IST, 25.0, 1918, *IST, 0),
    ("V36", "midpoint 1907 (k=12, floor), 12 off", 1907, 1907, *IST, 25.0, 1919, *IST, 0),
    ("V37", "fractional midpoint 1905.5 (k=12.05), 12 off", 1905, 1906, *IST, 25.0, 1918, *IST, 0),
    ("V38", "wide range, midpoint 1874.5, 7 below", 1850, 1899, *IST, 25.0, 1843, *IST, 0),
    ("V39", "wide range, midpoint 1874.5, 7 above", 1850, 1899, *IST, 25.0, 1906, *IST, 0),
    ("V40", "exponent just under 50 (k=12, 162 off)", 1950, 1950, *IST, 25.0, 1788, *IST, 0),
    ("V41", "exponent just over 50 (k=12, 163 off)", 1950, 1950, *IST, 25.0, 1787, *IST, 0),
    ("V42", "old image, huge error (11499 off)", 1500, 1500, *IST, 25.0, -9999, *IST, 0),
]

# A3.5: the approved values {answer year: {year error: year score}}, typed in by
# hand from the decision (not computed here); check_year_curve() verifies them.
APPROVED_YEAR_SCORES: dict[int, dict[int, int]] = {
    1950: {0: 5000, 1: 4881, 2: 4671, 3: 4412, 5: 3821, 10: 2337, 15: 1236, 20: 581, 30: 96, 50: 1},
    2010: {0: 5000, 1: 4881, 2: 4671, 3: 4412, 5: 3821, 10: 2337, 15: 1236, 20: 581, 30: 96, 50: 1},
    1900: {1: 4889, 5: 3894, 10: 2466, 20: 677, 50: 2},
    1800: {1: 4954, 5: 4506, 10: 3725, 20: 2175, 50: 186},
    1500: {1: 4987, 5: 4856, 10: 4602, 20: 3955, 50: 1979},
}
VECTORS += [
    (f"Y{year}-{err}", f"approved A3.5 value: {year}, {err} off", year, year, *IST, 25.0, year - err, *IST, 0)
    for year, errors in APPROVED_YEAR_SCORES.items()
    for err in errors
]

# A3.2: location scale D per region (regions.scoring_scale_km). Same columns as
# VECTORS plus D (km) at the end.
PARIS = (48.8566, 2.3522)
BERLIN = (52.5200, 13.4050)
BAGHDAD = (33.3152, 44.3661)
TEHRAN = (35.6892, 51.3890)
BEIJING = (39.9042, 116.4074)
TOKYO = (35.6762, 139.6503)
CAIRO = (30.0444, 31.2357)
NAIROBI = (-1.2921, 36.8219)
NEW_YORK = (40.7128, -74.0060)
MEXICO_CITY = (19.4326, -99.1332)
SYDNEY = (-33.8688, 151.2093)
MELBOURNE = (-37.8136, 144.9631)

SCALED_VECTORS: list[tuple] = [
    ("S01", "world D=1500, Istanbul -> Ankara (= V23)", 1900, 1910, *IST, 25.0, 1905, *ANKARA, 0, 1500.0),
    ("S02", "turkey D=125, Istanbul -> Ankara", 1900, 1910, *IST, 25.0, 1905, *ANKARA, 0, 125.0),
    ("S03", "europe D=350, Paris -> Berlin", 1900, 1910, *PARIS, 10.0, 1905, *BERLIN, 0, 350.0),
    ("S04", "middle_east D=260, Baghdad -> Tehran", 1900, 1910, *BAGHDAD, 10.0, 1905, *TEHRAN, 0, 260.0),
    ("S05", "asia D=750, Beijing -> Tokyo", 1900, 1910, *BEIJING, 10.0, 1905, *TOKYO, 0, 750.0),
    ("S06", "africa D=600, Cairo -> Nairobi", 1900, 1910, *CAIRO, 10.0, 1905, *NAIROBI, 0, 600.0),
    ("S07", "americas D=1100, New York -> Mexico City", 1900, 1910, *NEW_YORK, 10.0, 1905, *MEXICO_CITY, 0, 1100.0),
    ("S08", "oceania D=400, Sydney -> Melbourne", 1900, 1910, *SYDNEY, 10.0, 1905, *MELBOURNE, 0, 400.0),
    ("S09", "inside radius: 5000 whatever D (D=10)", 1900, 1910, 41.0, 29.0, 10.0, 1905, 41.0, 29.1, 0, 10.0),
    ("S10", "D=10 lower bound, Istanbul -> Ankara (exponent > 30)", 1900, 1910, *IST, 25.0, 1905, *ANKARA, 0, 10.0),
    ("S11", "D=10, antipode: score 0 without underflow", 1900, 1910, *IST, 25.0, 1905, *IST_ANTIPODE, 0, 10.0),
    ("S12", "turkey D=125, ~8.4 km off, r=0", 1900, 1910, 41.0, 29.0, 0.0, 1905, 41.0, 29.1, 0, 125.0),
    ("S13", "europe D=350, year off + 2 hints", 1900, 1910, *PARIS, 10.0, 1915, *BERLIN, 2, 350.0),
    ("S14", "D=200 (A3.2 test region), Istanbul -> Ankara", 1900, 1910, *IST, 25.0, 1905, *ANKARA, 0, 200.0),
    ("S15", "D=300 (A3.2 test region two), Istanbul -> Ankara", 1900, 1910, *IST, 25.0, 1905, *ANKARA, 0, 300.0),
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


def year_k(ymin: int, ymax: int) -> float:
    return max(K_MIN, (REFERENCE_YEAR - (float(ymin) + float(ymax)) / 2.0) * K_FACTOR)


def check_year_curve() -> int:
    """Approved values and curve properties; returns the number of points checked."""
    for v in VECTORS:
        if v[0].startswith("Y"):
            err = v[2] - v[7]
            got, want = score(v)["year_score"], APPROVED_YEAR_SCORES[v[2]][err]
            if got != want:
                sys.exit(f"{v[0]}: year score {got}, approved value {want}")
    points = 0
    for year in range(-2999, 2027):
        k = year_k(year, year)
        previous = 5000
        for err in [*range(0, 61), *range(65, 400, 10), *range(400, 12100, 900)]:
            exponent = (err / k) ** YEAR_EXPONENT
            value = 0 if exponent > MAX_EXPONENT else pg_round(MAX_PART * math.exp(-exponent))
            if (err == 0 and value != 5000) or not 0 <= value <= previous:
                sys.exit(f"year curve broken at {year}, {err} off: {value} after {previous}")
            previous = value
            points += 1
    return points


def score(v: tuple, scale_km: float = DISTANCE_SCALE_KM) -> dict:
    vid, _, ymin, ymax, alat, alng, radius, gyear, glat, glng, hints = v[:11]
    if gyear < ymin:
        year_error = ymin - gyear
    elif gyear > ymax:
        year_error = gyear - ymax
    else:
        year_error = 0
    k = year_k(ymin, ymax)
    year_score = part_score((year_error / k) ** YEAR_EXPONENT, "year", vid)

    distance = haversine_km(alat, alng, glat, glng)
    effective = max(0.0, distance - radius)
    location_score = part_score(effective / scale_km, "location", vid)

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
    """A3.1 block: VECTORS for private.score_round (world scale)."""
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


def scaled_vectors() -> list[tuple]:
    """A3.2 block input: SCALED_VECTORS, then every VECTORS entry at D = 1500."""
    world = [(f"{v[0]}@1500", v[1] + " (D=1500)", *v[2:], DISTANCE_SCALE_KM) for v in VECTORS]
    return list(SCALED_VECTORS) + world


def build_scaled_block(indent: str) -> list[str]:
    """A3.2 block: vectors for private.score_round_with_scale (D as input)."""
    rows = []
    for v in scaled_vectors():
        vid, desc, ymin, ymax, alat, alng, radius, gyear, glat, glng, hints, scale = v
        r = score(v, scale)
        cols = [
            sql_str(vid), sql_str(desc),
            str(ymin), str(ymax), sql_num(alat), sql_num(alng), sql_num(radius),
            str(gyear), sql_num(glat), sql_num(glng), str(hints), sql_num(scale),
            str(r["year_score"]), str(r["location_score"]), str(r["hint_penalty"]),
            str(r["total_score"]), str(r["year_error"]), repr(r["distance_km"]),
        ]
        rows.append(indent + "(" + ", ".join(cols) + ")")
    return [row + ("," if i < len(rows) - 1 else "") for i, row in enumerate(rows)]


def render(path: Path, builder) -> tuple[str, str]:
    """Returns (current text, text with the generated block rebuilt)."""
    raw = path.read_bytes().decode("utf-8")
    newline = "\r\n" if "\r\n" in raw else "\n"  # keep the file's line endings
    lines = raw.splitlines()
    try:
        b = next(i for i, l in enumerate(lines) if l.strip() == BEGIN_MARKER)
        e = next(i for i, l in enumerate(lines) if l.strip() == END_MARKER)
    except StopIteration:
        sys.exit(f"markers not found in {path.name}")
    indent = lines[b][: len(lines[b]) - len(lines[b].lstrip())]
    new_lines = lines[: b + 1] + builder(indent) + lines[e:]
    return raw, newline.join(new_lines) + newline


def main() -> int:
    check = "--check" in sys.argv[1:]
    for name, vectors in (("VECTORS", VECTORS), ("scaled vectors", scaled_vectors())):
        ids = [v[0] for v in vectors]
        if len(set(ids)) != len(ids):
            sys.exit(f"duplicate ids in {name}")

    print(f"year curve ok: approved values match, {check_year_curve()} points monotonic within 0..5000")

    targets = [
        (SQL_FILE, build_block, len(VECTORS)),
        (SCALED_SQL_FILE, build_scaled_block, len(scaled_vectors())),
    ]
    rendered = [(path, *render(path, builder), count) for path, builder, count in targets]

    print(f"{'id':9} {'D':>7} {'year':>5} {'loc':>5} {'pen':>5} {'total':>6} {'yerr':>6} {'k':>8} {'km':>12}  description")
    for v in VECTORS:
        r = score(v)
        print(f"{v[0]:9} {DISTANCE_SCALE_KM:7.0f} {r['year_score']:5} {r['location_score']:5} {r['hint_penalty']:5} "
              f"{r['total_score']:6} {r['year_error']:6} {r['k']:8.3f} {r['distance_km']:12.4f}  {v[1]}")
    for v in SCALED_VECTORS:
        r = score(v, v[11])
        print(f"{v[0]:9} {v[11]:7.0f} {r['year_score']:5} {r['location_score']:5} {r['hint_penalty']:5} "
              f"{r['total_score']:6} {r['year_error']:6} {r['k']:8.3f} {r['distance_km']:12.4f}  {v[1]}")

    if check:
        stale = [path.name for path, old, new, _ in rendered if old != new]
        if stale:
            print(f"OUT OF DATE: {', '.join(stale)} differ(s) from the generated vectors; run without --check")
            return 1
        print(f"up to date, {len(VECTORS)} vectors + {len(scaled_vectors())} scaled vectors")
        return 0

    for path, old, new, count in rendered:
        if new != old:
            path.write_bytes(new.encode("utf-8"))
            print(f"wrote {count} vectors to {path.name}")
        else:
            print(f"unchanged, {count} vectors in {path.name}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
