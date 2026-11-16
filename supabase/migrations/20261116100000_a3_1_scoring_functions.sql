-- A3.1 scoring functions (pure, server-only).
--
-- Game logic runs inside Postgres. These two functions are the scoring core
-- that the A3.2 RPCs (SECURITY DEFINER, owner postgres) will call. They never
-- read a table: every input arrives as a value, so they are IMMUTABLE and can
-- be tested with plain numbers (supabase/tests/a3_1_scoring_tests.sql, expected
-- values generated independently by supabase/tests/a3_1_scoring_vectors.py).
--
-- They follow the A2.2 private-schema rules: SECURITY DEFINER, empty
-- search_path, schema-qualified names only, EXECUTE for nobody but the owner
-- (no PUBLIC, anon, authenticated or service_role).
--
-- Formula (CLAUDE.md "Puanlama"):
--   years use astronomical numbering (1 BC = 0, 500 BC = -499)
--   year_error   = distance of the guessed year to [year_min, year_max], 0 inside
--   k            = max(5, (2026 - (year_min + year_max) / 2) * 0.05), fractional midpoint
--   year_score   = round(5000 * e^(-year_error / k))
--   distance_km  = haversine, Earth radius 6371.0088 km (IUGG mean radius)
--   location     = round(5000 * e^(-max(0, distance_km - acceptance_radius_km) / 1500))
--   hint_penalty = 500 * hints_used (nominal, same as guesses.round_score)
--   total_score  = max(0, year_score + location_score - hint_penalty)
-- round() is numeric round (half away from zero) applied to the double value
-- cast to numeric; all intermediate maths is double precision.
--
-- Invalid input raises SQLSTATE 22023 (invalid_parameter_value) with a
-- message naming the argument. NULL is invalid (functions are not STRICT, so a
-- NULL never silently turns into a NULL score).

-- ---------------------------------------------------------------------------
-- private.haversine_km: great-circle distance in km.
-- ---------------------------------------------------------------------------
create function private.haversine_km(
  p_lat1 double precision,
  p_lng1 double precision,
  p_lat2 double precision,
  p_lng2 double precision
)
returns double precision
language plpgsql
immutable
parallel safe
security definer
set search_path = ''
as $$
declare
  c_earth_radius_km constant double precision := 6371.0088;
  v_phi1 double precision;
  v_phi2 double precision;
  v_s_dphi double precision;
  v_s_dlambda double precision;
  v_h double precision;
begin
  if p_lat1 is null or p_lng1 is null or p_lat2 is null or p_lng2 is null then
    raise exception using errcode = '22023',
      message = 'haversine_km: coordinates must not be null';
  end if;
  -- NaN and +-Infinity fail these range checks as well.
  if not (p_lat1 between -90 and 90) then
    raise exception using errcode = '22023',
      message = format('haversine_km: p_lat1 must be between -90 and 90 (got %s)', p_lat1);
  end if;
  if not (p_lat2 between -90 and 90) then
    raise exception using errcode = '22023',
      message = format('haversine_km: p_lat2 must be between -90 and 90 (got %s)', p_lat2);
  end if;
  if not (p_lng1 between -180 and 180) then
    raise exception using errcode = '22023',
      message = format('haversine_km: p_lng1 must be between -180 and 180 (got %s)', p_lng1);
  end if;
  if not (p_lng2 between -180 and 180) then
    raise exception using errcode = '22023',
      message = format('haversine_km: p_lng2 must be between -180 and 180 (got %s)', p_lng2);
  end if;

  -- Keep the operation order in sync with a3_1_scoring_vectors.py.
  v_phi1 := radians(p_lat1);
  v_phi2 := radians(p_lat2);
  v_s_dphi := sin(radians(p_lat2 - p_lat1) / 2::double precision);
  v_s_dlambda := sin(radians(p_lng2 - p_lng1) / 2::double precision);
  v_h := v_s_dphi * v_s_dphi + cos(v_phi1) * cos(v_phi2) * v_s_dlambda * v_s_dlambda;
  -- Rounding can push h a hair outside [0, 1] (antipodes); asin/sqrt need it inside.
  v_h := least(1::double precision, greatest(0::double precision, v_h));
  return 2::double precision * c_earth_radius_km * asin(sqrt(v_h));
end;
$$;

comment on function private.haversine_km(double precision, double precision, double precision, double precision) is
  'Great-circle distance in km (haversine, R = 6371.0088). Pure. Invalid input -> 22023. Owner-only EXECUTE.';

revoke all on function private.haversine_km(double precision, double precision, double precision, double precision)
  from public, anon, authenticated, service_role;

-- ---------------------------------------------------------------------------
-- private.score_round: score of one guess from plain values.
-- ---------------------------------------------------------------------------
create function private.score_round(
  p_year_min integer,
  p_year_max integer,
  p_answer_lat double precision,
  p_answer_lng double precision,
  p_acceptance_radius_km double precision,
  p_guess_year integer,
  p_guess_lat double precision,
  p_guess_lng double precision,
  p_hints_used integer,
  out year_score integer,
  out location_score integer,
  out hint_penalty integer,
  out total_score integer,
  out year_error integer,
  out distance_km double precision
)
language plpgsql
immutable
parallel safe
security definer
set search_path = ''
as $$
declare
  c_max_part constant double precision := 5000;
  c_reference_year constant double precision := 2026;
  c_k_factor constant double precision := 0.05;
  c_k_min constant double precision := 5;
  c_distance_scale_km constant double precision := 1500;  -- D, world mode
  c_hint_cost constant integer := 500;
  -- e^-50 * 5000 ~ 1e-18 rounds to 0. Guarding avoids Postgres raising
  -- "value out of range: underflow" for exp() of very negative arguments.
  c_max_exponent constant double precision := 50;
  v_k double precision;
  v_x double precision;
  v_effective_km double precision;
