-- A5.5 tests: public.get_game_summary(game_id) (Game Over screen).
--
-- SAFE TO RUN: nothing is kept. Everything runs inside one transaction and the
-- script ALWAYS ends with an intentional error, which rolls back all fixture
-- and test rows. The error message IS the report:
--   "A5.5 game summary tests: N passed, 0 failed, 0 skipped ..." -> all good
--   any line starting with FAIL                                  -> a rule is missing/wrong
-- Run in Supabase Dashboard -> SQL Editor. Dry run (before db push): paste the
-- two A5.5 migrations right after the first `begin;` line below, then the rest.
--
-- Fixture (inside the transaction): every existing image is set to 'draft';
-- 10 published images: 1-5 in region a55_region (1-3 real, 4-5 AI), 6-10 in
-- region a55_other. Today's Daily set is created by hand = images 6-10, so a
-- Free Play game filtered to a55_region has exactly the images 1-5.
--
-- Secret markers (must never appear in any response):
--   A55PROMPT ai_prompt, A55MODEL ai_model, A55INTERNAL images.internal_title,
--   A55HINT hint cards, A55SRC / A55AUTHOR / A55LICENSE attribution.
-- A55SECRET is in the answer titles and locations: allowed ONLY in the summary
-- of a finished game.
--
-- Actors: A, B (users), G (guest = anonymous sign-in), NOSUB (authenticated
-- without sub), anon, service_role.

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
    when 'A' then '{"sub":"55000000-0000-4000-8000-00000000000a","role":"authenticated","is_anonymous":false}'
    when 'B' then '{"sub":"55000000-0000-4000-8000-00000000000b","role":"authenticated","is_anonymous":false}'
    when 'G' then '{"sub":"55000000-0000-4000-8000-00000000000c","role":"authenticated","is_anonymous":true}'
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

create function pg_temp.img(p_n integer)
returns uuid
language sql
as $f$
  select ('55100000-0000-4000-8000-0000000000' || lpad(p_n::text, 2, '0'))::uuid
$f$;

-- Plays one round as an actor: start_round, p_hints x reveal_hint, then a guess
-- (or, with p_timeout, the round is moved past its deadline and the empty
-- "time is up" notice is sent). Returns {round_id, submit}.
create function pg_temp.play_round(p_actor text, p_game uuid, p_year integer, p_lat double precision,
                                   p_lng double precision, p_hints integer default 0,
                                   p_timeout boolean default false)
returns jsonb
language plpgsql
as $f$
declare
  v_r jsonb;
  v_round uuid;
  v_s jsonb;
  v_i integer;
begin
  v_r := pg_temp.call_as(p_actor, format('select public.start_round(%L)', p_game));
  if not (v_r->>'ok')::boolean then
    return jsonb_build_object('error', 'start_round: ' || pg_temp.err(v_r));
  end if;
  v_round := (v_r->'resp'->'round'->>'round_id')::uuid;
  for v_i in 1..p_hints loop
    v_s := pg_temp.call_as(p_actor, format('select public.reveal_hint(%L)', v_round));
    if not (v_s->>'ok')::boolean then
      return jsonb_build_object('error', 'reveal_hint: ' || pg_temp.err(v_s));
    end if;
  end loop;
  if p_timeout then
    update public.rounds
    set started_at = started_at - interval '1000 seconds',
        deadline_at = deadline_at - interval '1000 seconds'
    where id = v_round;
    v_s := pg_temp.call_as(p_actor, format('select public.submit_guess(%L, null, null, null)', v_round));
  else
    v_s := pg_temp.call_as(p_actor, format('select public.submit_guess(%L, %s, %s, %s)',
                                           v_round, p_year, p_lat, p_lng));
  end if;
  if not (v_s->>'ok')::boolean then
    return jsonb_build_object('error', 'submit_guess: ' || pg_temp.err(v_s));
  end if;
  return jsonb_build_object('round_id', v_round, 'submit', v_s->'resp');
end;
$f$;

