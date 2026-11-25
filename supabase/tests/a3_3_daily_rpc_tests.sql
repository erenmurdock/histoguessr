-- A3.3 Daily Challenge tests: start_daily_game, get_daily_status and the way
-- the A3.2 flow (start_round, reveal_hint, submit_guess, Free Play) behaves
-- around the Daily Challenge.
--
-- SAFE TO RUN: nothing is kept. Everything runs inside one transaction and the
-- script ALWAYS ends with an intentional error, which rolls back all fixture
-- and test rows. The error message IS the report:
--   "A3.3 daily RPC tests: N passed, 0 failed, 0 skipped ..." -> all good
--   any line starting with FAIL                              -> a rule is missing/wrong
-- Run in Supabase Dashboard -> SQL Editor after `supabase db push --remote`
-- (or, dry run: after the three A3.3 migrations inside the same begin;).
--
-- The script first (inside the transaction, rolled back at the end):
--   * deletes every daily game / challenge and sets every existing image to
--     'draft', so the image pool is exactly the fixture below,
--   * creates 15 published fixture images (a33_era / a33_region, answers and
--     3 hints each) and two past daily sets: D-5 = images 1-5, D-3 = images 6-10.
--     Images 11-15 were never used in a daily.
-- Today = private.daily_date_at(now()) (Europe/Istanbul date). now() is fixed
-- inside a transaction, so "moving the clock" means shifting rounds.started_at
-- and rounds.deadline_at into the past as postgres.
--
-- Secret markers (must never appear in daily responses before the guess):
--   A33SECRET answer texts, A33HINT<n> hint cards, A33PROMPT ai_prompt,
--   A33INTERNAL images.internal_title, 12.3456789 / 98.7654321 answer coordinates
--
-- Actors: A, B (users), G (guest = anonymous sign-in), GHOST (sub without auth
-- user), NOSUB (authenticated without sub), anon, service_role.

begin;

-- ---------------------------------------------------------------------------
-- Helpers (temporary, vanish with the transaction)
-- ---------------------------------------------------------------------------
-- Runs one SQL statement that returns a single jsonb value as an actor.
-- Result: {ok:true, resp} or {ok:false, state, msg, detail, hint}. Effects of a
-- failed call are rolled back (own sub-transaction); the role is reset after.
create function pg_temp.call_as(p_actor text, p_sql text)
returns jsonb
language plpgsql
as $f$
declare
  v_claims text;
  v_role text;
  v_res jsonb;
  v_detail text;
  v_hint text;
begin
  v_role := case when p_actor in ('anon', 'service_role') then p_actor else 'authenticated' end;
  v_claims := case p_actor
    when 'A' then '{"sub":"43000000-0000-4000-8000-00000000000a","role":"authenticated","is_anonymous":false}'
    when 'B' then '{"sub":"43000000-0000-4000-8000-00000000000b","role":"authenticated","is_anonymous":false}'
    when 'G' then '{"sub":"43000000-0000-4000-8000-00000000000c","role":"authenticated","is_anonymous":true}'
    when 'GHOST' then '{"sub":"43000000-0000-4000-8000-00000000000d","role":"authenticated","is_anonymous":false}'
    when 'NOSUB' then '{"role":"authenticated"}'
    else json_build_object('role', p_actor)::text
  end;
  perform set_config('request.jwt.claims', v_claims, true);
  begin
    execute format('set local role %I', v_role);
    execute p_sql into v_res;
    set local role none;
    return jsonb_build_object('ok', true, 'resp', v_res);
  exception when others then
    get stacked diagnostics v_detail = pg_exception_detail, v_hint = pg_exception_hint;
    set local role none;
    return jsonb_build_object('ok', false, 'state', sqlstate, 'msg', sqlerrm,
                              'detail', coalesce(v_detail, ''), 'hint', coalesce(v_hint, ''));
  end;
end;
$f$;

-- 'ok', or 'SQLSTATE:message' (+ marker when detail/hint are not empty).
create function pg_temp.err(p_r jsonb)
returns text
language sql
as $f$
  select case when (p_r->>'ok')::boolean then 'ok'
         else (p_r->>'state') || ':' || (p_r->>'msg')
              || case when p_r->>'detail' <> '' or p_r->>'hint' <> '' then ' [detail/hint present]' else '' end
         end
$f$;

create function pg_temp.st(p_r jsonb)
returns text
language sql
as $f$
  select case when (p_r->>'ok')::boolean then 'ok' else p_r->>'state' end
$f$;

create function pg_temp.mk(p_id text, p_label text, p_ok boolean, p_info text default '')
returns jsonb
language sql
as $f$
  select jsonb_build_array(jsonb_build_object(
    'id', p_id, 'label', p_label, 'ok', coalesce(p_ok, false), 'info', coalesce(p_info, '')))
$f$;

-- All key paths of a JSON document (objects: a.b, array elements: a[]).
create function pg_temp.paths(p_j jsonb)
returns text[]
language sql
as $f$
  with recursive kp(path, val) as (
    select e.k, e.v from jsonb_each(p_j) e(k, v)
    union all
    select kp.path || s.suffix, s.v
    from kp
    cross join lateral (
      select '.' || o.k as suffix, o.v
      from jsonb_each(case when jsonb_typeof(kp.val) = 'object' then kp.val else '{}'::jsonb end) o(k, v)
      union all
      select '[]', a.v
      from jsonb_array_elements(case when jsonb_typeof(kp.val) = 'array' then kp.val else '[]'::jsonb end) a(v)
    ) s
  )
  select coalesce(array_agg(distinct kp.path order by kp.path), '{}') from kp
$f$;

create function pg_temp.mk_shape(p_id text, p_resp jsonb, p_expected text[])
returns jsonb
language sql
as $f$
  select pg_temp.mk(
    p_id, 'response has exactly the allowed fields',
    pg_temp.paths(p_resp) = (select coalesce(array_agg(distinct x order by x), '{}') from unnest(p_expected) x),
    format('extra %s, missing %s',
           (select array_agg(x) from unnest(pg_temp.paths(p_resp)) x where x <> all (p_expected)),
           (select array_agg(x) from unnest(p_expected) x where x <> all (pg_temp.paths(p_resp)))))
$f$;

create function pg_temp.mk_leak(p_id text, p_resp jsonb, p_forbidden text[])
returns jsonb
language sql
as $f$
  select pg_temp.mk(
    p_id, 'response contains no secret',
    not exists (select 1 from unnest(p_forbidden) m where position(m in p_resp::text) > 0),
    format('found %s', (select array_agg(m) from unnest(p_forbidden) m where position(m in p_resp::text) > 0)))
$f$;

-- Image ids / storage keys of a day's set, ordered by position.
create function pg_temp.set_ids(p_date date)
returns uuid[]
language sql
as $f$
  select coalesce(array_agg(d.image_id order by d.position), '{}')
  from public.daily_challenge_images d where d.challenge_date = p_date
$f$;

create function pg_temp.set_keys(p_date date)
returns jsonb
language sql
as $f$
  select coalesce(jsonb_agg(i.storage_key order by d.position), '[]'::jsonb)
  from public.daily_challenge_images d
  join public.images i on i.id = d.image_id
  where d.challenge_date = p_date
$f$;

create function pg_temp.img(p_n integer)
returns uuid
language sql
as $f$
  select ('51000000-0000-4000-8000-0000000000' || lpad(p_n::text, 2, '0'))::uuid
$f$;

-- Moves the clock forward for one round: its start and deadline into the past.
create function pg_temp.shift_round(p_round uuid, p_secs integer)
returns void
language sql
as $f$
  update public.rounds
  set started_at = started_at - make_interval(secs => p_secs),
      deadline_at = deadline_at - make_interval(secs => p_secs)
  where id = p_round
$f$;

-- Plays p_count rounds of a game (start_round + submit_guess) as an actor.
create function pg_temp.play_rounds(p_actor text, p_game uuid, p_count integer default 5,
                                    p_year integer default 1875,
                                    p_lat double precision default 12.3456789,
                                    p_lng double precision default 98.7654321)
returns jsonb
language plpgsql
as $f$
declare
  v_r jsonb;
  v_s jsonb := null;
  v_round uuid;
  v_img uuid;
  v_keys jsonb := '[]';
  v_imgs jsonb := '[]';
  v_i integer;