begin
  -- ---- validation ---------------------------------------------------------
  if p_year_min is null then
    raise exception using errcode = '22023', message = 'score_round: p_year_min must not be null';
  end if;
  if p_year_max is null then
    raise exception using errcode = '22023', message = 'score_round: p_year_max must not be null';
  end if;
  if p_answer_lat is null then
    raise exception using errcode = '22023', message = 'score_round: p_answer_lat must not be null';
  end if;
  if p_answer_lng is null then
    raise exception using errcode = '22023', message = 'score_round: p_answer_lng must not be null';
  end if;
  if p_acceptance_radius_km is null then
    raise exception using errcode = '22023',
      message = 'score_round: p_acceptance_radius_km must not be null';
  end if;
  if p_guess_year is null then
    raise exception using errcode = '22023', message = 'score_round: p_guess_year must not be null';
  end if;
  if p_guess_lat is null then
    raise exception using errcode = '22023', message = 'score_round: p_guess_lat must not be null';
  end if;
  if p_guess_lng is null then
    raise exception using errcode = '22023', message = 'score_round: p_guess_lng must not be null';
  end if;
  if p_hints_used is null then
    raise exception using errcode = '22023', message = 'score_round: p_hints_used must not be null';
  end if;

  if not (p_year_min between -9999 and 2100) then
    raise exception using errcode = '22023',
      message = format('score_round: p_year_min must be between -9999 and 2100 (got %s)', p_year_min);
  end if;
  if not (p_year_max between -9999 and 2100) then
    raise exception using errcode = '22023',
      message = format('score_round: p_year_max must be between -9999 and 2100 (got %s)', p_year_max);
  end if;
  if p_year_min > p_year_max then
    raise exception using errcode = '22023',
      message = format('score_round: p_year_min must not be greater than p_year_max (got %s > %s)',
                       p_year_min, p_year_max);
  end if;
  if not (p_guess_year between -9999 and 2100) then
    raise exception using errcode = '22023',
      message = format('score_round: p_guess_year must be between -9999 and 2100 (got %s)', p_guess_year);
  end if;

  -- NaN and +-Infinity fail these range checks as well.
  if not (p_answer_lat between -90 and 90) then
    raise exception using errcode = '22023',
      message = format('score_round: p_answer_lat must be between -90 and 90 (got %s)', p_answer_lat);
  end if;
  if not (p_answer_lng between -180 and 180) then
    raise exception using errcode = '22023',
      message = format('score_round: p_answer_lng must be between -180 and 180 (got %s)', p_answer_lng);
  end if;
  if not (p_guess_lat between -90 and 90) then
    raise exception using errcode = '22023',
      message = format('score_round: p_guess_lat must be between -90 and 90 (got %s)', p_guess_lat);
  end if;
  if not (p_guess_lng between -180 and 180) then
    raise exception using errcode = '22023',
      message = format('score_round: p_guess_lng must be between -180 and 180 (got %s)', p_guess_lng);
  end if;

  -- 0 is allowed; negative, NaN (sorts above Infinity) and Infinity are not.
  if not (p_acceptance_radius_km >= 0 and p_acceptance_radius_km < 'Infinity'::double precision) then
    raise exception using errcode = '22023',
      message = format('score_round: p_acceptance_radius_km must be a finite number >= 0 (got %s)',
                       p_acceptance_radius_km);
  end if;

  if not (p_hints_used between 0 and 3) then
    raise exception using errcode = '22023',
      message = format('score_round: p_hints_used must be between 0 and 3 (got %s)', p_hints_used);
  end if;

  -- ---- year ---------------------------------------------------------------
  year_error := greatest(p_year_min - p_guess_year, p_guess_year - p_year_max, 0);
  v_k := greatest(
    c_k_min,
    (c_reference_year - (p_year_min::double precision + p_year_max::double precision) / 2::double precision)
      * c_k_factor
  );
  v_x := year_error::double precision / v_k;
  if v_x > c_max_exponent then
    year_score := 0;
  else
    year_score := round((c_max_part * exp(-v_x))::numeric)::integer;
  end if;

  -- ---- location -----------------------------------------------------------
  distance_km := private.haversine_km(p_answer_lat, p_answer_lng, p_guess_lat, p_guess_lng);
  v_effective_km := greatest(0::double precision, distance_km - p_acceptance_radius_km);
  v_x := v_effective_km / c_distance_scale_km;
  if v_x > c_max_exponent then
    location_score := 0;
  else
    location_score := round((c_max_part * exp(-v_x))::numeric)::integer;
  end if;

  -- ---- hints and total ----------------------------------------------------
  hint_penalty := c_hint_cost * p_hints_used;
  total_score := greatest(0, year_score + location_score - hint_penalty);
end;
$$;

comment on function private.score_round(integer, integer, double precision, double precision, double precision,
                                        integer, double precision, double precision, integer) is
  'Round score from plain values (CLAUDE.md Puanlama). Pure, reads no table. Invalid input -> 22023. Owner-only EXECUTE.';

revoke all on function private.score_round(integer, integer, double precision, double precision, double precision,
                                           integer, double precision, double precision, integer)
  from public, anon, authenticated, service_role;
