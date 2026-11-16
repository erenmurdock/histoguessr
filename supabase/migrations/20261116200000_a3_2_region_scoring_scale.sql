-- A3.2 region scoring scale (D).
--
-- The location score decays with e^(-effective_km / D). A3.1 fixed D = 1500 km
-- (world). Free Play lets the player pick a region; the design says the scale
-- narrows with the region, so every region now carries its own D. No region
-- selected (world, and the Daily Challenge in A3.3) keeps D = 1500.
--
-- Contents:
--   * public.regions.scoring_scale_km (km), NOT NULL, 10..1500, no default
--     (a new region must get a deliberate value). Initial values are roughly
--     proportional to the region's largest inner distance (world ~20,000 km
--     <-> 1500, factor ~0.075); they are tuned in the beta (A10.4) with a new
--     migration. Not secret: authenticated already reads regions (A2.2).
--   * private.world_scoring_scale_km() -> 1500.
--   * private.score_round_with_scale(... A3.1 arguments ..., p_distance_scale_km)
--     holds the formula from now on.
--   * private.score_round (A3.1 signature) is replaced by a thin wrapper that
--     calls score_round_with_scale with the world scale, so the formula lives
--     in one place and every A3.1 result stays identical
--     (supabase/tests/a3_1_scoring_tests.sql proves it).
--
-- Private-schema rules (A2.2/A3.1): SECURITY DEFINER, search_path = '',
-- schema-qualified names, EXECUTE only for the owner.

-- ---------------------------------------------------------------------------
-- regions.scoring_scale_km
-- ---------------------------------------------------------------------------
alter table public.regions add column scoring_scale_km double precision;

update public.regions r
set scoring_scale_km = v.scale_km
from (
  values
    ('turkey', 125::double precision),      -- ~1,650 km (Edirne-Igdir)
    ('europe', 350::double precision),      -- ~4,500 km (Lisbon-Urals)
    ('middle_east', 260::double precision), -- ~3,500 km (Cairo-eastern Iran / Aden-Caucasus)
    ('asia', 750::double precision),        -- ~10,000 km (Caspian-Japan / Indonesia)
    ('africa', 600::double precision),      -- ~8,000 km (Tunis-Cape Town)
    ('americas', 1100::double precision),   -- ~15,000 km (Alaska-Tierra del Fuego)
    ('oceania', 400::double precision)      -- ~5,500 km (Perth-Auckland)
) v(id, scale_km)
where r.id = v.id;

-- Fails the migration if a region exists that has no value above.
alter table public.regions alter column scoring_scale_km set not null;

-- NaN sorts above every number and Infinity is above 1500: both are rejected.
alter table public.regions add constraint regions_scoring_scale_km_range
  check (scoring_scale_km >= 10 and scoring_scale_km <= 1500);

comment on column public.regions.scoring_scale_km is
  'Location scoring scale D in km for Free Play games filtered to this region '
  '(score = 5000 * e^(-effective_km / D)). No region = world = 1500. Tuned in A10.4.';

-- ---------------------------------------------------------------------------
-- private.world_scoring_scale_km: D when no region is selected.
-- ---------------------------------------------------------------------------
create function private.world_scoring_scale_km()
returns double precision
language sql
immutable
parallel safe
security definer
set search_path = ''
as $$
  select 1500::double precision
$$;

comment on function private.world_scoring_scale_km() is
  'Location scoring scale D (km) of the world (no region filter, Daily Challenge). Owner-only EXECUTE.';

revoke all on function private.world_scoring_scale_km()
  from public, anon, authenticated, service_role;

-- ---------------------------------------------------------------------------
-- private.score_round_with_scale: the scoring formula with D as input.
-- Same arguments, outputs, validation and rounding as A3.1, plus
-- p_distance_scale_km (finite, > 0; otherwise 22023).
-- ---------------------------------------------------------------------------
create function private.score_round_with_scale(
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
  c_k_factor constant double precision := 0.05;
  c_k_min constant double precision := 5;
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

comment on function private.score_round_with_scale(integer, integer, double precision, double precision,
                                                   double precision, integer, double precision, double precision,
                                                   integer, double precision) is
  'Round score with location scale D (km) as input (CLAUDE.md Puanlama). Pure. Invalid input -> 22023. Owner-only EXECUTE.';

revoke all on function private.score_round_with_scale(integer, integer, double precision, double precision,
                                                      double precision, integer, double precision, double precision,
                                                      integer, double precision)
  from public, anon, authenticated, service_role;

-- ---------------------------------------------------------------------------
-- private.score_round (A3.1 signature): now a wrapper with the world scale.
-- CREATE OR REPLACE keeps owner and ACL; attributes are restated unchanged
-- (IMMUTABLE, PARALLEL SAFE, SECURITY DEFINER, search_path '', not STRICT).
-- ---------------------------------------------------------------------------
create or replace function private.score_round(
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
begin
  select s.year_score, s.location_score, s.hint_penalty, s.total_score, s.year_error, s.distance_km
  into year_score, location_score, hint_penalty, total_score, year_error, distance_km
  from private.score_round_with_scale(
    p_year_min, p_year_max, p_answer_lat, p_answer_lng, p_acceptance_radius_km,
    p_guess_year, p_guess_lat, p_guess_lng, p_hints_used,
    private.world_scoring_scale_km()
  ) s;
end;
$$;

comment on function private.score_round(integer, integer, double precision, double precision, double precision,
                                        integer, double precision, double precision, integer) is
  'Round score with the world scale D = 1500 (A3.1 contract); delegates to score_round_with_scale. Owner-only EXECUTE.';

revoke all on function private.score_round(integer, integer, double precision, double precision, double precision,
                                           integer, double precision, double precision, integer)
  from public, anon, authenticated, service_role;