begin
  for v_i in 1..p_count loop
    v_r := pg_temp.call_as(p_actor, format('select public.start_round(%L)', p_game));
    if not (v_r->>'ok')::boolean then
      return jsonb_build_object('error', 'start_round ' || v_i || ': ' || pg_temp.err(v_r));
    end if;
    v_round := (v_r->'resp'->'round'->>'round_id')::uuid;
    v_keys := v_keys || to_jsonb(v_r->'resp'->'round'->'image'->>'storage_key');
    select r.image_id into v_img from public.rounds r where r.id = v_round;
    v_imgs := v_imgs || to_jsonb(v_img);
    v_s := pg_temp.call_as(p_actor, format('select public.submit_guess(%L, %s, %s, %s)',
                                           v_round, p_year, p_lat, p_lng));
    if not (v_s->>'ok')::boolean then
      return jsonb_build_object('error', 'submit_guess ' || v_i || ': ' || pg_temp.err(v_s));
    end if;
  end loop;
  return jsonb_build_object('keys', v_keys, 'image_ids', v_imgs, 'last', v_s->'resp');
end;
$f$;

-- Runs a statement as postgres plus an immediate constraint check; 'ok' or SQLSTATE.
create function pg_temp.try_sql(p_sql text)
returns text
language plpgsql
as $f$
begin
  begin
    execute p_sql;
    execute 'set constraints all immediate';
    execute 'set constraints all deferred';
    return 'ok';
  exception when others then
    return sqlstate;
  end;
end;
$f$;

-- Sets every fixture image n >= p_from (up to 15) to p_status.
create function pg_temp.set_status_from(p_from integer, p_status public.image_status)
returns void
language sql
as $f$
  update public.images set status = p_status
  where id::text like '51000000-0000-4000-8000-%'
    and right(id::text, 2)::int >= p_from
$f$;

do $do$
declare
  c_a uuid := '43000000-0000-4000-8000-00000000000a';
  c_b uuid := '43000000-0000-4000-8000-00000000000b';
  c_g uuid := '43000000-0000-4000-8000-00000000000c';
  c_ghost uuid := '43000000-0000-4000-8000-00000000000d';

  c_paths_start_daily constant text[] := array[
    'game_id', 'mode', 'status', 'daily_date', 'round_count', 'round_time_limit_seconds',
    'total_score', 'rounds_played', 'existing'];
  c_paths_status constant text[] := array[
    'daily_date', 'status', 'total_score', 'round_count', 'rounds', 'next_daily_starts_at', 'server_now'];
  c_paths_status_rounds constant text[] := array[
    'daily_date', 'status', 'total_score', 'round_count', 'rounds', 'next_daily_starts_at', 'server_now',
    'rounds[]', 'rounds[].round_number', 'rounds[].year_score', 'rounds[].location_score',
    'rounds[].round_score', 'rounds[].timed_out'];
  c_paths_game constant text[] := array[
    'game', 'game.game_id', 'game.status', 'game.total_score', 'game.rounds_played', 'game.round_count'];
  c_paths_round constant text[] := array[
    'round', 'round.round_id', 'round.round_number', 'round.started_at', 'round.deadline_at',
    'round.server_now', 'round.resumed', 'round.hints_revealed', 'round.hints_available',
    'round.hints', 'round.image', 'round.image.storage_key', 'round.image.kind',
    'round.image.width', 'round.image.height'];
  c_paths_submit constant text[] := array[
    'round_id', 'round_number', 'timed_out', 'guess', 'guess.year', 'guess.lat', 'guess.lng',
    'score', 'score.year_score', 'score.location_score', 'score.hint_penalty', 'score.round_score',
    'score.year_error', 'score.distance_km', 'score.distance_scale_km',
    'answer', 'answer.year_min', 'answer.year_max', 'answer.lat', 'answer.lng',
    'answer.acceptance_radius_km', 'answer.location_label_tr', 'answer.location_label_en',
    'answer.result_title_tr', 'answer.result_title_en', 'answer.source_url', 'answer.author',
    'answer.license', 'answer.ai_model', 'answer.ai_generated_on',
    'game', 'game.game_id', 'game.status', 'game.total_score', 'game.rounds_played', 'game.round_count',
    -- A11.1: the closed round also carries all hints and the story (null here)
    'hints', 'hints[]', 'hints[].position', 'hints[].title_tr', 'hints[].title_en',
    'hints[].body_tr', 'hints[].body_en', 'story'];
  c_markers constant text[] := array[
    'A33SECRET', 'A33HINT', 'A33PROMPT', 'A33INTERNAL', '12.3456789', '98.7654321'];

  v_today date;
  v_yday date;
  v_tz text;
  v_zone text;
  v_checks jsonb := '[]';
  v_step text := 'fixtures';
  v_r jsonb;
  v_r2 jsonb;
  v_s jsonb;
  v_p jsonb;
  v_pb jsonb;
  v_game uuid;
  v_game_b uuid;
  v_round uuid;
  v_round2 uuid;
  v_set uuid[];
  v_set2 uuid[];
  v_keys jsonb;
  v_n bigint;
  v_m bigint;
  v_i integer;
  v_ok boolean;
  v_forb text[];
  v_score record;
  v_score_region record;
  v_expected jsonb;
  v_upd text;
  v_report text := '';
  v_passed int := 0;
  v_failed int := 0;
  c record;