do $do$
declare
  c_a uuid := '55000000-0000-4000-8000-00000000000a';
  c_b uuid := '55000000-0000-4000-8000-00000000000b';
  c_g uuid := '55000000-0000-4000-8000-00000000000c';

  c_paths constant text[] := array[
    'game', 'game.game_id', 'game.mode', 'game.daily_date', 'game.filter_region_id',
    'game.filter_kind', 'game.total_score', 'game.round_count', 'game.finished_at',
    'rounds', 'rounds[]', 'rounds[].round_number',
    'rounds[].image', 'rounds[].image.storage_key', 'rounds[].image.kind',
    'rounds[].image.width', 'rounds[].image.height',
    'rounds[].answer', 'rounds[].answer.year_min', 'rounds[].answer.year_max',
    'rounds[].answer.lat', 'rounds[].answer.lng',
    'rounds[].answer.location_label_tr', 'rounds[].answer.location_label_en',
    'rounds[].answer.result_title_tr', 'rounds[].answer.result_title_en',
    'rounds[].guess', 'rounds[].guess.year', 'rounds[].guess.lat', 'rounds[].guess.lng',
    'rounds[].timed_out',
    'rounds[].score', 'rounds[].score.year_score', 'rounds[].score.location_score',
    'rounds[].score.hint_penalty', 'rounds[].score.round_score',
    'rounds[].score.year_error', 'rounds[].score.distance_km',
    'rounds[].story'];  -- A11.2 (null here: the fixture has no story)
  c_forbidden constant text[] := array[
    'A55PROMPT', 'A55MODEL', 'A55INTERNAL', 'A55HINT', 'A55SRC', 'A55AUTHOR', 'A55LICENSE',
    'ai_prompt', 'internal_title', 'source_url', 'acceptance_radius_km'];
  c_nobody constant text := '55000000-0000-4000-8000-0000000000ff';

  v_today date;
  v_checks jsonb := '[]';
  v_step text := 'fixtures';
  v_r jsonb;
  v_p jsonb;
  v_g1 uuid;
  v_g2 uuid;
  v_game uuid;
  v_sum jsonb;
  v_sum2 jsonb;
  v_rd jsonb;
  v_total integer;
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
      (c_a, 'authenticated', 'authenticated', 'a5-5-user-a@example.invalid'),
      (c_b, 'authenticated', 'authenticated', 'a5-5-user-b@example.invalid'),
      (c_g, 'authenticated', 'authenticated', null);

    v_today := private.daily_date_at(now());

    delete from public.games where mode = 'daily';
    delete from public.daily_challenge_images;
    delete from public.daily_challenges;
    update public.images set status = 'draft' where status <> 'draft';

    insert into public.eras (id, sort_order, is_active) values ('a55_era', 955, true);
    insert into public.regions (id, sort_order, is_active, scoring_scale_km)
    values ('a55_region', 955, true, 200), ('a55_other', 956, true, 200);

    insert into public.images
      (id, kind, status, era_id, region_id, country_code, storage_key, width, height, internal_title,
       ai_check_clothing, ai_check_architecture, ai_check_objects_text)
    select pg_temp.img(n),
           (case when n in (4, 5) then 'ai' else 'real' end)::public.image_kind,
           'published'::public.image_status, 'a55_era',
           case when n <= 5 then 'a55_region' else 'a55_other' end, 'MM',
           md5('a55-test-img-' || n) || '.webp', 1600, 1000 + n, 'A55INTERNAL title ' || n,
           n in (4, 5), n in (4, 5), n in (4, 5)
    from generate_series(1, 10) n;

    insert into public.image_answers
      (image_id, kind, year_min, year_max, lat, lng, acceptance_radius_km,
       location_label_tr, location_label_en, result_title_tr, result_title_en,
       source_url, author, license, ai_model, ai_prompt, ai_generated_on)
    select i.id, i.kind, 1873, 1877, 12.3456789, 98.7654321, 7.25,
           'A55SECRET loc tr', 'A55SECRET loc en', 'A55SECRET title tr', 'A55SECRET title en',
           case when i.kind = 'real' then 'https://example.org/A55SRC/' || i.height end,
           case when i.kind = 'real' then 'A55AUTHOR' end,
           case when i.kind = 'real' then 'A55LICENSE' end,
           case when i.kind = 'ai' then 'A55MODEL' end,
           case when i.kind = 'ai' then 'A55PROMPT' end,
           case when i.kind = 'ai' then date '2026-01-01' end
    from public.images i
    where i.id::text like '55100000-0000-4000-8000-%';

    insert into public.image_hints (image_id, position, title_tr, title_en, body_tr, body_en)
    select i.id, p, 'A55HINT' || p || ' title tr', 'A55HINT' || p || ' title en',
           'A55HINT' || p || ' body tr', 'A55HINT' || p || ' body en'
    from public.images i
    cross join generate_series(1, 3) p
    where i.id::text like '55100000-0000-4000-8000-%';

    -- Today's Daily set by hand (images 6-10): Free Play on a55_region keeps 1-5.
    insert into public.daily_challenges (challenge_date) values (v_today);
    insert into public.daily_challenge_images (challenge_date, position, image_id)
    select v_today, n - 5, pg_temp.img(n) from generate_series(6, 10) n;

    set constraints all immediate;
    set constraints all deferred;
  exception when others then
    raise exception 'Fixture error (%): % (%)', v_step, sqlerrm, sqlstate;
  end;

  -- =========================================================================
  -- T1 unfinished / abandoned / unknown / not allowed
  -- =========================================================================
  begin
    v_step := 'T1';
    v_r := pg_temp.call_as('A', 'select public.create_free_game(null, ''a55_region'', null, 60)');
    v_g1 := (v_r->'resp'->>'game_id')::uuid;
    v_checks := v_checks || pg_temp.mk('T1.00', 'A creates a free game', pg_temp.err(v_r) = 'ok', pg_temp.err(v_r));

    v_r := pg_temp.call_as('A', format('select public.get_game_summary(%L)', v_g1));
    v_checks := v_checks || pg_temp.mk('T1.01', 'game without rounds: 55000 game_not_finished, no detail/hint',
      pg_temp.err(v_r) = '55000:game_not_finished', pg_temp.err(v_r));

    v_p := pg_temp.play_round('A', v_g1, 1875, 12.3456789, 98.7654321);
    v_r := pg_temp.call_as('A', format('select public.get_game_summary(%L)', v_g1));
    v_checks := v_checks || pg_temp.mk('T1.02', 'in_progress game after 1 guessed round: still 55000 game_not_finished',
      pg_temp.err(v_r) = '55000:game_not_finished', coalesce(v_p->>'error', pg_temp.err(v_r)));
    v_checks := v_checks || pg_temp.mk('T1.03', 'the error carries no answer data',
      position('A55SECRET' in v_r::text) = 0 and position('12.3456789' in v_r::text) = 0 and not (v_r ? 'resp'));

    -- A second free game abandons the first one.
    v_r := pg_temp.call_as('A', 'select public.create_free_game(null, ''a55_region'', null, 60)');
    v_g2 := (v_r->'resp'->>'game_id')::uuid;
    v_checks := v_checks || pg_temp.mk('T1.04', 'the first game is abandoned by the second',
      (select status::text from public.games where id = v_g1) = 'abandoned');
    v_r := pg_temp.call_as('A', format('select public.get_game_summary(%L)', v_g1));
    v_checks := v_checks || pg_temp.mk('T1.05', 'abandoned game: 55000 game_not_finished',
      pg_temp.err(v_r) = '55000:game_not_finished', pg_temp.err(v_r));

    v_r := pg_temp.call_as('A', format('select public.get_game_summary(%L)', c_nobody));
    v_checks := v_checks || pg_temp.mk('T1.06', 'unknown game id: P0002 game_not_found',
      pg_temp.err(v_r) = 'P0002:game_not_found', pg_temp.err(v_r));
    v_r := pg_temp.call_as('B', format('select public.get_game_summary(%L)', v_g2));
    v_checks := v_checks || pg_temp.mk('T1.07', 'someone else''s game: the same answer as an unknown game',
      pg_temp.err(v_r) = 'P0002:game_not_found', pg_temp.err(v_r));
    v_r := pg_temp.call_as('A', 'select public.get_game_summary(null)');
    v_checks := v_checks || pg_temp.mk('T1.08', 'null game id: P0002 game_not_found',
      pg_temp.err(v_r) = 'P0002:game_not_found', pg_temp.err(v_r));
    v_r := pg_temp.call_as('NOSUB', format('select public.get_game_summary(%L)', v_g2));
    v_checks := v_checks || pg_temp.mk('T1.09', 'authenticated without sub: 42501 not_authenticated',
      pg_temp.err(v_r) = '42501:not_authenticated', pg_temp.err(v_r));
    v_r := pg_temp.call_as('anon', format('select public.get_game_summary(%L)', v_g2));
    v_checks := v_checks || pg_temp.mk('T1.10', 'anon cannot execute', pg_temp.st(v_r) = '42501', pg_temp.err(v_r));
    v_r := pg_temp.call_as('service_role', format('select public.get_game_summary(%L)', v_g2));
    v_checks := v_checks || pg_temp.mk('T1.11', 'service_role cannot execute', pg_temp.st(v_r) = '42501', pg_temp.err(v_r));
    raise exception using errcode = 'P0001', message = '__a55_done__';
  exception when others then
    if sqlerrm <> '__a55_done__' then
      v_checks := v_checks || pg_temp.mk('T1', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T2 a finished Free Play game: hints, in-range guess, miss, timeout
  -- =========================================================================
  begin
    v_step := 'T2';
    v_r := pg_temp.call_as('A', 'select public.create_free_game(null, ''a55_region'', null, 60)');
    v_game := (v_r->'resp'->>'game_id')::uuid;

    v_p := pg_temp.play_round('A', v_game, 1875, 12.3456789, 98.7654321, 2);          -- r1: exact, 2 hints
    v_checks := v_checks || pg_temp.mk('T2.00a', 'round 1 played', v_p ? 'submit', v_p::text);
    v_p := pg_temp.play_round('A', v_game, 1880, 13, 99);                              -- r2: 3 years off
    v_checks := v_checks || pg_temp.mk('T2.00b', 'round 2 played', v_p ? 'submit', v_p::text);
    v_p := pg_temp.play_round('A', v_game, null, null, null, 0, true);                 -- r3: time up
    v_checks := v_checks || pg_temp.mk('T2.00c', 'round 3 timed out', v_p ? 'submit', v_p::text);

    v_r := pg_temp.call_as('A', format('select public.get_game_summary(%L)', v_game));
    v_checks := v_checks || pg_temp.mk('T2.01', 'after 3 of 5 rounds: still 55000 game_not_finished',
      pg_temp.err(v_r) = '55000:game_not_finished', pg_temp.err(v_r));

    v_p := pg_temp.play_round('A', v_game, 1868, -30, -60);                            -- r4: 5 years off, far
    v_checks := v_checks || pg_temp.mk('T2.00d', 'round 4 played', v_p ? 'submit', v_p::text);
    v_p := pg_temp.play_round('A', v_game, 1877, 12.3456789, 98.7654321, 3);          -- r5: exact, 3 hints
    v_checks := v_checks || pg_temp.mk('T2.00e', 'round 5 played', v_p ? 'submit', v_p::text);
    v_checks := v_checks || pg_temp.mk('T2.02', 'the game is completed',
      (select status::text from public.games where id = v_game) = 'completed');

    v_r := pg_temp.call_as('A', format('select public.get_game_summary(%L)', v_game));
    v_checks := v_checks || pg_temp.mk('T2.03', 'get_game_summary succeeds for the owner', pg_temp.err(v_r) = 'ok', pg_temp.err(v_r));
    v_sum := v_r->'resp';
    v_checks := v_checks || pg_temp.mk_shape('T2.04', v_sum, c_paths);
    v_checks := v_checks || pg_temp.mk_leak('T2.05', v_sum, c_forbidden);
    v_checks := v_checks || pg_temp.mk('T2.06', 'answer texts are present (game is finished)',
      position('A55SECRET' in v_sum::text) > 0);

    v_total := (select coalesce(sum(gs.round_score), 0) from public.rounds r
                join public.guesses gs on gs.round_id = r.id where r.game_id = v_game);
    v_checks := v_checks || pg_temp.mk('T2.07', 'game block: free, no daily date / filters kind, region a55_region, 5 rounds, total = sum',
      v_sum->'game'->>'mode' = 'free' and v_sum->'game'->'daily_date' = 'null'::jsonb
      and v_sum->'game'->>'filter_region_id' = 'a55_region' and v_sum->'game'->'filter_kind' = 'null'::jsonb
      and (v_sum->'game'->>'round_count')::int = 5
      and (v_sum->'game'->>'total_score')::int = v_total
      and (v_sum->'game'->>'game_id')::uuid = v_game
      and v_sum->'game'->>'finished_at' is not null,
      v_sum->>'game');
    v_checks := v_checks || pg_temp.mk('T2.08', '5 rounds in order 1..5',
      jsonb_array_length(v_sum->'rounds') = 5
      and (select array_agg((e.x->>'round_number')::int order by e.ord)
           from jsonb_array_elements(v_sum->'rounds') with ordinality e(x, ord)) = array[1, 2, 3, 4, 5]);

    v_checks := v_checks || pg_temp.mk('T2.09', 'scores, penalty, timed_out and distance equal the guesses rows',
      not exists (
        select 1
        from jsonb_array_elements(v_sum->'rounds') e(x)
        join public.rounds r on r.game_id = v_game and r.round_number = (e.x->>'round_number')::int
        join public.guesses gs on gs.round_id = r.id
        where (e.x->'score'->>'year_score')::int <> gs.year_score
           or (e.x->'score'->>'location_score')::int <> gs.location_score
           or (e.x->'score'->>'round_score')::int <> gs.round_score
           or (e.x->'score'->>'hint_penalty')::int <> 500 * gs.hints_used
           or (e.x->>'timed_out')::boolean <> gs.timed_out
           or abs(coalesce((e.x->'score'->>'distance_km')::double precision, -1) - coalesce(gs.distance_km, -1)) > 1e-6
      ));
    v_checks := v_checks || pg_temp.mk('T2.10', 'every round shows the image of the played round (key, kind)',
      not exists (
        select 1
        from jsonb_array_elements(v_sum->'rounds') e(x)
        join public.rounds r on r.game_id = v_game and r.round_number = (e.x->>'round_number')::int
        join public.images i on i.id = r.image_id
        where e.x->'image'->>'storage_key' <> i.storage_key or e.x->'image'->>'kind' <> i.kind::text
      ));

    v_rd := v_sum->'rounds'->0;
    v_checks := v_checks || pg_temp.mk('T2.11', 'round 1: in range -> year_error 0, penalty 1000, round 9000',
      (v_rd->'score'->>'year_error')::numeric = 0 and (v_rd->'score'->>'hint_penalty')::int = 1000
      and (v_rd->'score'->>'round_score')::int = 9000 and (v_rd->'guess'->>'year')::int = 1875, v_rd::text);
    v_rd := v_sum->'rounds'->1;
    v_checks := v_checks || pg_temp.mk('T2.12', 'round 2: 1880 vs 1873-1877 -> year_error 3, no hints',
      (v_rd->'score'->>'year_error')::numeric = 3 and (v_rd->'score'->>'hint_penalty')::int = 0
      and (v_rd->'score'->>'distance_km')::numeric > 0, v_rd::text);
    v_rd := v_sum->'rounds'->2;
    v_checks := v_checks || pg_temp.mk('T2.13', 'round 3: timed out -> guess null, year_error null, distance null, 0 points',
      (v_rd->>'timed_out')::boolean and v_rd->'guess' = 'null'::jsonb
      and v_rd->'score'->'year_error' = 'null'::jsonb and v_rd->'score'->'distance_km' = 'null'::jsonb
      and (v_rd->'score'->>'round_score')::int = 0, v_rd::text);
    v_rd := v_sum->'rounds'->3;
    v_checks := v_checks || pg_temp.mk('T2.14', 'round 4: 1868 vs 1873-1877 -> year_error 5',
      (v_rd->'score'->>'year_error')::numeric = 5 and (v_rd->'guess'->>'lat')::numeric = -30, v_rd::text);
    v_rd := v_sum->'rounds'->4;
    v_checks := v_checks || pg_temp.mk('T2.15', 'round 5: 3 hints -> penalty 1500, round 8500',
      (v_rd->'score'->>'hint_penalty')::int = 1500 and (v_rd->'score'->>'round_score')::int = 8500, v_rd::text);

    v_r := pg_temp.call_as('A', format('select public.get_game_summary(%L)', v_game));
    v_sum2 := v_r->'resp';
    v_checks := v_checks || pg_temp.mk('T2.16', 'a second call gives the same answer', v_sum2 = v_sum);

    v_r := pg_temp.call_as('B', format('select public.get_game_summary(%L)', v_game));
    v_checks := v_checks || pg_temp.mk('T2.17', 'B cannot read A''s finished game (P0002 game_not_found, no data)',
      pg_temp.err(v_r) = 'P0002:game_not_found' and position('A55SECRET' in v_r::text) = 0, pg_temp.err(v_r));
    raise exception using errcode = 'P0001', message = '__a55_done__';
  exception when others then
    if sqlerrm <> '__a55_done__' then
      v_checks := v_checks || pg_temp.mk('T2', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T3 a finished Daily game (guest)
  -- =========================================================================
  begin
    v_step := 'T3';
    v_r := pg_temp.call_as('G', 'select public.start_daily_game()');
    v_game := (v_r->'resp'->>'game_id')::uuid;
    v_checks := v_checks || pg_temp.mk('T3.00', 'guest starts today''s daily game', pg_temp.err(v_r) = 'ok', pg_temp.err(v_r));

    v_r := pg_temp.call_as('G', format('select public.get_game_summary(%L)', v_game));
    v_checks := v_checks || pg_temp.mk('T3.01', 'unfinished daily game: 55000 game_not_finished',
      pg_temp.err(v_r) = '55000:game_not_finished', pg_temp.err(v_r));

    for v_step in select 'round ' || n from generate_series(1, 5) n loop
      v_p := pg_temp.play_round('G', v_game, 1875, 12.3456789, 98.7654321);
      if v_p ? 'error' then
        v_checks := v_checks || pg_temp.mk('T3.02', 'daily ' || v_step, false, v_p->>'error');
      end if;
    end loop;
    v_step := 'T3 summary';

    v_r := pg_temp.call_as('G', format('select public.get_game_summary(%L)', v_game));
    v_checks := v_checks || pg_temp.mk('T3.03', 'finished daily game: summary succeeds', pg_temp.err(v_r) = 'ok', pg_temp.err(v_r));
    v_sum := v_r->'resp';
    v_checks := v_checks || pg_temp.mk_shape('T3.04', v_sum, c_paths);
    v_checks := v_checks || pg_temp.mk_leak('T3.05', v_sum, c_forbidden);
    v_checks := v_checks || pg_temp.mk('T3.06', 'game block: daily, today, no region/kind, 5 rounds, 50000 max',
      v_sum->'game'->>'mode' = 'daily' and (v_sum->'game'->>'daily_date')::date = v_today
      and v_sum->'game'->'filter_region_id' = 'null'::jsonb and (v_sum->'game'->>'round_count')::int = 5
      and (v_sum->'game'->>'total_score')::int between 0 and 50000, v_sum->>'game');
    v_checks := v_checks || pg_temp.mk('T3.07', 'rounds show the day''s set in order (images 6-10)',
      (select jsonb_agg(e.x->'image'->>'storage_key' order by e.ord)
       from jsonb_array_elements(v_sum->'rounds') with ordinality e(x, ord))
      = (select jsonb_agg(i.storage_key order by d.position)
         from public.daily_challenge_images d join public.images i on i.id = d.image_id
         where d.challenge_date = v_today));
    v_checks := v_checks || pg_temp.mk('T3.08', 'daily rounds have no hint penalty',
      not exists (select 1 from jsonb_array_elements(v_sum->'rounds') e(x)
                  where (e.x->'score'->>'hint_penalty')::int <> 0));
    raise exception using errcode = 'P0001', message = '__a55_done__';
  exception when others then
    if sqlerrm <> '__a55_done__' then
      v_checks := v_checks || pg_temp.mk('T3', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T4 the function itself (catalog)
  -- =========================================================================
  begin
    v_step := 'T4';
    v_checks := v_checks || pg_temp.mk('T4.01', 'SECURITY DEFINER, search_path empty, jsonb, not strict, stable',
      exists (select 1 from pg_proc p where p.oid = 'public.get_game_summary(uuid)'::regprocedure
              and p.prosecdef and not p.proisstrict and p.prorettype = 'jsonb'::regtype
              and p.provolatile = 's' and 'search_path=""' = any (p.proconfig)));
    v_checks := v_checks || pg_temp.mk('T4.02', 'EXECUTE: authenticated yes; anon, service_role no',
      has_function_privilege('authenticated', 'public.get_game_summary(uuid)', 'EXECUTE')
      and not has_function_privilege('anon', 'public.get_game_summary(uuid)', 'EXECUTE')
      and not has_function_privilege('service_role', 'public.get_game_summary(uuid)', 'EXECUTE'));
    v_checks := v_checks || pg_temp.mk('T4.03', 'clients still cannot read images / image_answers / image_hints',
      not has_table_privilege('authenticated', 'public.images', 'SELECT')
      and not has_table_privilege('authenticated', 'public.image_answers', 'SELECT')
      and not has_table_privilege('authenticated', 'public.image_hints', 'SELECT'));
    raise exception using errcode = 'P0001', message = '__a55_done__';
  exception when others then
    if sqlerrm <> '__a55_done__' then
      v_checks := v_checks || pg_temp.mk('T4', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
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
      E'A5.5 game summary tests: %s passed, %s failed, 0 skipped. (Intentional error: everything is rolled back.)\n%s',
      v_passed, v_failed, v_report
    );
end;
$do$;

rollback;
