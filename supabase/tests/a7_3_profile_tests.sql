-- A7.3 tests: get_profile_overview(), export_my_data(), delete_my_account(text)
-- and the display-name rules of public.profiles.
--
-- SAFE TO RUN: nothing is kept. Everything runs inside one transaction and the
-- script ALWAYS ends with an intentional error, which rolls back all fixture
-- and test rows. The error message IS the report:
--   "A7.3 profile tests: N passed, 0 failed, 0 skipped ..." -> all good
--   any line starting with FAIL                              -> a rule is missing/wrong
-- Run in Supabase Dashboard -> SQL Editor. Dry run (before db push): paste the
-- two A7.3 migrations right after the first `begin;` line below, then the rest.
--
-- Fixture (inside the transaction): every existing image is set to 'draft';
-- 10 published images. Images 1-3 era a73_e1, 4-5 (AI) era a73_e2,
-- 6-10 era a73_e3; images 1-5 region a73_region (Free Play pool), 6-10
-- a73_other. Today's Daily set = images 6-10.
--
-- Secret markers (must never appear in overview / export):
--   A73PROMPT ai_prompt, A73MODEL ai_model, A73INTERNAL images.internal_title,
--   A73HINT hint cards, A73SRC / A73AUTHOR / A73LICENSE attribution.
-- A73SECRET is in answer titles and locations: allowed ONLY in the export of
-- COMPLETED games.
--
-- Actors (JWT claims; the auth.users TABLE holds the truth):
--   A, B, ADM (admin role), X (will be deleted), Y permanent; G guest.
--   GL = G with a JWT claim is_anonymous=false, AL = A with a claim true.
--   NOSUB, anon, service_role.
--
-- Each scenario block ends with an intentional error (its own changes are
-- rolled back), so every block is self-contained.

begin;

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
    when 'A' then '{"sub":"73000000-0000-4000-8000-00000000000a","role":"authenticated","is_anonymous":false}'
    when 'AL' then '{"sub":"73000000-0000-4000-8000-00000000000a","role":"authenticated","is_anonymous":true}'
    when 'B' then '{"sub":"73000000-0000-4000-8000-00000000000b","role":"authenticated","is_anonymous":false}'
    when 'G' then '{"sub":"73000000-0000-4000-8000-000000000001","role":"authenticated","is_anonymous":true}'
    when 'GL' then '{"sub":"73000000-0000-4000-8000-000000000001","role":"authenticated","is_anonymous":false}'
    when 'ADM' then '{"sub":"73000000-0000-4000-8000-00000000000d","role":"authenticated","is_anonymous":false}'
    when 'X' then '{"sub":"73000000-0000-4000-8000-00000000000e","role":"authenticated","is_anonymous":false}'
    when 'Y' then '{"sub":"73000000-0000-4000-8000-00000000000f","role":"authenticated","is_anonymous":false}'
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

-- NOTE: delete_my_account returns void. call_as reads every result as jsonb and
-- an empty void value is not valid json, so the call is wrapped:
-- to_jsonb(public.delete_my_account(...)::text).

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

create function pg_temp.mk_shape(p_id text, p_label text, p_resp jsonb, p_expected text[])
returns jsonb
language sql
as $f$
  select pg_temp.mk(
    p_id, p_label,
    pg_temp.paths(p_resp) = (select coalesce(array_agg(distinct x order by x), '{}') from unnest(p_expected) x),
    format('extra %s, missing %s',
           (select array_agg(x) from unnest(pg_temp.paths(p_resp)) x where x <> all (p_expected)),
           (select array_agg(x) from unnest(p_expected) x where x <> all (pg_temp.paths(p_resp)))))
$f$;

create function pg_temp.mk_leak(p_id text, p_label text, p_resp jsonb, p_forbidden text[])
returns jsonb
language sql
as $f$
  select pg_temp.mk(
    p_id, p_label,
    not exists (select 1 from unnest(p_forbidden) m where position(m in p_resp::text) > 0),
    format('found %s', (select array_agg(m) from unnest(p_forbidden) m where position(m in p_resp::text) > 0)))
$f$;

create function pg_temp.uid(p_who text)
returns uuid
language sql
as $f$
  select case p_who
    when 'A' then '73000000-0000-4000-8000-00000000000a'
    when 'B' then '73000000-0000-4000-8000-00000000000b'
    when 'G' then '73000000-0000-4000-8000-000000000001'
    when 'ADM' then '73000000-0000-4000-8000-00000000000d'
    when 'X' then '73000000-0000-4000-8000-00000000000e'
    when 'Y' then '73000000-0000-4000-8000-00000000000f'
  end::uuid
$f$;

create function pg_temp.img(p_n integer)
returns uuid
language sql
as $f$
  select ('73100000-0000-4000-8000-0000000000' || lpad(p_n::text, 2, '0'))::uuid
$f$;

-- A daily challenge row (with 5 images) for a date, if missing.
create function pg_temp.mk_day(p_date date)
returns void
language plpgsql
as $f$
begin
  insert into public.daily_challenges (challenge_date) values (p_date) on conflict do nothing;
  insert into public.daily_challenge_images (challenge_date, position, image_id)
  select p_date, n - 5, pg_temp.img(n) from generate_series(6, 10) n
  on conflict do nothing;
end;
$f$;

-- A game row inserted directly (as postgres). Daily games need p_date.
create function pg_temp.mk_game(p_user uuid, p_mode text, p_date date, p_status text, p_score integer,
                                p_finished timestamptz default now(),
                                p_region text default null, p_kind text default null)
returns uuid
language plpgsql
as $f$
declare
  v_id uuid;
begin
  if p_mode = 'daily' then
    perform pg_temp.mk_day(p_date);
  end if;
  insert into public.games
    (user_id, mode, daily_date, filter_region_id, filter_kind, status, total_score, started_at, finished_at)
  values
    (p_user, p_mode::public.game_mode, p_date, p_region, p_kind::public.image_kind,
     p_status::public.game_status, p_score,
     p_finished - interval '10 minutes',
     case when p_status = 'in_progress' then null else p_finished end)
  returning id into v_id;
  return v_id;
end;
$f$;

-- A guessed round inserted directly: image number, year/location score, hints.
-- p_timeout = a time-up round with no guess data.
create function pg_temp.mk_round(p_game uuid, p_no integer, p_img integer, p_year_score integer,
                                 p_loc_score integer, p_hints integer default 0,
                                 p_timeout boolean default false)
returns uuid
language plpgsql
as $f$
declare
  v_round uuid;