begin
  -- =========================================================================
  -- Fixtures (as postgres)
  -- =========================================================================
  begin
    insert into auth.users (id, aud, role, email)
    values
      (c_a, 'authenticated', 'authenticated', 'a3-3-user-a@example.invalid'),
      (c_b, 'authenticated', 'authenticated', 'a3-3-user-b@example.invalid'),
      (c_g, 'authenticated', 'authenticated', null);

    v_today := private.daily_date_at(now());
    v_yday := v_today - 1;

    -- A deterministic pool: no daily rows, no other published image.
    delete from public.games where mode = 'daily';
    delete from public.daily_challenge_images;
    delete from public.daily_challenges;
    update public.images set status = 'draft' where status <> 'draft';

    insert into public.eras (id, sort_order, is_active) values ('a33_era', 951, true);
    insert into public.regions (id, sort_order, is_active, scoring_scale_km)
    values ('a33_region', 951, true, 200);

    insert into public.images
      (id, kind, status, era_id, region_id, country_code, storage_key, width, height, internal_title)
    select pg_temp.img(n), 'real'::public.image_kind, 'published'::public.image_status, 'a33_era', 'a33_region', 'MM',
           md5('a33-test-img-' || n) || '.webp', 1600, 1000 + n, 'A33INTERNAL title ' || n
    from generate_series(1, 15) n;

    insert into public.image_answers
      (image_id, kind, year_min, year_max, lat, lng, acceptance_radius_km,
       location_label_tr, location_label_en, result_title_tr, result_title_en,
       source_url, author, license, ai_prompt)
    select i.id, i.kind, 1873, 1877, 12.3456789, 98.7654321, 7.25,
           'A33SECRET loc tr', 'A33SECRET loc en', 'A33SECRET title tr', 'A33SECRET title en',
           'https://example.org/A33SECRET/' || i.height, 'A33SECRET author', 'A33SECRET license', null
    from public.images i
    where i.id::text like '51000000-0000-4000-8000-%';

    insert into public.image_hints (image_id, position, title_tr, title_en, body_tr, body_en)
    select i.id, p, 'A33HINT' || p || ' title tr', 'A33HINT' || p || ' title en',
           'A33HINT' || p || ' body tr', 'A33HINT' || p || ' body en'
    from public.images i
    cross join generate_series(1, 3) p
    where i.id::text like '51000000-0000-4000-8000-%';

    -- Past daily sets: D-5 = images 1-5, D-3 = images 6-10.
    insert into public.daily_challenges (challenge_date) values (v_today - 5), (v_today - 3);
    insert into public.daily_challenge_images (challenge_date, position, image_id)
    select v_today - 5, n, pg_temp.img(n) from generate_series(1, 5) n;
    insert into public.daily_challenge_images (challenge_date, position, image_id)
    select v_today - 3, n - 5, pg_temp.img(n) from generate_series(6, 10) n;

    set constraints all immediate;
    set constraints all deferred;   -- back to the production behaviour (checked at commit)
  exception when others then
    raise exception 'Fixture error (%): % (%)', v_step, sqlerrm, sqlstate;
  end;

  -- =========================================================================
  -- T1 date function (pure): Istanbul boundaries, any session TimeZone
  -- =========================================================================
  begin
    v_step := 'T1';
    v_tz := current_setting('TimeZone');
    foreach v_zone in array array[v_tz, 'America/Los_Angeles', 'Pacific/Kiritimati', 'UTC']
    loop
      perform set_config('TimeZone', v_zone, true);
      v_ok := private.daily_date_at(timestamptz '2026-11-16 23:59:59+03') = date '2026-11-16'
          and private.daily_date_at(timestamptz '2026-11-17 00:00:00+03') = date '2026-11-17'
          and private.daily_date_at(timestamptz '2026-11-16 20:59:59+00') = date '2026-11-16'
          and private.daily_date_at(timestamptz '2026-11-16 21:00:00+00') = date '2026-11-17'
          -- UTC date is still the 16th, the Istanbul date is already the 17th
          and private.daily_date_at(timestamptz '2026-11-16 22:30:00+00') = date '2026-11-17'
          and private.daily_date_at(timestamptz '2026-12-31 21:00:00+00') = date '2027-01-01'
          and private.daily_date_at(timestamptz '2026-07-01 20:59:59+00') = date '2026-07-01'
          and private.daily_date_at(timestamptz '2026-07-01 21:00:00+00') = date '2026-07-02'
          and private.daily_next_start(date '2026-11-16') = timestamptz '2026-11-16 21:00:00+00'
          and private.daily_next_start(date '2026-12-31') = timestamptz '2026-12-31 21:00:00+00'
          and private.daily_date_at(private.daily_next_start(date '2026-11-16')) = date '2026-11-17'
          and private.daily_date_at(private.daily_next_start(date '2026-11-16') - interval '1 second')
              = date '2026-11-16';
      v_checks := v_checks || pg_temp.mk('T1.' || v_zone, 'Istanbul date and next start with TimeZone ' || v_zone, v_ok);
    end loop;
    perform set_config('TimeZone', v_tz, true);
    v_checks := v_checks || pg_temp.mk('T1.const', 'round time limit is 120 s and world scale 1500',
      private.daily_round_time_limit_seconds() = 120 and private.world_scoring_scale_km() = 1500);
    raise exception using errcode = 'P0001', message = '__a33_done__';
  exception when others then
    if sqlerrm <> '__a33_done__' then
      v_checks := v_checks || pg_temp.mk('T1', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T2 first start builds the day's set (never-used images first)
  -- =========================================================================
  begin
    v_step := 'T2 start';
    v_checks := v_checks || pg_temp.mk('T2.00', 'no set and no daily game before the first start',
      not exists (select 1 from public.daily_challenges where challenge_date = v_today)
      and not exists (select 1 from public.games where mode = 'daily'));

    v_r := pg_temp.call_as('A', 'select public.start_daily_game()');
    v_checks := v_checks || pg_temp.mk('T2.01', 'start_daily_game succeeds for A', pg_temp.err(v_r) = 'ok', pg_temp.err(v_r));
    v_s := v_r->'resp';
    v_game := (v_s->>'game_id')::uuid;
    v_checks := v_checks || pg_temp.mk_shape('T2.02', v_s, c_paths_start_daily);
    v_checks := v_checks || pg_temp.mk_leak('T2.03', v_s, c_markers);
    v_checks := v_checks || pg_temp.mk('T2.04', 'values: daily, in progress, today, 5 rounds, 120 s, score 0, new game',
      v_s->>'mode' = 'daily' and v_s->>'status' = 'in_progress'
      and (v_s->>'daily_date')::date = v_today
      and (v_s->>'round_count')::int = 5 and (v_s->>'round_time_limit_seconds')::int = 120
      and (v_s->>'total_score')::int = 0 and (v_s->>'rounds_played')::int = 0
      and (v_s->>'existing')::boolean = false, v_s::text);

    select count(*) into v_n from public.daily_challenges where challenge_date = v_today;
    v_set := pg_temp.set_ids(v_today);
    v_checks := v_checks || pg_temp.mk('T2.05', 'exactly one set of 5 images, positions 1..5, all published',
      v_n = 1 and cardinality(v_set) = 5
      and (select array_agg(d.position order by d.position) from public.daily_challenge_images d
           where d.challenge_date = v_today) = array[1, 2, 3, 4, 5]::smallint[]
      and not exists (select 1 from public.images i where i.id = any (v_set) and i.status <> 'published'),
      format('%s sets, %s images', v_n, cardinality(v_set)));
    v_checks := v_checks || pg_temp.mk('T2.06', 'never-used images (11-15) are chosen before images used in past dailies',
      (select array_agg(x order by x) from unnest(v_set) x)
        = (select array_agg(pg_temp.img(n) order by pg_temp.img(n)) from generate_series(11, 15) n),
      v_set::text);
    v_checks := v_checks || pg_temp.mk('T2.07', 'game row: A, daily, today, 120 s, in progress, exactly one',
      (select count(*) from public.games g
       where g.user_id = c_a and g.mode = 'daily' and g.daily_date = v_today
         and g.round_time_limit_seconds = 120 and g.status = 'in_progress'
         and g.filter_region_id is null and g.filter_kind is null) = 1
      and (select count(*) from public.games where mode = 'daily') = 1);

    raise exception using errcode = 'P0001', message = '__a33_done__';
  exception when others then
    if sqlerrm <> '__a33_done__' then
      v_checks := v_checks || pg_temp.mk('T2', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T3 two users: same 5 images in the same order; set built once; play
  --    through; one attempt per day
  -- =========================================================================
  begin
    v_step := 'T3 starts';
    v_r := pg_temp.call_as('A', 'select public.start_daily_game()');
    v_r2 := pg_temp.call_as('B', 'select public.start_daily_game()');
    v_game := (v_r->'resp'->>'game_id')::uuid;
    v_game_b := (v_r2->'resp'->>'game_id')::uuid;
    v_checks := v_checks || pg_temp.mk('T3.01', 'A and B both start, different games',
      pg_temp.err(v_r) = 'ok' and pg_temp.err(v_r2) = 'ok' and v_game <> v_game_b,
      pg_temp.err(v_r) || ' / ' || pg_temp.err(v_r2));
    v_checks := v_checks || pg_temp.mk('T3.02', 'the set exists exactly once (one challenge row, 5 images)',
      (select count(*) from public.daily_challenges where challenge_date = v_today) = 1
      and (select count(*) from public.daily_challenge_images where challenge_date = v_today) = 5);
    v_set := pg_temp.set_ids(v_today);
    perform private.ensure_daily_challenge(v_today);
    perform private.try_ensure_daily_challenge(v_today);
    perform private.build_daily_challenge(v_today);
    v_checks := v_checks || pg_temp.mk('T3.03', 'direct ensure / try_ensure / build calls change nothing',
      (select count(*) from public.daily_challenges where challenge_date = v_today) = 1
      and pg_temp.set_ids(v_today) = v_set);

    v_step := 'T3 play A';
    v_p := pg_temp.play_rounds('A', v_game);
    v_step := 'T3 play B';
    v_pb := pg_temp.play_rounds('B', v_game_b);
    v_keys := pg_temp.set_keys(v_today);
    v_checks := v_checks || pg_temp.mk('T3.04', 'A plays the 5 images of the set in set order',
      v_p->'keys' = v_keys, coalesce(v_p->>'error', v_p->>'keys'));
    v_checks := v_checks || pg_temp.mk('T3.05', 'B gets the same 5 images in the same order',
      v_pb->'keys' = v_keys, coalesce(v_pb->>'error', v_pb->>'keys'));
    v_checks := v_checks || pg_temp.mk_shape('T3.06', v_p->'last', c_paths_submit);
    v_checks := v_checks || pg_temp.mk('T3.07', 'game completes after round 5 with 50000 points (no hint penalty)',
      v_p->'last'->'game'->>'status' = 'completed' and (v_p->'last'->'game'->>'total_score')::int = 50000
      and (v_p->'last'->'game'->>'rounds_played')::int = 5
      and exists (select 1 from public.games g where g.id = v_game and g.status = 'completed'
                  and g.total_score = 50000 and g.finished_at is not null),
      (v_p->'last'->'game')::text);

    v_step := 'T3 second start';
    v_r := pg_temp.call_as('A', 'select public.start_daily_game()');
    v_s := v_r->'resp';
    v_checks := v_checks || pg_temp.mk('T3.08', 'a finished day: start_daily_game returns the finished game, no new game',
      pg_temp.err(v_r) = 'ok' and (v_s->>'game_id')::uuid = v_game and (v_s->>'existing')::boolean
      and v_s->>'status' = 'completed' and (v_s->>'total_score')::int = 50000
      and (v_s->>'rounds_played')::int = 5
      and (select count(*) from public.games g where g.user_id = c_a and g.mode = 'daily') = 1,
      v_s::text);
    v_r := pg_temp.call_as('A', format('select public.start_round(%L)', v_game));
    v_checks := v_checks || pg_temp.mk('T3.09', 'start_round on the finished daily game -> game_finished',
      pg_temp.err(v_r) = '55000:game_finished', pg_temp.err(v_r));
    raise exception using errcode = 'P0001', message = '__a33_done__';
  exception when others then
    if sqlerrm <> '__a33_done__' then
      v_checks := v_checks || pg_temp.mk('T3', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T4 second start in the middle of a game: same game, round resumes
  -- =========================================================================
  begin
    v_step := 'T4';
    v_r := pg_temp.call_as('A', 'select public.start_daily_game()');
    v_game := (v_r->'resp'->>'game_id')::uuid;
    v_r := pg_temp.call_as('A', format('select public.start_round(%L)', v_game));
    v_round := (v_r->'resp'->'round'->>'round_id')::uuid;
    v_checks := v_checks || pg_temp.mk_shape('T4.01', v_r->'resp', c_paths_game || c_paths_round);
    v_checks := v_checks || pg_temp.mk_leak('T4.02', v_r->'resp', c_markers);
    v_checks := v_checks || pg_temp.mk('T4.03', 'round 1 of a daily game: 120 s deadline, no hints available, not resumed',
      (v_r->'resp'->'round'->>'round_number')::int = 1
      and (v_r->'resp'->'round'->>'deadline_at')::timestamptz - (v_r->'resp'->'round'->>'started_at')::timestamptz
          = interval '120 seconds'
      and (v_r->'resp'->'round'->>'hints_available')::int = 0
      and (v_r->'resp'->'round'->>'hints_revealed')::int = 0
      and (v_r->'resp'->'round'->>'resumed')::boolean = false
      and v_r->'resp'->'round'->>'started_at' is not null,
      (v_r->'resp'->'round')::text);

    v_r := pg_temp.call_as('A', 'select public.start_daily_game()');
    v_checks := v_checks || pg_temp.mk('T4.04', 'second start_daily_game mid-game: same game, existing, in progress',
      (v_r->'resp'->>'game_id')::uuid = v_game and (v_r->'resp'->>'existing')::boolean
      and v_r->'resp'->>'status' = 'in_progress' and (v_r->'resp'->>'rounds_played')::int = 0);
    v_r := pg_temp.call_as('A', format('select public.start_round(%L)', v_game));
    v_checks := v_checks || pg_temp.mk('T4.05', 'start_round resumes the same open round',
      (v_r->'resp'->'round'->>'round_id')::uuid = v_round and (v_r->'resp'->'round'->>'resumed')::boolean
      and (select count(*) from public.rounds where game_id = v_game) = 1);

    v_r := pg_temp.call_as('A', format('select public.submit_guess(%L, 1875, 12.3456789, 98.7654321)', v_round));
    v_r := pg_temp.call_as('A', 'select public.start_daily_game()');
    v_checks := v_checks || pg_temp.mk('T4.06', 'after one guess: rounds_played 1, total 10000, still the same game',
      (v_r->'resp'->>'game_id')::uuid = v_game and (v_r->'resp'->>'rounds_played')::int = 1
      and (v_r->'resp'->>'total_score')::int = 10000 and v_r->'resp'->>'status' = 'in_progress');
    v_checks := v_checks || pg_temp.mk('T4.07', 'one set, one game of A',
      (select count(*) from public.daily_challenges where challenge_date = v_today) = 1
      and (select count(*) from public.games where user_id = c_a and mode = 'daily') = 1);

    -- the unique index is the backstop for one attempt per user and day
    v_checks := v_checks || pg_temp.mk('T4.08', 'a second daily game row for the same user and day violates the unique index',
      pg_temp.try_sql(format(
        'insert into public.games (user_id, mode, daily_date, round_time_limit_seconds) values (%L, ''daily'', %L, 120)',
        c_a, v_today)) = '23505');
    raise exception using errcode = 'P0001', message = '__a33_done__';
  exception when others then
    if sqlerrm <> '__a33_done__' then
      v_checks := v_checks || pg_temp.mk('T4', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T5 no hints in the Daily Challenge
  -- =========================================================================
  begin
    v_step := 'T5';
    v_r := pg_temp.call_as('A', 'select public.start_daily_game()');
    v_game := (v_r->'resp'->>'game_id')::uuid;
    v_r := pg_temp.call_as('A', format('select public.start_round(%L)', v_game));
    v_round := (v_r->'resp'->'round'->>'round_id')::uuid;
    v_r := pg_temp.call_as('A', format('select public.reveal_hint(%L)', v_round));
    v_checks := v_checks || pg_temp.mk('T5.01', 'reveal_hint in a daily round -> 55000 hints_disabled (no detail/hint)',
      pg_temp.err(v_r) = '55000:hints_disabled', pg_temp.err(v_r));
    v_r := pg_temp.call_as('A', format('select public.reveal_hint(%L)', v_round));
    v_checks := v_checks || pg_temp.mk('T5.02', 'repeated call: same code, hints_revealed stays 0',
      pg_temp.err(v_r) = '55000:hints_disabled'
      and (select hints_revealed from public.rounds where id = v_round) = 0);
    v_r := pg_temp.call_as('B', format('select public.reveal_hint(%L)', v_round));
    v_checks := v_checks || pg_temp.mk('T5.03', 'B on A''s daily round: round_not_found, not hints_disabled',
      pg_temp.err(v_r) = 'P0002:round_not_found', pg_temp.err(v_r));
    v_r := pg_temp.call_as('A', format('select public.submit_guess(%L, 1875, 12.3456789, 98.7654321)', v_round));
    v_checks := v_checks || pg_temp.mk('T5.04', 'guess after the refused hint: 10000 points, hint penalty 0',
      (v_r->'resp'->'score'->>'round_score')::int = 10000 and (v_r->'resp'->'score'->>'hint_penalty')::int = 0
      and (select hints_used from public.guesses where round_id = v_round) = 0, pg_temp.err(v_r));
    raise exception using errcode = 'P0001', message = '__a33_done__';
  exception when others then
    if sqlerrm <> '__a33_done__' then
      v_checks := v_checks || pg_temp.mk('T5', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T6 time: 120 s, 3 s grace, timed-out guess, empty guess, abandoned round
  -- =========================================================================
  begin
    v_step := 'T6 round 1';
    v_r := pg_temp.call_as('A', 'select public.start_daily_game()');
    v_game := (v_r->'resp'->>'game_id')::uuid;
    v_r := pg_temp.call_as('A', format('select public.start_round(%L)', v_game));
    v_round := (v_r->'resp'->'round'->>'round_id')::uuid;
    v_checks := v_checks || pg_temp.mk('T6.01', 'deadline = started_at + 120 s (server time)',
      exists (select 1 from public.rounds r where r.id = v_round and r.started_at = now()
              and r.deadline_at = r.started_at + interval '120 seconds'));
    v_r := pg_temp.call_as('A', format('select public.submit_guess(%L, null, null, null)', v_round));
    v_checks := v_checks || pg_temp.mk('T6.02', 'empty guess before the deadline -> guess_incomplete',
      pg_temp.err(v_r) = '22023:guess_incomplete', pg_temp.err(v_r));
    perform pg_temp.shift_round(v_round, 122);   -- now = deadline + 2 s: inside the grace
    v_r := pg_temp.call_as('A', format('select public.submit_guess(%L, 1875, 12.3456789, 98.7654321)', v_round));
    v_checks := v_checks || pg_temp.mk('T6.03', 'guess 2 s after the deadline is still scored (3 s grace)',
      pg_temp.err(v_r) = 'ok' and (v_r->'resp'->>'timed_out')::boolean = false
      and (v_r->'resp'->'score'->>'round_score')::int = 10000, pg_temp.err(v_r));

    v_step := 'T6 round 2';
    v_r := pg_temp.call_as('A', format('select public.start_round(%L)', v_game));
    v_round := (v_r->'resp'->'round'->>'round_id')::uuid;
    perform pg_temp.shift_round(v_round, 124);   -- now = deadline + 4 s: too late
    v_r := pg_temp.call_as('A', format('select public.submit_guess(%L, 1875, 12.3456789, 98.7654321)', v_round));
    v_checks := v_checks || pg_temp.mk('T6.04', 'guess 4 s after the deadline: timed out, 0 points, guess values dropped, answer shown',
      pg_temp.err(v_r) = 'ok' and (v_r->'resp'->>'timed_out')::boolean
      and (v_r->'resp'->'score'->>'round_score')::int = 0
      and jsonb_typeof(v_r->'resp'->'guess'->'year') = 'null'
      and jsonb_typeof(v_r->'resp'->'guess'->'lat') = 'null'
      and v_r->'resp'->'answer'->>'year_min' is not null
      and exists (select 1 from public.guesses gs where gs.round_id = v_round and gs.timed_out
                  and gs.guessed_year is null and gs.round_score = 0), v_r::text);

    v_step := 'T6 round 3';
    v_r := pg_temp.call_as('A', format('select public.start_round(%L)', v_game));
    v_round := (v_r->'resp'->'round'->>'round_id')::uuid;
    perform pg_temp.shift_round(v_round, 130);
    v_r := pg_temp.call_as('A', format('select public.submit_guess(%L, null, null, null)', v_round));
    v_checks := v_checks || pg_temp.mk('T6.05', 'empty guess after the deadline is accepted as timed out',
      pg_temp.err(v_r) = 'ok' and (v_r->'resp'->>'timed_out')::boolean
      and (v_r->'resp'->'score'->>'round_score')::int = 0, pg_temp.err(v_r));

    v_step := 'T6 round 4 abandoned';
    v_r := pg_temp.call_as('A', format('select public.start_round(%L)', v_game));
    v_round := (v_r->'resp'->'round'->>'round_id')::uuid;
    perform pg_temp.shift_round(v_round, 200);
    v_r := pg_temp.call_as('A', format('select public.start_round(%L)', v_game));
    v_checks := v_checks || pg_temp.mk('T6.06', 'abandoned expired round 4 is closed with 0 points and round 5 starts',
      pg_temp.err(v_r) = 'ok' and (v_r->'resp'->'round'->>'round_number')::int = 5
      and (v_r->'resp'->'round'->>'resumed')::boolean = false
      and exists (select 1 from public.guesses gs where gs.round_id = v_round and gs.timed_out and gs.round_score = 0),
      pg_temp.err(v_r));

    v_step := 'T6 round 5 abandoned';
    v_round := (v_r->'resp'->'round'->>'round_id')::uuid;
    perform pg_temp.shift_round(v_round, 500);
    v_r := pg_temp.call_as('A', format('select public.start_round(%L)', v_game));
    v_checks := v_checks || pg_temp.mk('T6.07', 'abandoned last round: game completes with total 10000, round is null',
      pg_temp.err(v_r) = 'ok' and jsonb_typeof(v_r->'resp'->'round') = 'null'
      and v_r->'resp'->'game'->>'status' = 'completed' and (v_r->'resp'->'game'->>'total_score')::int = 10000,
      v_r::text);
    v_r := pg_temp.call_as('A', 'select public.get_daily_status()');
    v_checks := v_checks || pg_temp.mk('T6.08', 'status afterwards: completed, 10000, timed-out rounds flagged',
      v_r->'resp'->>'status' = 'completed' and (v_r->'resp'->>'total_score')::int = 10000
      and (select count(*) from jsonb_array_elements(v_r->'resp'->'rounds') e
           where (e->>'timed_out')::boolean) = 4
      and jsonb_array_length(v_r->'resp'->'rounds') = 5, v_r::text);
    raise exception using errcode = 'P0001', message = '__a33_done__';
  exception when others then
    if sqlerrm <> '__a33_done__' then
      v_checks := v_checks || pg_temp.mk('T6', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T7 location scale is the world scale (D = 1500)
  -- =========================================================================
  begin
    v_step := 'T7';
    v_r := pg_temp.call_as('A', 'select public.start_daily_game()');
    v_game := (v_r->'resp'->>'game_id')::uuid;
    v_r := pg_temp.call_as('A', format('select public.start_round(%L)', v_game));
    v_round := (v_r->'resp'->'round'->>'round_id')::uuid;
    -- ~555 km north of the answer, year 1900 (23 years after the range)
    v_r := pg_temp.call_as('A', format('select public.submit_guess(%L, 1900, 17.3456789, 98.7654321)', v_round));
    select * into v_score
    from private.score_round_with_scale(1873, 1877, 12.3456789, 98.7654321, 7.25,
                                        1900, 17.3456789, 98.7654321, 0, 1500);
    select * into v_score_region
    from private.score_round_with_scale(1873, 1877, 12.3456789, 98.7654321, 7.25,
                                        1900, 17.3456789, 98.7654321, 0, 200);
    v_checks := v_checks || pg_temp.mk('T7.01', 'distance_scale_km is 1500 (the region fixture''s own 200 is not used)',
      (v_r->'resp'->'score'->>'distance_scale_km')::float8 = 1500, v_r->'resp'->'score'->>'distance_scale_km');
    v_checks := v_checks || pg_temp.mk('T7.02', 'scores equal score_round_with_scale(..., 1500) and differ from D = 200',
      (v_r->'resp'->'score'->>'year_score')::int = v_score.year_score
      and (v_r->'resp'->'score'->>'location_score')::int = v_score.location_score
      and (v_r->'resp'->'score'->>'round_score')::int = v_score.total_score
      and v_score.location_score <> v_score_region.location_score
      and (v_r->'resp'->'score'->>'hint_penalty')::int = 0,
      format('response %s, expected %s/%s', v_r->'resp'->'score', v_score.year_score, v_score.location_score));
    raise exception using errcode = 'P0001', message = '__a33_done__';
  exception when others then
    if sqlerrm <> '__a33_done__' then
      v_checks := v_checks || pg_temp.mk('T7', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T8 not enough never-used images: complete with the longest unused
  -- =========================================================================
  begin
    v_step := 'T8';
    perform pg_temp.set_status_from(14, 'draft');   -- never used and published: 11, 12, 13
    v_r := pg_temp.call_as('A', 'select public.start_daily_game()');
    v_set := pg_temp.set_ids(v_today);
    v_checks := v_checks || pg_temp.mk('T8.01', 'start succeeds with 13 published images', pg_temp.err(v_r) = 'ok', pg_temp.err(v_r));
    v_checks := v_checks || pg_temp.mk('T8.02', 'set = the 3 never-used images + 2 of the oldest-used (D-5: 1-5), none of D-3 (6-10)',
      cardinality(v_set) = 5
      and pg_temp.img(11) = any (v_set) and pg_temp.img(12) = any (v_set) and pg_temp.img(13) = any (v_set)
      and (select count(*) from unnest(v_set) x
           where x in (select pg_temp.img(n) from generate_series(1, 5) n)) = 2
      and not exists (select 1 from unnest(v_set) x
                      where x in (select pg_temp.img(n) from generate_series(6, 10) n)),
      v_set::text);
    raise exception using errcode = 'P0001', message = '__a33_done__';
  exception when others then
    if sqlerrm <> '__a33_done__' then
      v_checks := v_checks || pg_temp.mk('T8', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T9 today's daily images are not in Free Play (count and selection);
  --    older days' images are
  -- =========================================================================
  begin
    v_step := 'T9';
    v_r := pg_temp.call_as('A', 'select public.start_daily_game()');
    v_set := pg_temp.set_ids(v_today);
    -- yesterday had a daily too (images 1-5): they must stay available
    insert into public.daily_challenges (challenge_date) values (v_yday);
    insert into public.daily_challenge_images (challenge_date, position, image_id)
    select v_yday, n, pg_temp.img(n) from generate_series(1, 5) n;
    set constraints all immediate;
    set constraints all deferred;   -- back to the production behaviour (checked at commit)

    v_r := pg_temp.call_as('B', 'select public.count_free_game_images(null, ''a33_region'', null)');
    v_checks := v_checks || pg_temp.mk('T9.01', 'count excludes today''s 5 daily images, includes yesterday''s and older (15 - 5 = 10)',
      pg_temp.err(v_r) = 'ok' and (v_r->'resp'->>'count')::int = 10 and (v_r->'resp'->>'enough')::boolean,
      v_r::text);
    select count(*) into v_n
    from private.free_filter_images(null, 'a33_region', null) f(id) where f.id = any (v_set);
    v_checks := v_checks || pg_temp.mk('T9.02', 'free_filter_images contains none of today''s set', v_n = 0);

    v_r := pg_temp.call_as('B', 'select public.create_free_game(null, ''a33_region'', null, null)');
    v_game_b := (v_r->'resp'->>'game_id')::uuid;
    v_p := pg_temp.play_rounds('B', v_game_b);
    v_checks := v_checks || pg_temp.mk('T9.03', 'a full Free Play game never shows an image of today''s set',
      v_p->>'error' is null
      and not exists (select 1 from jsonb_array_elements_text(v_p->'image_ids') x where x::uuid = any (v_set)),
      coalesce(v_p->>'error', v_p->>'image_ids'));

    -- exactly 5 left: only the older days' images 1-5 (images 6-10 -> draft)
    perform pg_temp.set_status_from(6, 'draft');
    perform pg_temp.set_status_from(11, 'published');
    -- today's set is 11-15 (published again); free-eligible: 1-5 only
    v_r := pg_temp.call_as('B', 'select public.count_free_game_images(null, ''a33_region'', null)');
    v_checks := v_checks || pg_temp.mk('T9.04', 'with 1-5 and today''s 11-15 published, only 1-5 count',
      (v_r->'resp'->>'count')::int = 5, v_r::text);
    raise exception using errcode = 'P0001', message = '__a33_done__';
  exception when others then
    if sqlerrm <> '__a33_done__' then
      v_checks := v_checks || pg_temp.mk('T9', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T10 Free Play fixes today's set first (count / create / start_round), and
  --     a missing set never breaks Free Play
  -- =========================================================================
  -- T10a count
  begin
    v_step := 'T10a';
    v_checks := v_checks || pg_temp.mk('T10a.00', 'no set for today yet',
      not exists (select 1 from public.daily_challenges where challenge_date = v_today));
    v_r := pg_temp.call_as('B', 'select public.count_free_game_images(null, ''a33_region'', null)');
    v_set := pg_temp.set_ids(v_today);
    v_checks := v_checks || pg_temp.mk('T10a.01', 'count_free_game_images builds today''s set (5 images) and counts the rest',
      pg_temp.err(v_r) = 'ok' and cardinality(v_set) = 5 and (v_r->'resp'->>'count')::int = 10,
      v_r::text || ' set ' || v_set::text);
    raise exception using errcode = 'P0001', message = '__a33_done__';
  exception when others then
    if sqlerrm <> '__a33_done__' then
      v_checks := v_checks || pg_temp.mk('T10a', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- T10b create_free_game
  begin
    v_step := 'T10b';
    v_r := pg_temp.call_as('B', 'select public.create_free_game(null, ''a33_region'', null, null)');
    v_set := pg_temp.set_ids(v_today);
    v_game_b := (v_r->'resp'->>'game_id')::uuid;
    v_checks := v_checks || pg_temp.mk('T10b.01', 'create_free_game builds today''s set',
      pg_temp.err(v_r) = 'ok' and cardinality(v_set) = 5, pg_temp.err(v_r));
    v_p := pg_temp.play_rounds('B', v_game_b);
    v_checks := v_checks || pg_temp.mk('T10b.02', 'the game''s 5 images are all outside the set',
      v_p->>'error' is null
      and not exists (select 1 from jsonb_array_elements_text(v_p->'image_ids') x where x::uuid = any (v_set)),
      coalesce(v_p->>'error', v_p->>'image_ids'));
    raise exception using errcode = 'P0001', message = '__a33_done__';
  exception when others then
    if sqlerrm <> '__a33_done__' then
      v_checks := v_checks || pg_temp.mk('T10b', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- T10c start_round only (game row inserted directly, no create_free_game)
  begin
    v_step := 'T10c';
    v_game_b := '44000000-0000-4000-8000-000000000001';
    insert into public.games (id, user_id, mode, filter_region_id) values (v_game_b, c_b, 'free', 'a33_region');
    v_checks := v_checks || pg_temp.mk('T10c.00', 'no set for today yet',
      not exists (select 1 from public.daily_challenges where challenge_date = v_today));
    v_p := pg_temp.play_rounds('B', v_game_b);
    v_set := pg_temp.set_ids(v_today);
    v_checks := v_checks || pg_temp.mk('T10c.01', 'start_round builds today''s set before choosing; no chosen image is in it',
      v_p->>'error' is null and cardinality(v_set) = 5
      and not exists (select 1 from jsonb_array_elements_text(v_p->'image_ids') x where x::uuid = any (v_set)),
      coalesce(v_p->>'error', v_p->>'image_ids') || ' set ' || v_set::text);
    raise exception using errcode = 'P0001', message = '__a33_done__';
  exception when others then
    if sqlerrm <> '__a33_done__' then
      v_checks := v_checks || pg_temp.mk('T10c', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- T10d fewer than 5 published images: Free Play fails only with not_enough_images
  begin
    v_step := 'T10d';
    perform pg_temp.set_status_from(5, 'draft');   -- published: 1-4
    v_game_b := '44000000-0000-4000-8000-000000000002';
    insert into public.games (id, user_id, mode, filter_region_id) values (v_game_b, c_b, 'free', 'a33_region');
    v_r := pg_temp.call_as('B', 'select public.count_free_game_images(null, ''a33_region'', null)');
    v_checks := v_checks || pg_temp.mk('T10d.01', 'count works with 4 published images: 4, not enough',
      pg_temp.err(v_r) = 'ok' and (v_r->'resp'->>'count')::int = 4 and not (v_r->'resp'->>'enough')::boolean,
      v_r::text);
    v_r := pg_temp.call_as('B', 'select public.create_free_game(null, ''a33_region'', null, null)');
    v_checks := v_checks || pg_temp.mk('T10d.02', 'create_free_game -> only not_enough_images',
      pg_temp.err(v_r) = '55000:not_enough_images', pg_temp.err(v_r));
    v_p := pg_temp.play_rounds('B', v_game_b);
    v_checks := v_checks || pg_temp.mk('T10d.03', 'start_round works for rounds 1-4 and fails only with not_enough_images in round 5',
      v_p->>'error' = 'start_round 5: 55000:not_enough_images', coalesce(v_p->>'error', 'no error'));
    v_checks := v_checks || pg_temp.mk('T10d.04', 'no daily set was written',
      not exists (select 1 from public.daily_challenges where challenge_date = v_today));
    raise exception using errcode = 'P0001', message = '__a33_done__';
  exception when others then
    if sqlerrm <> '__a33_done__' then
      v_checks := v_checks || pg_temp.mk('T10d', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- T10e the set built by Free Play is the one Daily uses afterwards
  begin
    v_step := 'T10e';
    v_r := pg_temp.call_as('B', 'select public.create_free_game(null, ''a33_region'', null, null)');
    v_set := pg_temp.set_ids(v_today);
    v_keys := pg_temp.set_keys(v_today);
    v_r2 := pg_temp.call_as('A', 'select public.start_daily_game()');
    v_game := (v_r2->'resp'->>'game_id')::uuid;
    v_set2 := pg_temp.set_ids(v_today);
    v_p := pg_temp.play_rounds('A', v_game);
    v_checks := v_checks || pg_temp.mk('T10e.01', 'daily start after Free Play keeps the same set and plays it in order',
      cardinality(v_set) = 5 and v_set = v_set2 and v_p->'keys' = v_keys
      and (select count(*) from public.daily_challenges where challenge_date = v_today) = 1,
      coalesce(v_p->>'error', v_p->>'keys'));
    raise exception using errcode = 'P0001', message = '__a33_done__';
  exception when others then
    if sqlerrm <> '__a33_done__' then
      v_checks := v_checks || pg_temp.mk('T10e', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T11 get_daily_status: states, exact key set, no answer/image data
  -- =========================================================================
  begin
    v_step := 'T11 not started';
    v_r := pg_temp.call_as('A', 'select public.get_daily_status()');
    v_s := v_r->'resp';
    v_checks := v_checks || pg_temp.mk_shape('T11.01', v_s, c_paths_status);
    v_checks := v_checks || pg_temp.mk('T11.02', 'not_started: today, score 0, no rounds, next start = Istanbul midnight, server_now',
      pg_temp.err(v_r) = 'ok' and v_s->>'status' = 'not_started' and (v_s->>'daily_date')::date = v_today
      and (v_s->>'total_score')::int = 0 and (v_s->>'round_count')::int = 5
      and jsonb_array_length(v_s->'rounds') = 0
      and (v_s->>'next_daily_starts_at')::timestamptz = private.daily_next_start(v_today)
      and (v_s->>'next_daily_starts_at')::timestamptz > now()
      and (v_s->>'server_now')::timestamptz = now(), v_s::text);
    v_checks := v_checks || pg_temp.mk('T11.03', 'the status call does not build the set or a game',
      not exists (select 1 from public.daily_challenges where challenge_date = v_today)
      and not exists (select 1 from public.games where mode = 'daily'));

    v_step := 'T11 in progress';
    v_r := pg_temp.call_as('A', 'select public.start_daily_game()');
    v_game := (v_r->'resp'->>'game_id')::uuid;
    v_r := pg_temp.call_as('A', 'select public.get_daily_status()');
    v_checks := v_checks || pg_temp.mk('T11.04', 'started, no guess yet: in_progress, rounds empty',
      v_r->'resp'->>'status' = 'in_progress' and jsonb_array_length(v_r->'resp'->'rounds') = 0
      and pg_temp.paths(v_r->'resp') = (select array_agg(distinct x order by x) from unnest(c_paths_status) x));
    v_p := pg_temp.play_rounds('A', v_game, 2, 1900, 17.3456789, 98.7654321);
    v_r := pg_temp.call_as('A', 'select public.get_daily_status()');
    v_s := v_r->'resp';
    select jsonb_agg(jsonb_build_object('round_number', r.round_number, 'year_score', gs.year_score,
                                        'location_score', gs.location_score, 'round_score', gs.round_score,
                                        'timed_out', gs.timed_out) order by r.round_number)
    into v_expected
    from public.rounds r join public.guesses gs on gs.round_id = r.id where r.game_id = v_game;
    v_checks := v_checks || pg_temp.mk_shape('T11.05', v_s, c_paths_status_rounds);
    v_checks := v_checks || pg_temp.mk('T11.06', '2 rounds guessed: in_progress, round list = stored scores, total = their sum',
      v_s->>'status' = 'in_progress' and v_s->'rounds' = v_expected
      and (v_s->>'total_score')::int = (select sum(x::int) from jsonb_array_elements_text(
            (select jsonb_agg(e->'round_score') from jsonb_array_elements(v_expected) e)) x)
      and jsonb_array_length(v_s->'rounds') = 2, v_s::text);
    v_p := pg_temp.play_rounds('A', v_game, 3);
    v_r := pg_temp.call_as('A', 'select public.get_daily_status()');
    v_s := v_r->'resp';
    v_checks := v_checks || pg_temp.mk('T11.07', 'finished: completed, 5 rounds, total = games.total_score',
      v_s->>'status' = 'completed' and jsonb_array_length(v_s->'rounds') = 5
      and (v_s->>'total_score')::int = (select g.total_score from public.games g where g.id = v_game), v_s::text);
    v_forb := c_markers || array['storage_key', 'image', 'answer', 'game_id', v_game::text]
              || (select array_agg(split_part(i.storage_key, '.', 1))
                  from public.images i where i.id::text like '51000000-0000-4000-8000-%')
              || (select array_agg(i.id::text)
                  from public.images i where i.id::text like '51000000-0000-4000-8000-%');
    v_checks := v_checks || pg_temp.mk_leak('T11.08', v_s, v_forb);

    v_r := pg_temp.call_as('B', 'select public.get_daily_status()');
    v_checks := v_checks || pg_temp.mk('T11.09', 'B is unaffected by A''s game: not_started',
      v_r->'resp'->>'status' = 'not_started' and (v_r->'resp'->>'total_score')::int = 0);
    raise exception using errcode = 'P0001', message = '__a33_done__';
  exception when others then
    if sqlerrm <> '__a33_done__' then
      v_checks := v_checks || pg_temp.mk('T11', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T12 foreign access and callers
  -- =========================================================================
  begin
    v_step := 'T12';
    v_r := pg_temp.call_as('A', 'select public.start_daily_game()');
    v_game := (v_r->'resp'->>'game_id')::uuid;
    v_r := pg_temp.call_as('A', format('select public.start_round(%L)', v_game));
    v_round := (v_r->'resp'->'round'->>'round_id')::uuid;

    v_r := pg_temp.call_as('B', format('select public.start_round(%L)', v_game));
    v_checks := v_checks || pg_temp.mk('T12.01', 'B cannot start a round in A''s daily game',
      pg_temp.err(v_r) = 'P0002:game_not_found', pg_temp.err(v_r));
    v_r := pg_temp.call_as('B', format('select public.submit_guess(%L, 1875, 12.3456789, 98.7654321)', v_round));
    v_checks := v_checks || pg_temp.mk('T12.02', 'B cannot guess in A''s daily round',
      pg_temp.err(v_r) = 'P0002:round_not_found', pg_temp.err(v_r));
    v_r := pg_temp.call_as('G', format('select public.start_round(%L)', v_game));
    v_checks := v_checks || pg_temp.mk('T12.03', 'a guest cannot start a round in A''s daily game',
      pg_temp.err(v_r) = 'P0002:game_not_found', pg_temp.err(v_r));
    v_r := pg_temp.call_as('B', 'select public.start_daily_game()');
    v_checks := v_checks || pg_temp.mk('T12.04', 'B''s own start returns B''s game, not A''s',
      pg_temp.err(v_r) = 'ok' and (v_r->'resp'->>'game_id')::uuid <> v_game
      and (v_r->'resp'->>'rounds_played')::int = 0 and not (v_r->'resp'->>'existing')::boolean);
    v_checks := v_checks || pg_temp.mk('T12.05', 'A''s guess row is still empty (nothing leaked, nothing written by B)',
      not exists (select 1 from public.guesses where round_id = v_round));

    v_r := pg_temp.call_as('GHOST', 'select public.start_daily_game()');
    v_checks := v_checks || pg_temp.mk('T12.06', 'a sub without an auth user cannot start a daily game',
      pg_temp.err(v_r) = '42501:not_authenticated', pg_temp.err(v_r));
    v_r := pg_temp.call_as('NOSUB', 'select public.start_daily_game()');
    v_checks := v_checks || pg_temp.mk('T12.07', 'authenticated without sub: start_daily_game -> not_authenticated',
      pg_temp.err(v_r) = '42501:not_authenticated', pg_temp.err(v_r));
    v_r := pg_temp.call_as('NOSUB', 'select public.get_daily_status()');
    v_checks := v_checks || pg_temp.mk('T12.08', 'authenticated without sub: get_daily_status -> not_authenticated',
      pg_temp.err(v_r) = '42501:not_authenticated', pg_temp.err(v_r));
    raise exception using errcode = 'P0001', message = '__a33_done__';
  exception when others then
    if sqlerrm <> '__a33_done__' then
      v_checks := v_checks || pg_temp.mk('T12', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T13 privileges: anon and service_role cannot call the new RPCs
  -- =========================================================================
  begin
    v_step := 'T13';
    for c in
      select a.actor, f.name, f.stmt
      from (values ('anon'), ('service_role')) a(actor)
      cross join (values
        ('start_daily_game', 'select public.start_daily_game()'),
        ('get_daily_status', 'select public.get_daily_status()')) f(name, stmt)
    loop
      v_r := pg_temp.call_as(c.actor, c.stmt);
      v_checks := v_checks || pg_temp.mk('T13.' || c.actor || '.' || c.name,
        c.actor || ' cannot call ' || c.name || ' (42501)', pg_temp.st(v_r) = '42501', pg_temp.err(v_r));
    end loop;
    v_checks := v_checks || pg_temp.mk('T13.acl', 'EXECUTE: authenticated yes; anon, service_role no (both RPCs)',
      has_function_privilege('authenticated', 'public.start_daily_game()', 'EXECUTE')
      and has_function_privilege('authenticated', 'public.get_daily_status()', 'EXECUTE')
      and not has_function_privilege('anon', 'public.start_daily_game()', 'EXECUTE')
      and not has_function_privilege('anon', 'public.get_daily_status()', 'EXECUTE')
      and not has_function_privilege('service_role', 'public.start_daily_game()', 'EXECUTE')
      and not has_function_privilege('service_role', 'public.get_daily_status()', 'EXECUTE'));
    v_checks := v_checks || pg_temp.mk('T13.private', 'private daily helpers are not executable by clients',
      not exists (
        select 1
        from pg_proc p
        join pg_namespace n on n.oid = p.pronamespace
        cross join (values ('anon'), ('authenticated'), ('service_role')) v(rolname)
        where n.nspname = 'private'
          and p.proname in ('daily_date_at', 'daily_next_start', 'daily_round_time_limit_seconds',
                            'build_daily_challenge', 'ensure_daily_challenge', 'try_ensure_daily_challenge')
          and has_function_privilege(v.rolname, p.oid, 'EXECUTE')));
    raise exception using errcode = 'P0001', message = '__a33_done__';
  exception when others then
    if sqlerrm <> '__a33_done__' then
      v_checks := v_checks || pg_temp.mk('T13', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T14 a guest (anonymous sign-in) plays the Daily Challenge
  -- =========================================================================
  begin
    v_step := 'T14';
    v_r := pg_temp.call_as('G', 'select public.start_daily_game()');
    v_game := (v_r->'resp'->>'game_id')::uuid;
    v_checks := v_checks || pg_temp.mk('T14.01', 'guest starts the daily game', pg_temp.err(v_r) = 'ok', pg_temp.err(v_r));
    v_p := pg_temp.play_rounds('G', v_game);
    v_checks := v_checks || pg_temp.mk('T14.02', 'guest plays all 5 rounds and completes with 50000',
      v_p->>'error' is null and v_p->'last'->'game'->>'status' = 'completed'
      and (v_p->'last'->'game'->>'total_score')::int = 50000, coalesce(v_p->>'error', ''));
    v_r := pg_temp.call_as('G', 'select public.get_daily_status()');
    v_checks := v_checks || pg_temp.mk('T14.03', 'guest sees the completed state',
      v_r->'resp'->>'status' = 'completed' and jsonb_array_length(v_r->'resp'->'rounds') = 5);
    raise exception using errcode = 'P0001', message = '__a33_done__';
  exception when others then
    if sqlerrm <> '__a33_done__' then
      v_checks := v_checks || pg_temp.mk('T14', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T15 fewer than 5 published images
  -- =========================================================================
  begin
    v_step := 'T15 four images';
    perform pg_temp.set_status_from(5, 'draft');   -- published: 1-4 (+ nothing else)
    v_r := pg_temp.call_as('A', 'select public.start_daily_game()');
    v_checks := v_checks || pg_temp.mk('T15.01', 'start_daily_game with 4 published images -> not_enough_images',
      pg_temp.err(v_r) = '55000:not_enough_images', pg_temp.err(v_r));
    v_checks := v_checks || pg_temp.mk('T15.02', 'nothing written: no set for today, no daily game',
      not exists (select 1 from public.daily_challenges where challenge_date = v_today)
      and not exists (select 1 from public.games where mode = 'daily'));
    v_r := pg_temp.call_as('A', 'select public.get_daily_status()');
    v_checks := v_checks || pg_temp.mk('T15.03', 'status still works (not_started)', v_r->'resp'->>'status' = 'not_started');

    v_step := 'T15 five images';
    perform pg_temp.set_status_from(5, 'published');
    perform pg_temp.set_status_from(6, 'draft');   -- published: exactly 1-5
    v_r := pg_temp.call_as('A', 'select public.start_daily_game()');
    v_checks := v_checks || pg_temp.mk('T15.04', 'exactly 5 published images: the set is built from them',
      pg_temp.err(v_r) = 'ok'
      and (select array_agg(x order by x) from unnest(pg_temp.set_ids(v_today)) x)
          = (select array_agg(pg_temp.img(n) order by pg_temp.img(n)) from generate_series(1, 5) n),
      pg_temp.err(v_r));
    raise exception using errcode = 'P0001', message = '__a33_done__';
  exception when others then
    if sqlerrm <> '__a33_done__' then
      v_checks := v_checks || pg_temp.mk('T15', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T16 a day that already exists (created by an admin) is not touched
  -- =========================================================================
  begin
    v_step := 'T16';
    insert into public.daily_challenges (challenge_date) values (v_today);
    insert into public.daily_challenge_images (challenge_date, position, image_id)
    select v_today, 6 - n, pg_temp.img(n) from generate_series(1, 5) n;   -- order: 5,4,3,2,1
    set constraints all immediate;
    set constraints all deferred;   -- back to the production behaviour (checked at commit)
    v_set := pg_temp.set_ids(v_today);
    select d.updated_at::text into v_upd from public.daily_challenges d where d.challenge_date = v_today;

    v_r := pg_temp.call_as('A', 'select public.start_daily_game()');
    v_game := (v_r->'resp'->>'game_id')::uuid;
    v_p := pg_temp.play_rounds('A', v_game);
    v_checks := v_checks || pg_temp.mk('T16.01', 'admin-made set is used as is (images 5,4,3,2,1 in that order)',
      pg_temp.err(v_r) = 'ok' and v_p->>'error' is null and v_p->'keys' = pg_temp.set_keys(v_today)
      and pg_temp.set_ids(v_today) = v_set
      and v_set = array[pg_temp.img(5), pg_temp.img(4), pg_temp.img(3), pg_temp.img(2), pg_temp.img(1)],
      coalesce(v_p->>'error', v_p->>'keys'));
    v_checks := v_checks || pg_temp.mk('T16.02', 'still exactly one set, rows unchanged',
      (select count(*) from public.daily_challenges where challenge_date = v_today) = 1
      and (select d.updated_at::text from public.daily_challenges d where d.challenge_date = v_today) = v_upd);
    raise exception using errcode = 'P0001', message = '__a33_done__';
  exception when others then
    if sqlerrm <> '__a33_done__' then
      v_checks := v_checks || pg_temp.mk('T16', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T17 Free Play does not touch the daily game
  -- =========================================================================
  begin
    v_step := 'T17';
    v_r := pg_temp.call_as('A', 'select public.start_daily_game()');
    v_game := (v_r->'resp'->>'game_id')::uuid;
    v_r := pg_temp.call_as('A', format('select public.start_round(%L)', v_game));
    v_round := (v_r->'resp'->'round'->>'round_id')::uuid;
    v_r := pg_temp.call_as('A', 'select public.create_free_game(null, ''a33_region'', null, null)');
    v_r2 := pg_temp.call_as('A', 'select public.create_free_game(null, ''a33_region'', null, null)');
    v_checks := v_checks || pg_temp.mk('T17.01', 'two Free Play games created; the daily game stays in progress with its open round',
      pg_temp.err(v_r) = 'ok' and pg_temp.err(v_r2) = 'ok'
      and exists (select 1 from public.games g where g.id = v_game and g.status = 'in_progress' and g.finished_at is null)
      and (select count(*) from public.games g where g.user_id = c_a and g.mode = 'free' and g.status = 'abandoned') = 1
      and not exists (select 1 from public.games g where g.mode = 'daily' and g.status = 'abandoned'));
    v_r := pg_temp.call_as('A', format('select public.submit_guess(%L, 1875, 12.3456789, 98.7654321)', v_round));
    v_checks := v_checks || pg_temp.mk('T17.02', 'the daily round can still be guessed afterwards',
      pg_temp.err(v_r) = 'ok' and (v_r->'resp'->'score'->>'round_score')::int = 10000, pg_temp.err(v_r));
    raise exception using errcode = 'P0001', message = '__a33_done__';
  exception when others then
    if sqlerrm <> '__a33_done__' then
      v_checks := v_checks || pg_temp.mk('T17', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T18 a game started yesterday keeps playing yesterday's set
  -- =========================================================================
  begin
    v_step := 'T18';
    insert into public.daily_challenges (challenge_date) values (v_yday);
    insert into public.daily_challenge_images (challenge_date, position, image_id)
    select v_yday, n - 5, pg_temp.img(n) from generate_series(6, 10) n;
    set constraints all immediate;
    set constraints all deferred;   -- back to the production behaviour (checked at commit)
    v_game := '44000000-0000-4000-8000-000000000003';
    insert into public.games (id, user_id, mode, daily_date, round_time_limit_seconds)
    values (v_game, c_a, 'daily', v_yday, 120);

    v_p := pg_temp.play_rounds('A', v_game, 1);
    v_checks := v_checks || pg_temp.mk('T18.01', 'start_round of yesterday''s game gives yesterday''s position 1 image, not today''s',
      v_p->>'error' is null and v_p->'keys' = jsonb_build_array(
        (select i.storage_key from public.images i
         join public.daily_challenge_images d on d.image_id = i.id
         where d.challenge_date = v_yday and d.position = 1)),
      coalesce(v_p->>'error', v_p->>'keys'));
    v_r := pg_temp.call_as('A', 'select public.start_daily_game()');
    v_checks := v_checks || pg_temp.mk('T18.02', 'today''s start_daily_game opens a new game for today',
      pg_temp.err(v_r) = 'ok' and (v_r->'resp'->>'game_id')::uuid <> v_game
      and not (v_r->'resp'->>'existing')::boolean and (v_r->'resp'->>'daily_date')::date = v_today
      and (select count(*) from public.games g where g.user_id = c_a and g.mode = 'daily') = 2);
    raise exception using errcode = 'P0001', message = '__a33_done__';
  exception when others then
    if sqlerrm <> '__a33_done__' then
      v_checks := v_checks || pg_temp.mk('T18', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T19 rule 4 uses today's Istanbul date: today's set cannot leave
  --     'published', an older set's image can
  -- =========================================================================
  begin
    v_step := 'T19';
    v_r := pg_temp.call_as('A', 'select public.start_daily_game()');
    v_set := pg_temp.set_ids(v_today);
    v_checks := v_checks || pg_temp.mk('T19.01', 'an image of today''s set cannot be unpublished (23514)',
      pg_temp.try_sql(format('update public.images set status = ''draft'' where id = %L', v_set[1])) = '23514');
    v_checks := v_checks || pg_temp.mk('T19.02', 'an image only used by an older day can be unpublished',
      pg_temp.try_sql(format('update public.images set status = ''draft'' where id = %L', pg_temp.img(1))) = 'ok');
    raise exception using errcode = 'P0001', message = '__a33_done__';
  exception when others then
    if sqlerrm <> '__a33_done__' then
      v_checks := v_checks || pg_temp.mk('T19', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- Report
  -- =========================================================================
  for c in select e from jsonb_array_elements(v_checks) with ordinality x(e, ord) order by ord
  loop
    if (c.e->>'ok')::boolean is true then
      v_passed := v_passed + 1;
      v_report := v_report || format(E'PASS %s %s\n', c.e->>'id', c.e->>'label');
    else
      v_failed := v_failed + 1;
      v_report := v_report || format(E'FAIL %s %s: %s\n', c.e->>'id', c.e->>'label', c.e->>'info');
    end if;
  end loop;

  raise notice '%', v_report;

  -- Always abort: rolls back fixtures and tests; the message is the report.
  raise exception using
    errcode = 'P0001',
    message = format(
      E'A3.3 daily RPC tests: %s passed, %s failed, 0 skipped. (Intentional error: everything is rolled back.)\n%s',
      v_passed, v_failed, v_report
    );
end;
$do$;

rollback;
