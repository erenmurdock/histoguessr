-- A3.5 softer year score curve (approved scoring change).
--
-- Only the year part of the round score changes:
--   before: k = max(5,  (2026 - midpoint) * 0.05), year = round(5000 * e^(-err / k))
--   now:    k = max(12, (2026 - midpoint) * 0.10), x = err / k,
--           year = round(5000 * e^(-(x * sqrt(x)))); exponent > 50 -> 0
-- Year error, fractional midpoint, location score, D, hint penalty, total,
-- input checks, output columns and signatures are unchanged.
--
-- The formula lives only in private.score_round_with_scale (A3.2); its last
-- version is replaced here. private.score_round (A3.1) is a wrapper around it
-- and follows automatically.
--
-- Stored scores (guesses, games) are NOT recalculated: only guesses submitted
-- after this migration use the new curve.
--
-- CREATE OR REPLACE keeps owner and ACL; the attributes are restated unchanged.

create or replace function private.score_round_with_scale(
  p_year_min integer,
  p_year_max integer,
  p_answer_lat double precision,
  p_answer_lng double precision,
  p_acceptance_radius_km double precision,
  p_guess_year integer,
  p_guess_lat double precision,
  p_guess_lng double precision,
  p_hints_used integer,
  p_distance_scale_km double precision,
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
  c_k_factor constant double precision := 0.10;
  c_k_min constant double precision := 12;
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
    raise exception using errcode = '22023', message = 'score_round_with_scale: p_year_min must not be null';
  end if;
  if p_year_max is null then
    raise exception using errcode = '22023', message = 'score_round_with_scale: p_year_max must not be null';
  end if;
  if p_answer_lat is null then
    raise exception using errcode = '22023', message = 'score_round_with_scale: p_answer_lat must not be null';
  end if;
  if p_answer_lng is null then
    raise exception using errcode = '22023', message = 'score_round_with_scale: p_answer_lng must not be null';
  end if;
  if p_acceptance_radius_km is null then
    raise exception using errcode = '22023',
      message = 'score_round_with_scale: p_acceptance_radius_km must not be null';
  end if;
  if p_guess_year is null then
    raise exception using errcode = '22023', message = 'score_round_with_scale: p_guess_year must not be null';
  end if;
  if p_guess_lat is null then
    raise exception using errcode = '22023', message = 'score_round_with_scale: p_guess_lat must not be null';
  end if;
  if p_guess_lng is null then
    raise exception using errcode = '22023', message = 'score_round_with_scale: p_guess_lng must not be null';
  end if;
  if p_hints_used is null then
    raise exception using errcode = '22023', message = 'score_round_with_scale: p_hints_used must not be null';
  end if;
  if p_distance_scale_km is null then
    raise exception using errcode = '22023',
      message = 'score_round_with_scale: p_distance_scale_km must not be null';
  end if;

  if not (p_year_min between -9999 and 2100) then
    raise exception using errcode = '22023',
      message = format('score_round_with_scale: p_year_min must be between -9999 and 2100 (got %s)', p_year_min);
  end if;
  if not (p_year_max between -9999 and 2100) then
    raise exception using errcode = '22023',
      message = format('score_round_with_scale: p_year_max must be between -9999 and 2100 (got %s)', p_year_max);
  end if;
  if p_year_min > p_year_max then
    raise exception using errcode = '22023',
      message = format('score_round_with_scale: p_year_min must not be greater than p_year_max (got %s > %s)',
                       p_year_min, p_year_max);
  end if;
  if not (p_guess_year between -9999 and 2100) then
    raise exception using errcode = '22023',
      message = format('score_round_with_scale: p_guess_year must be between -9999 and 2100 (got %s)',
                       p_guess_year);
  end if;

  -- NaN and +-Infinity fail these range checks as well.
  if not (p_answer_lat between -90 and 90) then
    raise exception using errcode = '22023',
      message = format('score_round_with_scale: p_answer_lat must be between -90 and 90 (got %s)', p_answer_lat);
  end if;
  if not (p_answer_lng between -180 and 180) then
    raise exception using errcode = '22023',
      message = format('score_round_with_scale: p_answer_lng must be between -180 and 180 (got %s)', p_answer_lng);
  end if;
  if not (p_guess_lat between -90 and 90) then
    raise exception using errcode = '22023',
      message = format('score_round_with_scale: p_guess_lat must be between -90 and 90 (got %s)', p_guess_lat);
  end if;
  if not (p_guess_lng between -180 and 180) then
    raise exception using errcode = '22023',
      message = format('score_round_with_scale: p_guess_lng must be between -180 and 180 (got %s)', p_guess_lng);
  end if;

  -- 0 is allowed; negative, NaN (sorts above Infinity) and Infinity are not.
  if not (p_acceptance_radius_km >= 0 and p_acceptance_radius_km < 'Infinity'::double precision) then
    raise exception using errcode = '22023',
      message = format('score_round_with_scale: p_acceptance_radius_km must be a finite number >= 0 (got %s)',
                       p_acceptance_radius_km);
  end if;

  -- Strictly positive and finite; NaN (sorts above Infinity) is rejected too.
  if not (p_distance_scale_km > 0 and p_distance_scale_km < 'Infinity'::double precision) then
    raise exception using errcode = '22023',
      message = format('score_round_with_scale: p_distance_scale_km must be a finite number > 0 (got %s)',
                       p_distance_scale_km);
  end if;

  if not (p_hints_used between 0 and 3) then
    raise exception using errcode = '22023',
      message = format('score_round_with_scale: p_hints_used must be between 0 and 3 (got %s)', p_hints_used);
  end if;

  -- ---- year ---------------------------------------------------------------
  year_error := greatest(p_year_min - p_guess_year, p_guess_year - p_year_max, 0);
  v_k := greatest(
    c_k_min,
    (c_reference_year - (p_year_min::double precision + p_year_max::double precision) / 2::double precision)
      * c_k_factor
  );
  v_x := year_error::double precision / v_k;
  -- A3.5: exponent x^1.5, written as x * sqrt(x) (not power()).
  v_x := v_x * sqrt(v_x);
  if v_x > c_max_exponent then
    year_score := 0;
  else
    year_score := round((c_max_part * exp(-v_x))::numeric)::integer;
  end if;

  -- ---- location -----------------------------------------------------------
  distance_km := private.haversine_km(p_answer_lat, p_answer_lng, p_guess_lat, p_guess_lng);
  v_effective_km := greatest(0::double precision, distance_km - p_acceptance_radius_km);
  v_x := v_effective_km / p_distance_scale_km;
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

revoke all on function private.score_round_with_scale(integer, integer, double precision, double precision,
                                                      double precision, integer, double precision, double precision,
                                                      integer, double precision)
  from public, anon, authenticated, service_role;

-- ---------------------------------------------------------------------------
-- Assertions: attributes, privileges and expected values. Any mismatch fails
-- the migration.
-- ---------------------------------------------------------------------------
do $assert$
declare
  c_oid constant oid := to_regprocedure(
    'private.score_round_with_scale(integer, integer, double precision, double precision, double precision, '
    || 'integer, double precision, double precision, integer, double precision)');
  v_problems text[] := '{}';
  v_fn pg_proc%rowtype;
  v_role text;
  t record;
  r record;
begin
  select * into strict v_fn from pg_proc where oid = c_oid;

  if v_fn.proowner <> 'postgres'::regrole then
    v_problems := v_problems || 'owner is not postgres'::text;
  end if;
  if v_fn.provolatile <> 'i' or v_fn.proparallel <> 's' then
    v_problems := v_problems || 'not immutable / parallel safe'::text;
  end if;
  if not v_fn.prosecdef then
    v_problems := v_problems || 'not security definer'::text;
  end if;
  if v_fn.proisstrict then
    v_problems := v_problems || 'must not be strict'::text;
  end if;
  if v_fn.proconfig is distinct from array['search_path=""'] then
    v_problems := v_problems || 'search_path is not empty'::text;
  end if;
  if v_fn.proargnames[11:16] is distinct from
     array['year_score', 'location_score', 'hint_penalty', 'total_score', 'year_error', 'distance_km'] then
    v_problems := v_problems || 'output columns changed'::text;
  end if;
  foreach v_role in array array['anon', 'authenticated', 'service_role']
  loop
    if has_function_privilege(v_role, c_oid, 'execute') then
      v_problems := v_problems || format('%s can execute', v_role);
    end if;
  end loop;
  if v_fn.proacl is null
     or exists (select 1 from aclexplode(v_fn.proacl) x where x.grantee <> v_fn.proowner) then
    v_problems := v_problems || 'EXECUTE is not owner-only'::text;
  end if;

  -- Year score (guess on the exact spot, no hints), directly and through the wrapper.
  for t in
    select * from (values
      (1950, 1950, 1950, 5000), (1950, 1950, 1951, 4881), (1950, 1950, 1945, 3821),
      (1950, 1950, 1960, 2337), (2010, 2010, 1990, 581), (1950, 1950, 2000, 1),
      (1900, 1900, 1901, 4889), (1900, 1900, 1910, 2466), (1800, 1800, 1810, 3725),
      (1800, 1800, 1750, 186), (1500, 1500, 1520, 3955), (1500, 1500, 1450, 1979),
      (1900, 1910, 1905, 5000), (2000, 2010, -9999, 0)
    ) v(year_min, year_max, guess, expected)
  loop
    select * into r from private.score_round_with_scale(
      t.year_min, t.year_max, 41, 29, 0, t.guess, 41, 29, 0, 1500);
    if r.year_score is distinct from t.expected
       or r.location_score is distinct from 5000
       or r.total_score is distinct from t.expected + 5000 then
      v_problems := v_problems || format('year %s-%s, guess %s: got %s, expected %s',
                                         t.year_min, t.year_max, t.guess, r.year_score, t.expected);
    end if;
    select * into r from private.score_round(t.year_min, t.year_max, 41, 29, 0, t.guess, 41, 29, 0);
    if r.year_score is distinct from t.expected then
      v_problems := v_problems || format('score_round differs for %s, guess %s', t.year_min, t.guess);
    end if;
  end loop;

  -- Location score, hint penalty and total are as in A3.2 (Istanbul -> Ankara, D = 125).
  select * into r from private.score_round_with_scale(
    1900, 1910, 41.0082, 28.9784, 25, 1905, 39.9334, 32.8597, 2, 125);
  if (r.year_score, r.location_score, r.hint_penalty, r.total_score)
     is distinct from (5000, 373, 1000, 4373) then
    v_problems := v_problems || format('location/hint/total changed: %s', r);
  end if;

  if cardinality(v_problems) > 0 then
    raise exception 'A3.5 assertion failed: %', array_to_string(v_problems, '; ');
  end if;
  raise notice 'A3.5 assertion passed.';
end
$assert$;