begin
  insert into public.rounds (game_id, round_number, image_id, hints_revealed)
  values (p_game, p_no, pg_temp.img(p_img), p_hints)
  returning id into v_round;
  if p_timeout then
    insert into public.guesses (round_id, hints_used, year_score, location_score, timed_out)
    values (v_round, p_hints, 0, 0, true);
  else
    insert into public.guesses
      (round_id, guessed_year, guessed_lat, guessed_lng, hints_used, year_score, location_score,
       distance_km, timed_out)
    values (v_round, 1875, 13, 99, p_hints, p_year_score, p_loc_score, 150, false);
  end if;
  return v_round;
end;
$f$;

create function pg_temp.play_round(p_actor text, p_game uuid, p_year integer, p_lat double precision,
                                   p_lng double precision)
returns jsonb
language plpgsql
as $f$
declare
  v_r jsonb;
  v_s jsonb;
begin
  v_r := pg_temp.call_as(p_actor, format('select public.start_round(%L)', p_game));
  if not (v_r->>'ok')::boolean then
    return jsonb_build_object('error', 'start_round: ' || pg_temp.err(v_r));
  end if;
  v_s := pg_temp.call_as(p_actor, format('select public.submit_guess(%L, %s, %s, %s)',
                                         v_r->'resp'->'round'->>'round_id', p_year, p_lat, p_lng));
  if not (v_s->>'ok')::boolean then
    return jsonb_build_object('error', 'submit_guess: ' || pg_temp.err(v_s));
  end if;
  return jsonb_build_object('submit', v_s->'resp');
end;
$f$;

do $do$
declare
  v_today date;
  v_checks jsonb := '[]';
  v_step text := 'fixtures';
  v_r jsonb;
  v_p jsonb;
  v_ov jsonb;
  v_ex jsonb;
  v_g1 uuid;
  v_g2 uuid;
  v_g3 uuid;
  v_gx1 uuid;
  v_gx2 uuid;
  v_gy uuid;
  v_i integer;
  v_n integer;
  v_streak integer;
  v_ident boolean;
  v_rounds_before integer;
  v_markers constant text[] := array[
    'A73PROMPT', 'A73MODEL', 'A73INTERNAL', 'A73HINT', 'A73SRC', 'A73AUTHOR', 'A73LICENSE',
    'ai_prompt', 'ai_model', 'internal_title', 'storage_key', 'source_url', 'acceptance_radius_km'];
  v_report text := '';
  v_passed int := 0;
  v_failed int := 0;
  c record;
begin
  -- =========================================================================
  -- Fixtures (as postgres)
  -- =========================================================================
  begin
    insert into auth.users (id, aud, role, email, is_anonymous, last_sign_in_at)
    values
      (pg_temp.uid('A'), 'authenticated', 'authenticated', 'a7-3-user-a@example.invalid', false, now()),
      (pg_temp.uid('B'), 'authenticated', 'authenticated', 'a7-3-user-b@example.invalid', false, now()),
      (pg_temp.uid('G'), 'authenticated', 'authenticated', null, true, now()),
      (pg_temp.uid('ADM'), 'authenticated', 'authenticated', 'a7-3-admin@example.invalid', false, now()),
      (pg_temp.uid('X'), 'authenticated', 'authenticated', 'a7-3-user-x@example.invalid', false, now()),
      (pg_temp.uid('Y'), 'authenticated', 'authenticated', 'a7-3-user-y@example.invalid', false, now());

    update public.profiles set display_name = 'Ada Test' where user_id = pg_temp.uid('A');
    update public.profiles set display_name = 'B73NAME' where user_id = pg_temp.uid('B');

    v_today := private.daily_date_at(now());

    delete from public.games where mode = 'daily';
    delete from public.daily_challenge_images;
    delete from public.daily_challenges;
    update public.images set status = 'draft' where status <> 'draft';

    insert into public.eras (id, sort_order, is_active)
    values ('a73_e1', 973, true), ('a73_e2', 974, true), ('a73_e3', 975, true);
    insert into public.regions (id, sort_order, is_active, scoring_scale_km)
    values ('a73_region', 973, true, 200), ('a73_other', 974, true, 200);

    insert into public.images
      (id, kind, status, era_id, region_id, country_code, storage_key, width, height, internal_title,
       ai_check_clothing, ai_check_architecture, ai_check_objects_text)
    select pg_temp.img(n),
           (case when n in (4, 5) then 'ai' else 'real' end)::public.image_kind,
           'published'::public.image_status,
           case when n <= 3 then 'a73_e1' when n <= 5 then 'a73_e2' else 'a73_e3' end,
           case when n <= 5 then 'a73_region' else 'a73_other' end, 'MM',
           md5('a73-test-img-' || n) || '.webp', 1600, 1000 + n, 'A73INTERNAL title ' || n,
           n in (4, 5), n in (4, 5), n in (4, 5)
    from generate_series(1, 10) n;

    insert into public.image_answers
      (image_id, kind, year_min, year_max, lat, lng, acceptance_radius_km,
       location_label_tr, location_label_en, result_title_tr, result_title_en,
       source_url, author, license, ai_model, ai_prompt, ai_generated_on)
    select i.id, i.kind, 1873, 1877, 12.3456789, 98.7654321, 7.25,
           'A73SECRET loc tr', 'A73SECRET loc en', 'A73SECRET title tr', 'A73SECRET title en',
           case when i.kind = 'real' then 'https://example.org/A73SRC/' || i.height end,
           case when i.kind = 'real' then 'A73AUTHOR' end,
           case when i.kind = 'real' then 'A73LICENSE' end,
           case when i.kind = 'ai' then 'A73MODEL' end,
           case when i.kind = 'ai' then 'A73PROMPT' end,
           case when i.kind = 'ai' then date '2026-01-01' end
    from public.images i
    where i.id::text like '73100000-0000-4000-8000-%';

    insert into public.image_hints (image_id, position, title_tr, title_en, body_tr, body_en)
    select i.id, p, 'A73HINT' || p || ' title tr', 'A73HINT' || p || ' title en',
           'A73HINT' || p || ' body tr', 'A73HINT' || p || ' body en'
    from public.images i
    cross join generate_series(1, 3) p
    where i.id::text like '73100000-0000-4000-8000-%';

    perform pg_temp.mk_day(v_today);

    set constraints all immediate;
    set constraints all deferred;
  exception when others then
    raise exception 'Fixture error (%): % (%)', v_step, sqlerrm, sqlstate;
  end;

  -- =========================================================================
  -- T1 who may call what
  -- =========================================================================
  begin
    v_step := 'T1';
    for c in select * from (values
      ('get_profile_overview', 'select public.get_profile_overview()'),
      ('export_my_data', 'select public.export_my_data()'),
      ('delete_my_account', 'select to_jsonb(public.delete_my_account(''DELETE'')::text)')
    ) v(fn, q)
    loop
      v_r := pg_temp.call_as('G', c.q);
      v_checks := v_checks || pg_temp.mk('T1.' || c.fn || '.guest', 'a guest is refused: 55000 not_permanent, no detail/hint',
        pg_temp.err(v_r) = '55000:not_permanent', pg_temp.err(v_r));
      v_r := pg_temp.call_as('GL', c.q);
      v_checks := v_checks || pg_temp.mk('T1.' || c.fn || '.claim', 'JWT says permanent, table says guest: refused (table wins)',
        pg_temp.err(v_r) = '55000:not_permanent', pg_temp.err(v_r));
      v_r := pg_temp.call_as('NOSUB', c.q);
      v_checks := v_checks || pg_temp.mk('T1.' || c.fn || '.nosub', 'authenticated without sub: 42501 not_authenticated',
        pg_temp.err(v_r) = '42501:not_authenticated', pg_temp.err(v_r));
      v_r := pg_temp.call_as('anon', c.q);
      v_checks := v_checks || pg_temp.mk('T1.' || c.fn || '.anon', 'anon cannot execute', pg_temp.st(v_r) = '42501', pg_temp.err(v_r));
      v_r := pg_temp.call_as('service_role', c.q);
      v_checks := v_checks || pg_temp.mk('T1.' || c.fn || '.service', 'service_role cannot execute', pg_temp.st(v_r) = '42501', pg_temp.err(v_r));
    end loop;

    v_r := pg_temp.call_as('AL', 'select public.get_profile_overview()');
    v_checks := v_checks || pg_temp.mk('T1.10', 'JWT says guest, table says permanent: allowed (table wins)',
      pg_temp.err(v_r) = 'ok', pg_temp.err(v_r));
    raise exception using errcode = 'P0001', message = '__a73_done__';
  exception when others then
    if sqlerrm <> '__a73_done__' then
      v_checks := v_checks || pg_temp.mk('T1', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T2 overview: empty account, then numbers
  -- =========================================================================
  begin
    v_step := 'T2';
    v_r := pg_temp.call_as('A', 'select public.get_profile_overview()');
    v_ov := v_r->'resp';
    v_checks := v_checks || pg_temp.mk('T2.01', 'empty account works', pg_temp.err(v_r) = 'ok', pg_temp.err(v_r));
    v_checks := v_checks || pg_temp.mk('T2.02', 'empty: 0 games, null average and best, streak 0, no recent',
      (v_ov->'stats'->>'games_played')::int = 0 and v_ov->'stats'->'average_score' = 'null'::jsonb
      and v_ov->'stats'->'best_score' = 'null'::jsonb and (v_ov->'stats'->>'daily_streak')::int = 0
      and v_ov->'recent' = '[]'::jsonb, v_ov::text);
    v_checks := v_checks || pg_temp.mk('T2.03', 'empty: every era average is null with 0 rounds',
      not exists (select 1 from jsonb_array_elements(v_ov->'eras') e(x)
                  where e.x->'average_round_score' <> 'null'::jsonb or (e.x->>'rounds')::int <> 0)
      and jsonb_array_length(v_ov->'eras') >= 3);
    v_checks := v_checks || pg_temp.mk('T2.04', 'profile block: name and creation time',
      v_ov->'profile'->>'display_name' = 'Ada Test' and v_ov->'profile'->>'created_at' is not null);
    -- A11.0a: + avatar_id, nickname_set_at, nickname{changes_left, next_change_at}
    v_checks := v_checks || pg_temp.mk_shape('T2.05', 'overview has exactly the allowed fields', v_ov, array[
      'profile', 'profile.display_name', 'profile.created_at',
      'profile.avatar_id', 'profile.nickname_set_at', 'profile.nickname',
      'profile.nickname.changes_left', 'profile.nickname.next_change_at',
      'stats', 'stats.games_played', 'stats.average_score', 'stats.best_score', 'stats.daily_streak',
      'eras', 'eras[]', 'eras[].era_id', 'eras[].average_round_score', 'eras[].rounds',
      'recent']);

    -- A: 3 completed free games (10000, 20000, 30000), one in progress and one
    -- abandoned (high scores that must not count); B: a completed 50000 game.
    perform pg_temp.mk_game(pg_temp.uid('A'), 'free', null, 'completed', 10000, now() - interval '3 hours');
    perform pg_temp.mk_game(pg_temp.uid('A'), 'free', null, 'completed', 20000, now() - interval '2 hours');
    perform pg_temp.mk_game(pg_temp.uid('A'), 'free', null, 'completed', 30000, now() - interval '1 hour');
    perform pg_temp.mk_game(pg_temp.uid('A'), 'free', null, 'in_progress', 40000, now());
    perform pg_temp.mk_game(pg_temp.uid('A'), 'free', null, 'abandoned', 45000, now());
    perform pg_temp.mk_game(pg_temp.uid('B'), 'free', null, 'completed', 50000, now());

    v_r := pg_temp.call_as('A', 'select public.get_profile_overview()');
    v_ov := v_r->'resp';
    v_checks := v_checks || pg_temp.mk('T2.06', 'only completed games count: 3 played, average 20000, best 30000',
      (v_ov->'stats'->>'games_played')::int = 3 and (v_ov->'stats'->>'average_score')::int = 20000
      and (v_ov->'stats'->>'best_score')::int = 30000, v_ov->>'stats');
    v_checks := v_checks || pg_temp.mk('T2.07', 'recent: the 3 completed games, newest first, no B game',
      (select array_agg((e.x->>'total_score')::int order by e.ord)
       from jsonb_array_elements(v_ov->'recent') with ordinality e(x, ord)) = array[30000, 20000, 10000]);
    v_checks := v_checks || pg_temp.mk_leak('T2.08', 'overview carries no secret / internal marker',
      v_ov, v_markers || array['A73SECRET', 'B73NAME']);

    -- recent: 12 completed games -> the newest 10, with the filter summary
    v_g1 := pg_temp.mk_game(pg_temp.uid('A'), 'free', null, 'completed', 777, now() + interval '1 hour',
                            'a73_region', 'real');
    insert into public.game_era_filters (game_id, era_id) values (v_g1, 'a73_e2'), (v_g1, 'a73_e1');
    perform pg_temp.mk_game(pg_temp.uid('A'), 'free', null, 'completed', 888, now() + interval '2 hours');
    for v_i in 1..7 loop
      perform pg_temp.mk_game(pg_temp.uid('A'), 'free', null, 'completed', 100 + v_i, now() + interval '3 hours');
    end loop;
    v_r := pg_temp.call_as('A', 'select public.get_profile_overview()');
    v_ov := v_r->'resp';
    v_checks := v_checks || pg_temp.mk('T2.09', 'recent is limited to 10 entries',
      jsonb_array_length(v_ov->'recent') = 10, jsonb_array_length(v_ov->'recent')::text);
    v_checks := v_checks || pg_temp.mk('T2.10', 'recent is ordered by finish time, newest first',
      (select bool_and((a.x->>'finished_at')::timestamptz >= (b.x->>'finished_at')::timestamptz)
       from jsonb_array_elements(v_ov->'recent') with ordinality a(x, o)
       join jsonb_array_elements(v_ov->'recent') with ordinality b(x, o) on b.o = a.o + 1));
    v_checks := v_checks || pg_temp.mk('T2.11', 'filter summary: sorted eras, region, kind',
      (select e.x->'filters' from jsonb_array_elements(v_ov->'recent') e(x)
       where (e.x->>'game_id')::uuid = v_g1) =
      jsonb_build_object('era_ids', jsonb_build_array('a73_e1', 'a73_e2'), 'region_id', 'a73_region', 'kind', 'real'));
    v_checks := v_checks || pg_temp.mk_shape('T2.12', 'recent entries have exactly the allowed fields',
      jsonb_build_object('recent', v_ov->'recent'), array[
        'recent', 'recent[]', 'recent[].game_id', 'recent[].mode', 'recent[].daily_date',
        'recent[].finished_at', 'recent[].total_score', 'recent[].filters',
        'recent[].filters.era_ids', 'recent[].filters.era_ids[]',
        'recent[].filters.region_id', 'recent[].filters.kind']);
    raise exception using errcode = 'P0001', message = '__a73_done__';
  exception when others then
    if sqlerrm <> '__a73_done__' then
      v_checks := v_checks || pg_temp.mk('T2', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T3 daily streak (Europe/Istanbul days)
  -- =========================================================================
  begin
    v_step := 'T3';
    v_checks := v_checks || pg_temp.mk('T3.00a', 'Istanbul day: 2026-11-19 21:30 UTC is already 2026-11-20',
      private.daily_date_at(timestamptz '2026-11-19 21:30+00') = date '2026-11-20');
    v_checks := v_checks || pg_temp.mk('T3.00b', 'Istanbul day: 2026-11-19 20:59 UTC is still 2026-11-19',
      private.daily_date_at(timestamptz '2026-11-19 20:59+00') = date '2026-11-19');

    -- today, yesterday, day before: 3
    perform pg_temp.mk_game(pg_temp.uid('A'), 'daily', v_today, 'completed', 5000);
    perform pg_temp.mk_game(pg_temp.uid('A'), 'daily', v_today - 1, 'completed', 5000);
    perform pg_temp.mk_game(pg_temp.uid('A'), 'daily', v_today - 2, 'completed', 5000);
    v_r := pg_temp.call_as('A', 'select public.get_profile_overview()');
    v_checks := v_checks || pg_temp.mk('T3.01', 'today + yesterday + day before = streak 3',
      (v_r->'resp'->'stats'->>'daily_streak')::int = 3, v_r::text);

    -- a gap before: today, yesterday, then a hole, then older days
    perform pg_temp.mk_game(pg_temp.uid('A'), 'daily', v_today - 4, 'completed', 5000);
    perform pg_temp.mk_game(pg_temp.uid('A'), 'daily', v_today - 5, 'completed', 5000);
    v_r := pg_temp.call_as('A', 'select public.get_profile_overview()');
    v_checks := v_checks || pg_temp.mk('T3.02', 'a gap ends the run: older days do not add (still 3)',
      (v_r->'resp'->'stats'->>'daily_streak')::int = 3, v_r::text);

    -- today not played yet: yesterday counts
    delete from public.games where user_id = pg_temp.uid('A');
    perform pg_temp.mk_game(pg_temp.uid('A'), 'daily', v_today - 1, 'completed', 5000);
    perform pg_temp.mk_game(pg_temp.uid('A'), 'daily', v_today - 2, 'completed', 5000);
    v_r := pg_temp.call_as('A', 'select public.get_profile_overview()');
    v_checks := v_checks || pg_temp.mk('T3.03', 'only yesterday and before: streak 2 (today may still be played)',
      (v_r->'resp'->'stats'->>'daily_streak')::int = 2, v_r::text);

    -- last day is two days ago: streak is over
    delete from public.games where user_id = pg_temp.uid('A');
    perform pg_temp.mk_game(pg_temp.uid('A'), 'daily', v_today - 2, 'completed', 5000);
    perform pg_temp.mk_game(pg_temp.uid('A'), 'daily', v_today - 3, 'completed', 5000);
    v_r := pg_temp.call_as('A', 'select public.get_profile_overview()');
    v_checks := v_checks || pg_temp.mk('T3.04', 'last completed day 2 days ago: streak 0',
      (v_r->'resp'->'stats'->>'daily_streak')::int = 0, v_r::text);

    -- today completed, yesterday missing, before that more days: streak 1
    delete from public.games where user_id = pg_temp.uid('A');
    perform pg_temp.mk_game(pg_temp.uid('A'), 'daily', v_today, 'completed', 5000);
    perform pg_temp.mk_game(pg_temp.uid('A'), 'daily', v_today - 2, 'completed', 5000);
    perform pg_temp.mk_game(pg_temp.uid('A'), 'daily', v_today - 3, 'completed', 5000);
    v_r := pg_temp.call_as('A', 'select public.get_profile_overview()');
    v_checks := v_checks || pg_temp.mk('T3.05', 'today only (yesterday missing): streak 1',
      (v_r->'resp'->'stats'->>'daily_streak')::int = 1, v_r::text);

    -- an unfinished daily today and free games do not count
    delete from public.games where user_id = pg_temp.uid('A');
    perform pg_temp.mk_game(pg_temp.uid('A'), 'daily', v_today, 'in_progress', 0);
    perform pg_temp.mk_game(pg_temp.uid('A'), 'daily', v_today - 1, 'completed', 5000);
    perform pg_temp.mk_game(pg_temp.uid('A'), 'free', null, 'completed', 9000, now());
    v_r := pg_temp.call_as('A', 'select public.get_profile_overview()');
    v_checks := v_checks || pg_temp.mk('T3.06', 'in-progress daily and free games do not extend the streak (1)',
      (v_r->'resp'->'stats'->>'daily_streak')::int = 1, v_r::text);

    -- only free games: 0
    delete from public.games where user_id = pg_temp.uid('A');
    perform pg_temp.mk_game(pg_temp.uid('A'), 'free', null, 'completed', 9000, now());
    v_r := pg_temp.call_as('A', 'select public.get_profile_overview()');
    v_checks := v_checks || pg_temp.mk('T3.07', 'free games only: streak 0',
      (v_r->'resp'->'stats'->>'daily_streak')::int = 0, v_r::text);

    -- other users' days never count
    perform pg_temp.mk_game(pg_temp.uid('B'), 'daily', v_today, 'completed', 5000);
    v_r := pg_temp.call_as('A', 'select public.get_profile_overview()');
    v_checks := v_checks || pg_temp.mk('T3.08', 'another user''s daily games do not count',
      (v_r->'resp'->'stats'->>'daily_streak')::int = 0, v_r::text);
    raise exception using errcode = 'P0001', message = '__a73_done__';
  exception when others then
    if sqlerrm <> '__a73_done__' then
      v_checks := v_checks || pg_temp.mk('T3', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T4 era averages
  -- =========================================================================
  begin
    v_step := 'T4';
    -- completed game: two rounds on era e1 (8000, 4000), two on e2 (time-up 0, 6000)
    v_g1 := pg_temp.mk_game(pg_temp.uid('A'), 'free', null, 'completed', 18000, now());
    perform pg_temp.mk_round(v_g1, 1, 1, 4000, 4000);
    perform pg_temp.mk_round(v_g1, 2, 2, 2000, 2000);
    perform pg_temp.mk_round(v_g1, 3, 4, 0, 0, 0, true);
    perform pg_temp.mk_round(v_g1, 4, 5, 3000, 3000);
    -- an unfinished game on era e3 and another user's rounds must not count
    v_g2 := pg_temp.mk_game(pg_temp.uid('A'), 'free', null, 'in_progress', 0);
    perform pg_temp.mk_round(v_g2, 1, 6, 5000, 5000);
    v_g3 := pg_temp.mk_game(pg_temp.uid('B'), 'free', null, 'completed', 10000, now());
    perform pg_temp.mk_round(v_g3, 1, 1, 5000, 5000);

    v_r := pg_temp.call_as('A', 'select public.get_profile_overview()');
    v_ov := v_r->'resp';
    v_checks := v_checks || pg_temp.mk('T4.01', 'era a73_e1: (8000 + 4000) / 2 = 6000 over 2 rounds',
      (select (e.x->>'average_round_score')::int = 6000 and (e.x->>'rounds')::int = 2
       from jsonb_array_elements(v_ov->'eras') e(x) where e.x->>'era_id' = 'a73_e1'),
      v_ov->>'eras');
    v_checks := v_checks || pg_temp.mk('T4.02', 'era a73_e2: time-up round counts as 0: (0+6000)/2 = 3000',
      (select (e.x->>'average_round_score')::int = 3000 and (e.x->>'rounds')::int = 2
       from jsonb_array_elements(v_ov->'eras') e(x) where e.x->>'era_id' = 'a73_e2'));
    v_checks := v_checks || pg_temp.mk('T4.03', 'era a73_e3: only an unfinished game -> null, 0 rounds',
      (select e.x->'average_round_score' = 'null'::jsonb and (e.x->>'rounds')::int = 0
       from jsonb_array_elements(v_ov->'eras') e(x) where e.x->>'era_id' = 'a73_e3'));
    v_checks := v_checks || pg_temp.mk('T4.04', 'eras come in sort order (e1, e2, e3 at the end)',
      (select array_agg(e.x->>'era_id' order by e.ord)
       from jsonb_array_elements(v_ov->'eras') with ordinality e(x, ord)
       where e.x->>'era_id' like 'a73_%') = array['a73_e1', 'a73_e2', 'a73_e3']);
    v_checks := v_checks || pg_temp.mk_leak('T4.05', 'overview with rounds leaks no answer or internal field',
      v_ov, v_markers || array['A73SECRET', '12.3456789']);
    raise exception using errcode = 'P0001', message = '__a73_done__';
  exception when others then
    if sqlerrm <> '__a73_done__' then
      v_checks := v_checks || pg_temp.mk('T4', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T5 display name rules
  -- A11.0a: the client can no longer UPDATE display_name (public.set_profile
  -- is the only writer, tested in a11_0a_profile_identity_tests.sql). The
  -- table constraints stay and are exercised here as the table owner.
  -- =========================================================================
  begin
    v_step := 'T5';
    v_r := pg_temp.call_as('A', 'update public.profiles set display_name = ''Ada Lovelace'' where user_id = auth.uid() returning to_jsonb(display_name)');
    v_checks := v_checks || pg_temp.mk('T5.01', 'a permanent account cannot write display_name directly (A11.0a: 42501)',
      pg_temp.st(v_r) = '42501', pg_temp.err(v_r));
    update public.profiles set display_name = 'Çağrı Ünal İş' where user_id = pg_temp.uid('A');
    v_checks := v_checks || pg_temp.mk('T5.02', 'non-ASCII letters are fine for the table', true);
    update public.profiles set display_name = 'AB' where user_id = pg_temp.uid('A');
    v_checks := v_checks || pg_temp.mk('T5.03', '2 characters are accepted by the table', true);
    update public.profiles set display_name = repeat('a', 30) where user_id = pg_temp.uid('A');
    v_checks := v_checks || pg_temp.mk('T5.04', '30 characters are accepted by the table', true);

    for c in select * from (values
      ('T5.05', '1 character', '''A'''),
      ('T5.06', '31 characters', 'repeat(''a'', 31)'),
      ('T5.07', 'leading space (not trimmed)', '''  Ada'''),
      ('T5.08', 'trailing space (not trimmed)', '''Ada  '''),
      ('T5.09', 'empty string', ''''''),
      ('T5.10', 'control character (BEL)', 'E''Ad\u0007a'''),
      ('T5.11', 'control character (newline)', 'E''Ada\nLovelace'''),
      ('T5.12', 'C1 control character (U+0085)', 'E''Ad\u0085a'''),
      ('T5.13', 'line separator (U+2028)', 'E''Ad a''')
    ) v(id, label, expr)
    loop
      begin
        execute format('update public.profiles set display_name = %s where user_id = %L', c.expr, pg_temp.uid('A'));
        v_checks := v_checks || pg_temp.mk(c.id, c.label || ' is rejected (23514)', false, 'accepted');
      exception when others then
        v_checks := v_checks || pg_temp.mk(c.id, c.label || ' is rejected (23514)', sqlstate = '23514', sqlstate);
      end;
    end loop;
    v_checks := v_checks || pg_temp.mk('T5.14', 'the stored name is unchanged by the rejected writes',
      (select display_name from public.profiles where user_id = pg_temp.uid('A')) = repeat('a', 30));

    v_r := pg_temp.call_as('G', 'update public.profiles set display_name = ''Guest Name'' where user_id = auth.uid() returning to_jsonb(display_name)');
    v_checks := v_checks || pg_temp.mk('T5.15', 'a guest cannot set a display name (column privilege)',
      pg_temp.st(v_r) <> 'ok', pg_temp.err(v_r));
    v_r := pg_temp.call_as('A', format('update public.profiles set display_name = ''Hijack'' where user_id = %L returning to_jsonb(display_name)', pg_temp.uid('B')));
    v_checks := v_checks || pg_temp.mk('T5.16', 'another user''s name cannot be changed (A11.0a: 42501)',
      pg_temp.st(v_r) = '42501'
      and (select display_name from public.profiles where user_id = pg_temp.uid('B')) = 'B73NAME');
    v_checks := v_checks || pg_temp.mk('T5.17', 'the control-character constraint exists (not validated: old rows untouched)',
      exists (select 1 from pg_constraint where conname = 'profiles_display_name_no_control'
              and conrelid = 'public.profiles'::regclass and not convalidated));
    raise exception using errcode = 'P0001', message = '__a73_done__';
  exception when others then
    if sqlerrm <> '__a73_done__' then
      v_checks := v_checks || pg_temp.mk('T5', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T6 export
  -- =========================================================================
  begin
    v_step := 'T6';
    -- A: a completed game with rounds, an in-progress game played through the RPCs
    v_g1 := pg_temp.mk_game(pg_temp.uid('A'), 'free', null, 'completed', 9000, now() - interval '1 hour');
    perform pg_temp.mk_round(v_g1, 1, 1, 3000, 3000);
    perform pg_temp.mk_round(v_g1, 2, 2, 1500, 1500, 1);
    insert into public.game_era_filters (game_id, era_id) values (v_g1, 'a73_e1');
    v_r := pg_temp.call_as('A', 'select public.create_free_game(null, ''a73_region'', null, 60)');
    v_g2 := (v_r->'resp'->>'game_id')::uuid;
    v_p := pg_temp.play_round('A', v_g2, 1880, 13, 99);
    v_checks := v_checks || pg_temp.mk('T6.00', 'A plays one round of an open game', v_p ? 'submit', v_p::text);
    -- B has data too; ADM has a role granted by B
    perform pg_temp.mk_game(pg_temp.uid('B'), 'free', null, 'completed', 4242, now());
    insert into public.user_roles (user_id, role, granted_by) values (pg_temp.uid('ADM'), 'admin', pg_temp.uid('B'));

    v_r := pg_temp.call_as('A', 'select public.export_my_data()');
    v_ex := v_r->'resp';
    v_checks := v_checks || pg_temp.mk('T6.01', 'export works for a permanent account', pg_temp.err(v_r) = 'ok', pg_temp.err(v_r));
    v_checks := v_checks || pg_temp.mk('T6.02', 'version 1, generation time, account email, profile',
      (v_ex->>'version')::int = 1 and v_ex->>'generated_at' is not null
      and v_ex->'account'->>'email' = 'a7-3-user-a@example.invalid'
      and v_ex->'profile'->>'locale' = 'tr' and v_ex->'roles' = '[]'::jsonb, v_ex::text);
    v_checks := v_checks || pg_temp.mk('T6.03', 'both games of A are present, none of B',
      jsonb_array_length(v_ex->'games') = 2
      and not exists (select 1 from jsonb_array_elements(v_ex->'games') e(x)
                      where (e.x->>'id')::uuid not in (v_g1, v_g2)));
    v_checks := v_checks || pg_temp.mk('T6.04', 'completed game: answers present for both rounds',
      (select count(*) from jsonb_array_elements(
         (select e.x->'rounds' from jsonb_array_elements(v_ex->'games') e(x) where (e.x->>'id')::uuid = v_g1)) r(x)
       where r.x->'answer'->>'result_title_tr' = 'A73SECRET title tr') = 2);
    v_checks := v_checks || pg_temp.mk('T6.05', 'open game: the guessed round has NO answer',
      (select (r.x->'answer' is null or r.x->'answer' = 'null'::jsonb) and r.x->'guess' is not null
       from jsonb_array_elements(
         (select e.x->'rounds' from jsonb_array_elements(v_ex->'games') e(x) where (e.x->>'id')::uuid = v_g2)) r(x)
       limit 1));
    v_checks := v_checks || pg_temp.mk('T6.06', 'open game JSON holds no answer text or answer coordinates',
      position('A73SECRET' in (select e.x::text from jsonb_array_elements(v_ex->'games') e(x)
                               where (e.x->>'id')::uuid = v_g2)) = 0
      and position('98.7654321' in (select e.x::text from jsonb_array_elements(v_ex->'games') e(x)
                                    where (e.x->>'id')::uuid = v_g2)) = 0);
    v_checks := v_checks || pg_temp.mk_leak('T6.07', 'export carries no internal / secret field and no other user''s data',
      v_ex, v_markers || array['B73NAME', 'granted_by', 'merge', 'token', pg_temp.uid('B')::text]);
    v_checks := v_checks || pg_temp.mk_shape('T6.08', 'export has exactly the allowed fields',
      v_ex - 'games', array[
        'version', 'generated_at', 'account', 'account.email', 'account.created_at',
        'profile', 'profile.display_name', 'profile.locale', 'profile.avatar_id', 'profile.created_at', 'roles']);
    v_checks := v_checks || pg_temp.mk_shape('T6.09', 'game and round entries have exactly the allowed fields',
      jsonb_build_object('games', v_ex->'games'), array[
        'games', 'games[]', 'games[].id', 'games[].mode', 'games[].daily_date', 'games[].status',
        'games[].filters', 'games[].filters.era_ids', 'games[].filters.era_ids[]',
        'games[].filters.region_id', 'games[].filters.kind',
        'games[].round_time_limit_seconds', 'games[].total_score', 'games[].started_at', 'games[].finished_at',
        'games[].rounds', 'games[].rounds[]', 'games[].rounds[].round_number', 'games[].rounds[].started_at',
        'games[].rounds[].deadline_at', 'games[].rounds[].hints_revealed',
        'games[].rounds[].guess', 'games[].rounds[].guess.year', 'games[].rounds[].guess.lat',
        'games[].rounds[].guess.lng', 'games[].rounds[].guess.hints_used',
        'games[].rounds[].guess.year_score', 'games[].rounds[].guess.location_score',
        'games[].rounds[].guess.round_score', 'games[].rounds[].guess.distance_km',
        'games[].rounds[].guess.timed_out', 'games[].rounds[].guess.submitted_at',
        'games[].rounds[].answer', 'games[].rounds[].answer.year_min', 'games[].rounds[].answer.year_max',
        'games[].rounds[].answer.lat', 'games[].rounds[].answer.lng',
        'games[].rounds[].answer.result_title_tr', 'games[].rounds[].answer.result_title_en',
        'games[].rounds[].answer.location_label_tr', 'games[].rounds[].answer.location_label_en']);

    v_r := pg_temp.call_as('ADM', 'select public.export_my_data()');
    v_checks := v_checks || pg_temp.mk('T6.10', 'roles are exported without who granted them',
      v_r->'resp'->'roles'->0->>'role' = 'admin' and position('granted_by' in v_r::text) = 0
      and position(pg_temp.uid('B')::text in v_r::text) = 0, v_r::text);
    raise exception using errcode = 'P0001', message = '__a73_done__';
  exception when others then
    if sqlerrm <> '__a73_done__' then
      v_checks := v_checks || pg_temp.mk('T6', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T7 delete_my_account: refusals
  -- =========================================================================
  begin
    v_step := 'T7';
    v_gx1 := pg_temp.mk_game(pg_temp.uid('X'), 'free', null, 'completed', 5000, now());
    perform pg_temp.mk_round(v_gx1, 1, 1, 2500, 2500);

    for c in select * from (values
      ('T7.01', 'lower-case confirmation', '''delete'''),
      ('T7.02', 'padded confirmation', '''DELETE '''),
      ('T7.03', 'Turkish word', '''SİL'''),
      ('T7.04', 'empty confirmation', ''''''),
      ('T7.05', 'null confirmation', 'null')
    ) v(id, label, arg)
    loop
      v_r := pg_temp.call_as('X', format('select to_jsonb(public.delete_my_account(%s)::text)', c.arg));
      v_checks := v_checks || pg_temp.mk(c.id, c.label || ': 22023 confirm_mismatch',
        pg_temp.err(v_r) = '22023:confirm_mismatch', pg_temp.err(v_r));
    end loop;

    update auth.users set last_sign_in_at = now() - interval '16 minutes' where id = pg_temp.uid('X');
    v_r := pg_temp.call_as('X', 'select to_jsonb(public.delete_my_account(''DELETE'')::text)');
    v_checks := v_checks || pg_temp.mk('T7.06', 'sign-in 16 minutes ago: 55000 reauth_required',
      pg_temp.err(v_r) = '55000:reauth_required', pg_temp.err(v_r));
    update auth.users set last_sign_in_at = null where id = pg_temp.uid('X');
    v_r := pg_temp.call_as('X', 'select to_jsonb(public.delete_my_account(''DELETE'')::text)');
    v_checks := v_checks || pg_temp.mk('T7.07', 'no recorded sign-in: 55000 reauth_required',
      pg_temp.err(v_r) = '55000:reauth_required', pg_temp.err(v_r));
    update auth.users set last_sign_in_at = now() - interval '14 minutes' where id = pg_temp.uid('X');
    insert into public.user_roles (user_id, role) values (pg_temp.uid('ADM'), 'admin') on conflict do nothing;
    v_r := pg_temp.call_as('ADM', 'select to_jsonb(public.delete_my_account(''DELETE'')::text)');
    v_checks := v_checks || pg_temp.mk('T7.08', 'an admin account cannot be deleted: 55000 admin_account',
      pg_temp.err(v_r) = '55000:admin_account', pg_temp.err(v_r));
    v_checks := v_checks || pg_temp.mk('T7.09', 'after all refusals X and ADM still exist with their data',
      exists (select 1 from auth.users where id = pg_temp.uid('X'))
      and exists (select 1 from auth.users where id = pg_temp.uid('ADM'))
      and exists (select 1 from public.games where id = v_gx1)
      and exists (select 1 from public.user_roles where user_id = pg_temp.uid('ADM')));
    raise exception using errcode = 'P0001', message = '__a73_done__';
  exception when others then
    if sqlerrm <> '__a73_done__' then
      v_checks := v_checks || pg_temp.mk('T7', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T8 delete_my_account: the deletion itself
  -- =========================================================================
  begin
    v_step := 'T8';
    -- X: a completed and an open game with rounds / guesses / era filters
    v_gx1 := pg_temp.mk_game(pg_temp.uid('X'), 'free', null, 'completed', 5000, now());
    perform pg_temp.mk_round(v_gx1, 1, 1, 2500, 2500);
    perform pg_temp.mk_round(v_gx1, 2, 2, 100, 100);
    insert into public.game_era_filters (game_id, era_id) values (v_gx1, 'a73_e1');
    v_gx2 := pg_temp.mk_game(pg_temp.uid('X'), 'daily', v_today, 'in_progress', 0);
    perform pg_temp.mk_round(v_gx2, 1, 6, 1000, 1000);
    -- tickets: one X issued (source), one a guest issued and X used
    insert into private.merge_tickets (token_hash, source_user_id, created_at, expires_at)
    values (sha256(convert_to('x-source', 'utf8')), pg_temp.uid('X'), now(), now() + interval '30 minutes');
    insert into private.merge_tickets (token_hash, source_user_id, created_at, expires_at, used_at, used_by)
    values (sha256(convert_to('g-used-by-x', 'utf8')), pg_temp.uid('G'), now(), now() + interval '30 minutes',
            now(), pg_temp.uid('X'));
    -- an identity row (skipped quietly when this auth schema wants other columns)
    begin
      insert into auth.identities (provider_id, user_id, identity_data, provider)
      values ('73-x-identity', pg_temp.uid('X'), '{"sub":"73-x-identity"}'::jsonb, 'email');
      v_ident := true;
    exception when others then
      v_ident := false;
    end;
    -- Y and B: data that must survive; Y holds a role granted by X
    v_gy := pg_temp.mk_game(pg_temp.uid('Y'), 'free', null, 'completed', 7000, now());
    perform pg_temp.mk_round(v_gy, 1, 3, 3500, 3500);
    perform pg_temp.mk_game(pg_temp.uid('B'), 'free', null, 'completed', 1111, now());
    insert into public.user_roles (user_id, role, granted_by) values (pg_temp.uid('Y'), 'admin', pg_temp.uid('X'));
    select count(*) into v_rounds_before from public.rounds r
      join public.games g on g.id = r.game_id where g.user_id <> pg_temp.uid('X');

    -- a sign-in 14 minutes ago is still fresh enough
    update auth.users set last_sign_in_at = now() - interval '14 minutes' where id = pg_temp.uid('X');
    v_r := pg_temp.call_as('X', 'select to_jsonb(public.delete_my_account(''DELETE'')::text)');
    v_checks := v_checks || pg_temp.mk('T8.01', 'a confirmed, non-admin delete with a 14-minute-old sign-in succeeds',
      pg_temp.err(v_r) = 'ok', pg_temp.err(v_r));
    v_checks := v_checks || pg_temp.mk('T8.02', 'no auth user, profile, game, round, guess or era filter of X is left',
      not exists (select 1 from auth.users where id = pg_temp.uid('X'))
      and not exists (select 1 from public.profiles where user_id = pg_temp.uid('X'))
      and not exists (select 1 from public.games where user_id = pg_temp.uid('X'))
      and not exists (select 1 from public.rounds where game_id in (v_gx1, v_gx2))
      and not exists (select 1 from public.guesses gs join public.rounds r on r.id = gs.round_id where r.game_id in (v_gx1, v_gx2))
      and not exists (select 1 from public.game_era_filters where game_id in (v_gx1, v_gx2)));
    v_checks := v_checks || pg_temp.mk('T8.03', 'no ticket issued by X is left; a ticket X used stays with used_by = null',
      not exists (select 1 from private.merge_tickets where source_user_id = pg_temp.uid('X'))
      and (select used_by is null and used_at is not null from private.merge_tickets
           where token_hash = sha256(convert_to('g-used-by-x', 'utf8'))));
    v_checks := v_checks || pg_temp.mk('T8.03b', 'the ticket X used is still marked used (used_at kept)',
      (select used_at is not null from private.merge_tickets
       where token_hash = sha256(convert_to('g-used-by-x', 'utf8'))));
    v_checks := v_checks || pg_temp.mk('T8.04', 'a role X granted to Y stays, with granted_by = null',
      (select granted_by is null from public.user_roles where user_id = pg_temp.uid('Y')));
    v_checks := v_checks || pg_temp.mk('T8.05', 'the auth identity of X is gone' || case when v_ident then '' else ' (identity row could not be created here: skipped)' end,
      not v_ident or not exists (select 1 from auth.identities where user_id = pg_temp.uid('X')));
    v_checks := v_checks || pg_temp.mk('T8.06', 'other users keep everything (games, rounds, roles)',
      exists (select 1 from public.games where id = v_gy)
      and (select count(*) from public.rounds r join public.games g on g.id = r.game_id
           where g.user_id <> pg_temp.uid('X')) = v_rounds_before
      and exists (select 1 from public.user_roles where user_id = pg_temp.uid('Y'))
      and exists (select 1 from public.games where user_id = pg_temp.uid('B') and total_score = 1111));
    v_checks := v_checks || pg_temp.mk('T8.07', 'no foreign key towards user data blocks or keeps rows (catalog)',
      not exists (
        select 1 from pg_constraint con
        join pg_class cl on cl.oid = con.conrelid
        join pg_namespace n on n.oid = cl.relnamespace
        where con.contype = 'f' and n.nspname in ('public', 'private')
          and con.confrelid in ('auth.users'::regclass, 'public.profiles'::regclass,
                                'public.games'::regclass, 'public.rounds'::regclass)
          and con.confdeltype not in ('c', 'n')));

    -- the old access token cannot do anything any more
    v_r := pg_temp.call_as('X', 'select public.get_profile_overview()');
    v_checks := v_checks || pg_temp.mk('T8.08', 'a stale token of X: the profile RPCs refuse (not_permanent)',
      pg_temp.err(v_r) = '55000:not_permanent', pg_temp.err(v_r));
    v_r := pg_temp.call_as('X', 'select public.create_free_game(null, ''a73_region'', null, 60)');
    v_checks := v_checks || pg_temp.mk('T8.09', 'a stale token of X cannot create a game',
      pg_temp.st(v_r) <> 'ok' and not exists (select 1 from public.games where user_id = pg_temp.uid('X')),
      pg_temp.err(v_r));
    v_r := pg_temp.call_as('X', 'select to_jsonb(public.delete_my_account(''DELETE'')::text)');
    v_checks := v_checks || pg_temp.mk('T8.10', 'deleting again is refused',
      pg_temp.st(v_r) <> 'ok', pg_temp.err(v_r));
    raise exception using errcode = 'P0001', message = '__a73_done__';
  exception when others then
    if sqlerrm <> '__a73_done__' then
      v_checks := v_checks || pg_temp.mk('T8', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T9 the functions themselves (catalog)
  -- =========================================================================
  begin
    v_step := 'T9';
    v_checks := v_checks || pg_temp.mk('T9.01', 'three RPCs: SECURITY DEFINER, search_path empty, not strict, owner postgres',
      (select count(*) from pg_proc p
       where p.oid in ('public.get_profile_overview()'::regprocedure, 'public.export_my_data()'::regprocedure,
                       'public.delete_my_account(text)'::regprocedure)
         and p.prosecdef and not p.proisstrict and 'search_path=""' = any (p.proconfig)
         and pg_get_userbyid(p.proowner) = 'postgres') = 3);
    v_checks := v_checks || pg_temp.mk('T9.02', 'return types: jsonb, jsonb, void',
      (select p.prorettype from pg_proc p where p.oid = 'public.get_profile_overview()'::regprocedure) = 'jsonb'::regtype
      and (select p.prorettype from pg_proc p where p.oid = 'public.export_my_data()'::regprocedure) = 'jsonb'::regtype
      and (select p.prorettype from pg_proc p where p.oid = 'public.delete_my_account(text)'::regprocedure) = 'void'::regtype);
    v_checks := v_checks || pg_temp.mk('T9.03', 'EXECUTE: authenticated yes; anon, service_role no',
      has_function_privilege('authenticated', 'public.get_profile_overview()', 'EXECUTE')
      and has_function_privilege('authenticated', 'public.export_my_data()', 'EXECUTE')
      and has_function_privilege('authenticated', 'public.delete_my_account(text)', 'EXECUTE')
      and not has_function_privilege('anon', 'public.get_profile_overview()', 'EXECUTE')
      and not has_function_privilege('anon', 'public.export_my_data()', 'EXECUTE')
      and not has_function_privilege('anon', 'public.delete_my_account(text)', 'EXECUTE')
      and not has_function_privilege('service_role', 'public.get_profile_overview()', 'EXECUTE')
      and not has_function_privilege('service_role', 'public.export_my_data()', 'EXECUTE')
      and not has_function_privilege('service_role', 'public.delete_my_account(text)', 'EXECUTE'));
    v_checks := v_checks || pg_temp.mk('T9.04', 'private.require_permanent_uid is closed to every client role',
      not has_function_privilege('authenticated', 'private.require_permanent_uid()', 'EXECUTE')
      and not has_function_privilege('anon', 'private.require_permanent_uid()', 'EXECUTE')
      and not has_function_privilege('service_role', 'private.require_permanent_uid()', 'EXECUTE'));
    v_checks := v_checks || pg_temp.mk('T9.05', 'no new client table access: still 9 policies in public',
      (select count(*) from pg_policies where schemaname = 'public') = 9);
    raise exception using errcode = 'P0001', message = '__a73_done__';
  exception when others then
    if sqlerrm <> '__a73_done__' then
      v_checks := v_checks || pg_temp.mk('T9', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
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

  raise exception using
    errcode = 'P0001',
    message = format(
      E'A7.3 profile tests: %s passed, %s failed, 0 skipped. (Intentional error: everything is rolled back.)\n%s',
      v_passed, v_failed, v_report
    );
end;
$do$;

rollback;
