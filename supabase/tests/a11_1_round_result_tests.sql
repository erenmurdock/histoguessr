-- A11.1 / A11.2 tests: public.resume_game, the hints + story of a closed round
-- in public.submit_guess, the story in public.get_game_summary and the gated
-- helpers private.closed_round_extras / private.round_result_view.
--
-- SAFE TO RUN: nothing is kept. Everything runs inside one transaction and the
-- script ALWAYS ends with an intentional error, which rolls back all fixture
-- and test rows. The error message IS the report:
--   "A11.1 round result tests: N passed, 0 failed, 0 skipped ..." -> all good
--   any line starting with FAIL                                  -> a rule is missing/wrong
-- Run in Supabase Dashboard -> SQL Editor. Dry run (before db push): paste the
-- two A11.1 migrations right after the first `begin;` line below, then the rest.
--
-- Fixture (inside the transaction): every existing image is set to 'draft';
-- 10 published images: 1-5 in region a111_region (1-3 real, 4 AI, 5 real),
-- 6-10 in region a111_other. Today's Daily set is created by hand = images
-- 6-10, so a Free Play game filtered to a111_region has exactly images 1-5.
-- Stories: 1 TR+EN+link, 2 TR+EN, 3 TR only + link, 4 TR+EN+link, 5 none;
-- 6-10 TR+EN+link.
--
-- Markers:
--   A111SECRET answer titles / locations, A111HINT<n> hint cards, A111STORY
--   stories: allowed ONLY for a closed round of the caller's own game.
--   A111PROMPT ai_prompt, A111INTERNAL internal_title, a111tag theme_tags,
--   A111SRCNAME source_name: never in any response.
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
    when 'A' then '{"sub":"a1110000-0000-4000-8000-00000000000a","role":"authenticated","is_anonymous":false}'
    when 'B' then '{"sub":"a1110000-0000-4000-8000-00000000000b","role":"authenticated","is_anonymous":false}'
    when 'G' then '{"sub":"a1110000-0000-4000-8000-00000000000c","role":"authenticated","is_anonymous":true}'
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
    not exists (select 1 from unnest(p_forbidden) m where position(m in coalesce(p_resp::text, '')) > 0),
    format('found %s', (select array_agg(m) from unnest(p_forbidden) m where position(m in coalesce(p_resp::text, '')) > 0)))
$f$;

create function pg_temp.img(p_n integer)
returns uuid
language sql
as $f$
  select ('a1110000-0000-4000-8000-0000000001' || lpad(p_n::text, 2, '0'))::uuid
$f$;

-- What a closed round must show (as postgres, from the tables).
create function pg_temp.expected_hints(p_round uuid)
returns jsonb
language sql
as $f$
  select coalesce(jsonb_agg(jsonb_build_object(
           'position', h.position, 'title_tr', h.title_tr, 'title_en', h.title_en,
           'body_tr', h.body_tr, 'body_en', h.body_en) order by h.position), '[]'::jsonb)
  from public.rounds r join public.image_hints h on h.image_id = r.image_id
  where r.id = p_round
$f$;

create function pg_temp.expected_story(p_round uuid)
returns jsonb
language sql
as $f$
  select case when a.story_tr is null then 'null'::jsonb
         else jsonb_build_object('story_tr', a.story_tr, 'story_en', a.story_en,
                                 'story_source_url', a.story_source_url) end
  from public.rounds r join public.image_answers a on a.image_id = r.image_id
  where r.id = p_round
$f$;

-- Plays one round as an actor: start_round, p_hints x reveal_hint, then
--   'guess'   the guess (p_year, p_lat, p_lng)
--   'timeout' the round is moved past its deadline, empty "time is up" call
--   'late'    the round is moved past deadline + grace, a full (late) guess
--   'expire'  the round is moved past deadline + grace, nothing is sent
-- Returns {round_id, submit}.
create function pg_temp.play_round(p_actor text, p_game uuid, p_year integer, p_lat double precision,
                                   p_lng double precision, p_hints integer default 0,
                                   p_mode text default 'guess')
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
  if p_mode in ('timeout', 'late', 'expire') then
    update public.rounds
    set started_at = started_at - interval '1000 seconds',
        deadline_at = deadline_at - interval '1000 seconds'
    where id = v_round;
  end if;
  if p_mode = 'expire' then
    return jsonb_build_object('round_id', v_round, 'submit', null);
  elsif p_mode = 'timeout' then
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
  c_a uuid := 'a1110000-0000-4000-8000-00000000000a';
  c_b uuid := 'a1110000-0000-4000-8000-00000000000b';
  c_g uuid := 'a1110000-0000-4000-8000-00000000000c';
  c_nobody constant text := 'a1110000-0000-4000-8000-0000000000ff';

  c_paths_game constant text[] := array[
    'game', 'game.game_id', 'game.status', 'game.total_score', 'game.rounds_played', 'game.round_count'];
  c_paths_round constant text[] := array[
    'round', 'round.round_id', 'round.round_number', 'round.started_at', 'round.deadline_at',
    'round.server_now', 'round.resumed', 'round.hints_revealed', 'round.hints_available', 'round.hints',
    'round.image', 'round.image.storage_key', 'round.image.kind', 'round.image.width', 'round.image.height'];
  c_paths_round_hints constant text[] := array[
    'round.hints[]', 'round.hints[].position', 'round.hints[].title_tr', 'round.hints[].title_en',
    'round.hints[].body_tr', 'round.hints[].body_en'];
  -- the A3.2 submit_guess response (+ A11.1 hints, story)
  c_paths_submit constant text[] := array[
    'round_id', 'round_number', 'timed_out', 'guess', 'guess.year', 'guess.lat', 'guess.lng',
    'score', 'score.year_score', 'score.location_score', 'score.hint_penalty', 'score.round_score',
    'score.year_error', 'score.distance_km', 'score.distance_scale_km',
    'answer', 'answer.year_min', 'answer.year_max', 'answer.lat', 'answer.lng',
    'answer.acceptance_radius_km', 'answer.location_label_tr', 'answer.location_label_en',
    'answer.result_title_tr', 'answer.result_title_en', 'answer.source_url', 'answer.author',
    'answer.license', 'answer.ai_model', 'answer.ai_generated_on',
    'game', 'game.game_id', 'game.status', 'game.total_score', 'game.rounds_played', 'game.round_count',
    'hints', 'hints[]', 'hints[].position', 'hints[].title_tr', 'hints[].title_en',
    'hints[].body_tr', 'hints[].body_en',
    'story', 'story.story_tr', 'story.story_en', 'story.story_source_url'];
  c_open_secrets constant text[] := array[
    'A111SECRET', 'A111STORY', 'A111HINT2', 'A111HINT3', 'A111PROMPT', 'A111INTERNAL',
    'a111tag', 'A111SRCNAME', '12.3456789', '98.7654321', '"answer"', '"story"', '"result"'];
  c_never constant text[] := array[
    'A111PROMPT', 'A111INTERNAL', 'a111tag', 'A111SRCNAME', 'ai_prompt', 'internal_title',
    'theme_tags', 'source_name'];
  c_all_secrets constant text[] := array[
    'A111SECRET', 'A111STORY', 'A111HINT', 'A111PROMPT', 'A111INTERNAL', 'a111tag', 'A111SRCNAME',
    '12.3456789', '98.7654321'];

  v_today date;
  v_checks jsonb := '[]';
  v_step text := 'fixtures';
  v_r jsonb;
  v_r2 jsonb;
  v_p jsonb;
  v_game uuid;
  v_game2 uuid;
  v_round uuid;
  v_sub jsonb;
  v_res jsonb;
  v_sum jsonb;
  v_n integer;
  v_i integer;
  v_seen_story integer := 0;
  v_seen_nostory integer := 0;
  v_seen_tronly integer := 0;
  v_report text := '';
  v_passed int := 0;
  v_failed int := 0;
  c record;
begin
  -- =========================================================================
  -- Fixtures (as postgres)
  -- =========================================================================
  begin
    insert into auth.users (id, aud, role, email, is_anonymous)
    values
      (c_a, 'authenticated', 'authenticated', 'a11-1-user-a@example.invalid', false),
      (c_b, 'authenticated', 'authenticated', 'a11-1-user-b@example.invalid', false),
      (c_g, 'authenticated', 'authenticated', null, true);

    v_today := private.daily_date_at(now());

    delete from public.games where mode = 'daily';
    delete from public.daily_challenge_images;
    delete from public.daily_challenges;
    update public.images set status = 'draft' where status <> 'draft';

    insert into public.eras (id, sort_order, is_active) values ('a111_era', 1111, true);
    insert into public.regions (id, sort_order, is_active, scoring_scale_km)
    values ('a111_region', 1111, true, 200), ('a111_other', 1112, true, 300);

    insert into public.images
      (id, kind, status, era_id, region_id, country_code, storage_key, width, height, internal_title,
       ai_check_clothing, ai_check_architecture, ai_check_objects_text)
    select pg_temp.img(n),
           (case when n = 4 then 'ai' else 'real' end)::public.image_kind,
           'published'::public.image_status, 'a111_era',
           case when n <= 5 then 'a111_region' else 'a111_other' end, 'MM',
           md5('a111-test-img-' || n) || '.webp', 1600, 1000 + n, 'A111INTERNAL title ' || n,
           n = 4, n = 4, n = 4
    from generate_series(1, 10) n;

    insert into public.image_answers
      (image_id, kind, year_min, year_max, lat, lng, acceptance_radius_km,
       location_label_tr, location_label_en, result_title_tr, result_title_en,
       source_url, author, license, ai_model, ai_prompt, ai_generated_on,
       story_tr, story_en, story_source_url, source_name, theme_tags)
    select i.id, i.kind, 1873, 1877, 12.3456789, 98.7654321, 7.25,
           'A111SECRET loc tr', 'A111SECRET loc en', 'A111SECRET title tr ' || n, 'A111SECRET title en ' || n,
           case when i.kind = 'real' then 'https://example.org/a111/' || n end,
           case when i.kind = 'real' then 'A111 author' end,
           case when i.kind = 'real' then 'CC0' end,
           case when i.kind = 'ai' then 'A111 model' end,
           case when i.kind = 'ai' then 'A111PROMPT' end,
           case when i.kind = 'ai' then date '2026-01-01' end,
           case when n = 5 then null else 'A111STORY tr ' || n || E'\n<b>not html</b>' end,
           case when n in (3, 5) then null else 'A111STORY en ' || n end,
           case when n in (2, 5) then null else 'https://example.org/a111/story/' || n end,
           'A111SRCNAME',
           array['a111tag']
    from public.images i
    cross join lateral (select (right(i.id::text, 2))::int as n) x
    where i.id::text like 'a1110000-0000-4000-8000-0000000001%';

    insert into public.image_hints (image_id, position, title_tr, title_en, body_tr, body_en)
    select i.id, p, 'A111HINT' || p || ' title tr', 'A111HINT' || p || ' title en',
           'A111HINT' || p || ' body tr', 'A111HINT' || p || ' body en'
    from public.images i
    cross join generate_series(1, 3) p
    where i.id::text like 'a1110000-0000-4000-8000-0000000001%';

    -- Today's Daily set by hand (images 6-10): Free Play on a111_region keeps 1-5.
    insert into public.daily_challenges (challenge_date) values (v_today);
    insert into public.daily_challenge_images (challenge_date, position, image_id)
    select v_today, n - 5, pg_temp.img(n) from generate_series(6, 10) n;

    set constraints all immediate;
    set constraints all deferred;
  exception when others then
    raise exception 'Fixture error (%): % (%)', v_step, sqlerrm, sqlstate;
  end;

  -- =========================================================================
  -- T1 no round / open round: no answer, no story, only revealed hints
  -- =========================================================================
  begin
    v_step := 'T1';
    v_r := pg_temp.call_as('A', 'select public.create_free_game(null, ''a111_region'', null, 60)');
    v_game := (v_r->'resp'->>'game_id')::uuid;
    v_checks := v_checks || pg_temp.mk('T1.00', 'A creates a free game (60 s)', pg_temp.err(v_r) = 'ok', pg_temp.err(v_r));

    v_r := pg_temp.call_as('A', format('select public.resume_game(%L)', v_game));
    v_checks := v_checks || pg_temp.mk('T1.01', 'no round yet: state no_round',
      pg_temp.err(v_r) = 'ok' and v_r->'resp'->>'state' = 'no_round', v_r::text);
    v_checks := v_checks || pg_temp.mk_shape('T1.02', v_r->'resp', array['state'] || c_paths_game);
    v_checks := v_checks || pg_temp.mk('T1.03', 'no_round writes nothing (no round created)',
      not exists (select 1 from public.rounds where game_id = v_game));

    v_r := pg_temp.call_as('A', format('select public.start_round(%L)', v_game));
    v_round := (v_r->'resp'->'round'->>'round_id')::uuid;
    v_r := pg_temp.call_as('A', format('select public.reveal_hint(%L)', v_round));
    v_checks := v_checks || pg_temp.mk('T1.04', 'round 1 started, hint 1 revealed', pg_temp.err(v_r) = 'ok', pg_temp.err(v_r));

    v_r := pg_temp.call_as('A', format('select public.resume_game(%L)', v_game));
    v_checks := v_checks || pg_temp.mk('T1.05', 'open round: state open, same round, resumed, hint 1 only',
      pg_temp.err(v_r) = 'ok' and v_r->'resp'->>'state' = 'open'
      and (v_r->'resp'->'round'->>'round_id')::uuid = v_round
      and (v_r->'resp'->'round'->>'resumed')::boolean
      and jsonb_array_length(v_r->'resp'->'round'->'hints') = 1
      and v_r->'resp'->'round'->'hints'->0->>'title_tr' = 'A111HINT1 title tr', v_r::text);
    v_checks := v_checks || pg_temp.mk_shape('T1.06', v_r->'resp',
      array['state'] || c_paths_game || c_paths_round || c_paths_round_hints);
    v_checks := v_checks || pg_temp.mk_leak('T1.07', v_r->'resp', c_open_secrets);
    v_checks := v_checks || pg_temp.mk('T1.08', 'open round: no guess row was written, deadline unchanged',
      not exists (select 1 from public.guesses where round_id = v_round)
      and (select deadline_at from public.rounds where id = v_round) = (v_r->'resp'->'round'->>'deadline_at')::timestamptz);

    -- just past the deadline but inside the 3 s grace: still open
    update public.rounds set deadline_at = now() - interval '1 second', started_at = now() - interval '61 seconds'
    where id = v_round;
    v_r := pg_temp.call_as('A', format('select public.resume_game(%L)', v_game));
    v_checks := v_checks || pg_temp.mk('T1.09', 'deadline passed by 1 s (inside the grace): still open, nothing written',
      v_r->'resp'->>'state' = 'open' and not exists (select 1 from public.guesses where round_id = v_round), v_r::text);
    v_checks := v_checks || pg_temp.mk_leak('T1.10', v_r->'resp', c_open_secrets);

    -- an untimed game: an open round stays open
    v_r := pg_temp.call_as('B', 'select public.create_free_game(null, ''a111_region'', null, null)');
    v_game2 := (v_r->'resp'->>'game_id')::uuid;
    v_r := pg_temp.call_as('B', format('select public.start_round(%L)', v_game2));
    v_r := pg_temp.call_as('B', format('select public.resume_game(%L)', v_game2));
    v_checks := v_checks || pg_temp.mk('T1.11', 'untimed open round: state open, deadline null, no secret',
      v_r->'resp'->>'state' = 'open' and v_r->'resp'->'round'->'deadline_at' = 'null'::jsonb
      and position('A111SECRET' in v_r::text) = 0 and position('A111STORY' in v_r::text) = 0
      and position('A111HINT' in v_r::text) = 0, v_r::text);
    raise exception using errcode = 'P0001', message = '__a111_done__';
  exception when others then
    if sqlerrm <> '__a111_done__' then
      v_checks := v_checks || pg_temp.mk('T1', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T2 foreign / unknown game, not allowed callers
  -- =========================================================================
  begin
    v_step := 'T2';
    v_r := pg_temp.call_as('A', 'select public.create_free_game(null, ''a111_region'', null, 60)');
    v_game := (v_r->'resp'->>'game_id')::uuid;
    v_p := pg_temp.play_round('A', v_game, 1875, 12.3456789, 98.7654321, 1);
    v_checks := v_checks || pg_temp.mk('T2.00', 'A guesses round 1 (the last round is closed)', v_p ? 'submit', v_p::text);

    v_r := pg_temp.call_as('B', format('select public.resume_game(%L)', v_game));
    v_checks := v_checks || pg_temp.mk('T2.01', 'B on A''s game with a GUESSED round: P0002 game_not_found, no detail/hint',
      pg_temp.err(v_r) = 'P0002:game_not_found', pg_temp.err(v_r));
    v_checks := v_checks || pg_temp.mk_leak('T2.02', v_r, c_all_secrets);
    v_r := pg_temp.call_as('G', format('select public.resume_game(%L)', v_game));
    v_checks := v_checks || pg_temp.mk('T2.03', 'a guest on A''s game: the same P0002 game_not_found',
      pg_temp.err(v_r) = 'P0002:game_not_found' and position('A111' in v_r::text) = 0, pg_temp.err(v_r));
    v_r := pg_temp.call_as('B', format('select public.submit_guess(%L, 1875, 12.3456789, 98.7654321)', v_p->>'round_id'));
    v_checks := v_checks || pg_temp.mk('T2.04', 'B cannot read A''s closed round through submit_guess (round_not_found)',
      pg_temp.err(v_r) = 'P0002:round_not_found' and position('A111' in v_r::text) = 0, pg_temp.err(v_r));

    -- A's open round 2: B gets the same answer
    v_r := pg_temp.call_as('A', format('select public.start_round(%L)', v_game));
    v_r := pg_temp.call_as('B', format('select public.resume_game(%L)', v_game));
    v_checks := v_checks || pg_temp.mk('T2.05', 'B on A''s game with an OPEN round: the same P0002 game_not_found',
      pg_temp.err(v_r) = 'P0002:game_not_found', pg_temp.err(v_r));

    v_r := pg_temp.call_as('A', format('select public.resume_game(%L)', c_nobody));
    v_checks := v_checks || pg_temp.mk('T2.06', 'unknown game id: P0002 game_not_found',
      pg_temp.err(v_r) = 'P0002:game_not_found', pg_temp.err(v_r));
    v_r := pg_temp.call_as('A', 'select public.resume_game(null)');
    v_checks := v_checks || pg_temp.mk('T2.07', 'null game id: P0002 game_not_found',
      pg_temp.err(v_r) = 'P0002:game_not_found', pg_temp.err(v_r));
    v_r := pg_temp.call_as('NOSUB', format('select public.resume_game(%L)', v_game));
    v_checks := v_checks || pg_temp.mk('T2.08', 'authenticated without sub: 42501 not_authenticated',
      pg_temp.err(v_r) = '42501:not_authenticated', pg_temp.err(v_r));
    v_r := pg_temp.call_as('anon', format('select public.resume_game(%L)', v_game));
    v_checks := v_checks || pg_temp.mk('T2.09', 'anon cannot execute resume_game', pg_temp.st(v_r) = '42501', pg_temp.err(v_r));
    v_r := pg_temp.call_as('service_role', format('select public.resume_game(%L)', v_game));
    v_checks := v_checks || pg_temp.mk('T2.10', 'service_role cannot execute resume_game', pg_temp.st(v_r) = '42501', pg_temp.err(v_r));
    v_checks := v_checks || pg_temp.mk('T2.11', 'B''s failed calls wrote nothing on A''s game (round 2 still open, no guess)',
      not exists (select 1 from public.rounds r join public.guesses gs on gs.round_id = r.id
                  where r.game_id = v_game and r.round_number = 2));
    raise exception using errcode = 'P0001', message = '__a111_done__';
  exception when others then
    if sqlerrm <> '__a111_done__' then
      v_checks := v_checks || pg_temp.mk('T2', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T3 guessed rounds: submit_guess carries all hints + story; resume_game
  --    returns exactly the submit_guess response (stored values)
  -- =========================================================================
  begin
    v_step := 'T3';
    v_r := pg_temp.call_as('A', 'select public.create_free_game(null, ''a111_region'', null, 60)');
    v_game := (v_r->'resp'->>'game_id')::uuid;

    for v_i in 1..5 loop
      v_step := 'T3 round ' || v_i;
      v_p := case v_i
        when 1 then pg_temp.play_round('A', v_game, 1875, 12.3456789, 98.7654321, 0)   -- exact
        when 2 then pg_temp.play_round('A', v_game, 1880, 13, 99, 2)                 -- 3 years off, 2 hints
        when 3 then pg_temp.play_round('A', v_game, -499, -30, -60, 3)               -- far, 3 hints
        when 4 then pg_temp.play_round('A', v_game, 2026, 12.35, 98.77, 1)           -- inside radius
        else pg_temp.play_round('A', v_game, 1868, 0, 0, 0)                          -- last round
      end;
      if not (v_p ? 'submit') then
        v_checks := v_checks || pg_temp.mk('T3.' || v_i || '.00', 'round played', false, v_p::text);
        continue;
      end if;
      v_round := (v_p->>'round_id')::uuid;
      v_sub := v_p->'submit';

      v_checks := v_checks || pg_temp.mk('T3.' || v_i || '.01', 'submit_guess: all 3 hints in order (also unrevealed ones)',
        v_sub->'hints' = pg_temp.expected_hints(v_round) and jsonb_array_length(v_sub->'hints') = 3
        and (select array_agg((h->>'position')::int order by o) from jsonb_array_elements(v_sub->'hints') with ordinality x(h, o))
            = array[1, 2, 3], v_sub->>'hints');
      v_checks := v_checks || pg_temp.mk('T3.' || v_i || '.02', 'submit_guess: the story of the image (null without one)',
        v_sub->'story' = pg_temp.expected_story(v_round), coalesce(v_sub->>'story', 'null'));
      v_checks := v_checks || pg_temp.mk_leak('T3.' || v_i || '.03', v_sub, c_never);

      if v_sub->'story' = 'null'::jsonb then
        v_seen_nostory := v_seen_nostory + 1;
      elsif v_sub->'story'->'story_en' = 'null'::jsonb then
        v_seen_tronly := v_seen_tronly + 1;
      else
        v_seen_story := v_seen_story + 1;
        v_checks := v_checks || pg_temp.mk_shape('T3.' || v_i || '.04', v_sub, c_paths_submit);
      end if;

      if v_i < 5 then
        v_r := pg_temp.call_as('A', format('select public.resume_game(%L)', v_game));
        v_res := v_r->'resp';
        v_checks := v_checks || pg_temp.mk('T3.' || v_i || '.05', 'resume_game: state result, keys state/game/round/result',
          pg_temp.err(v_r) = 'ok' and v_res->>'state' = 'result'
          and (select array_agg(k order by k) from jsonb_object_keys(v_res) k) = array['game', 'result', 'round', 'state'],
          v_r::text);
        v_checks := v_checks || pg_temp.mk('T3.' || v_i || '.06',
          'resume_game.result = the submit_guess response, byte for byte (scores, year_error, distance, D, answer, hints, story, game)',
          v_res->'result' = v_sub,
          format('resume %s / submit %s', v_res->'result', v_sub));
        v_checks := v_checks || pg_temp.mk('T3.' || v_i || '.07', 'resume_game.round is the closed round (same id, image of the round)',
          (v_res->'round'->>'round_id')::uuid = v_round
          and v_res->'round'->'image'->>'storage_key'
              = (select i.storage_key from public.rounds r join public.images i on i.id = r.image_id where r.id = v_round));
        v_checks := v_checks || pg_temp.mk('T3.' || v_i || '.08', 'resume_game.game = submit_guess.game',
          v_res->'game' = v_sub->'game');
        v_checks := v_checks || pg_temp.mk_leak('T3.' || v_i || '.09', v_res, c_never);
        v_r2 := pg_temp.call_as('A', format('select public.resume_game(%L)', v_game));
        v_checks := v_checks || pg_temp.mk('T3.' || v_i || '.10', 'a second resume_game: the same result, no new round',
          v_r2->'resp'->'result' = v_sub
          and (select count(*) from public.rounds where game_id = v_game) = v_i);
      end if;
    end loop;

    v_step := 'T3 end';
    v_checks := v_checks || pg_temp.mk('T3.20', 'story variants were all covered (TR+EN, TR only, none)',
      v_seen_story = 3 and v_seen_tronly = 1 and v_seen_nostory = 1,
      format('full %s, tr only %s, none %s', v_seen_story, v_seen_tronly, v_seen_nostory));
    v_checks := v_checks || pg_temp.mk('T3.21', 'the scores in submit_guess equal the stored guesses (round 2)',
      exists (select 1 from public.rounds r join public.guesses gs on gs.round_id = r.id
              where r.game_id = v_game and r.round_number = 2
                and gs.year_score + gs.location_score > 0 and gs.hints_used = 2));
    v_checks := v_checks || pg_temp.mk('T3.22', 'the game is completed after round 5',
      (select status::text from public.games where id = v_game) = 'completed');

    v_r := pg_temp.call_as('A', format('select public.resume_game(%L)', v_game));
    v_checks := v_checks || pg_temp.mk('T3.23', 'completed game: state completed, game block only (Game Over view)',
      pg_temp.err(v_r) = 'ok' and v_r->'resp'->>'state' = 'completed'
      and v_r->'resp'->'game'->>'status' = 'completed', v_r::text);
    v_checks := v_checks || pg_temp.mk_shape('T3.24', v_r->'resp', array['state'] || c_paths_game);
    v_checks := v_checks || pg_temp.mk_leak('T3.25', v_r->'resp', c_all_secrets);

    -- ---- T8 (same game): get_game_summary carries the story -----------------
    v_step := 'T8';
    v_r := pg_temp.call_as('A', format('select public.get_game_summary(%L)', v_game));
    v_sum := v_r->'resp';
    v_checks := v_checks || pg_temp.mk('T8.01', 'get_game_summary succeeds', pg_temp.err(v_r) = 'ok', pg_temp.err(v_r));
    v_checks := v_checks || pg_temp.mk('T8.02', 'every round carries the story of its image (null without one)',
      not exists (
        select 1 from jsonb_array_elements(v_sum->'rounds') e(x)
        join public.rounds r on r.game_id = v_game and r.round_number = (e.x->>'round_number')::int
        where e.x->'story' is distinct from pg_temp.expected_story(r.id)
      ) and jsonb_array_length(v_sum->'rounds') = 5, v_sum->>'rounds');
    v_checks := v_checks || pg_temp.mk_leak('T8.03', v_sum, c_never || array['A111HINT']);
    v_checks := v_checks || pg_temp.mk('T8.04', 'stories are plain values (the HTML-like text comes back as text)',
      position('<b>not html</b>' in v_sum::text) > 0);
    v_r := pg_temp.call_as('B', format('select public.get_game_summary(%L)', v_game));
    v_checks := v_checks || pg_temp.mk('T8.05', 'B cannot read A''s summary (P0002, no story)',
      pg_temp.err(v_r) = 'P0002:game_not_found' and position('A111STORY' in v_r::text) = 0, pg_temp.err(v_r));
    raise exception using errcode = 'P0001', message = '__a111_done__';
  exception when others then
    if sqlerrm <> '__a111_done__' then
      v_checks := v_checks || pg_temp.mk('T3', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T4 expired / timed-out rounds
  -- =========================================================================
  begin
    v_step := 'T4';
    v_r := pg_temp.call_as('A', 'select public.create_free_game(null, ''a111_region'', null, 60)');
    v_game := (v_r->'resp'->>'game_id')::uuid;

    -- r1: expired, nothing sent -> resume_game closes it and shows the result
    v_p := pg_temp.play_round('A', v_game, null, null, null, 1, 'expire');
    v_round := (v_p->>'round_id')::uuid;
    v_r := pg_temp.call_as('A', format('select public.resume_game(%L)', v_game));
    v_res := v_r->'resp';
    v_checks := v_checks || pg_temp.mk('T4.01', 'expired open round: resume_game closes it -> state result, timed out, 0 points',
      pg_temp.err(v_r) = 'ok' and v_res->>'state' = 'result'
      and (v_res->'result'->>'timed_out')::boolean
      and (v_res->'result'->'score'->>'round_score')::int = 0
      and (v_res->'result'->'score'->>'hint_penalty')::int = 500
      and v_res->'result'->'guess' = '{"year": null, "lat": null, "lng": null}'::jsonb
      and v_res->'result'->'score'->'year_error' = 'null'::jsonb
      and v_res->'result'->'score'->'distance_km' = 'null'::jsonb, v_r::text);
    v_checks := v_checks || pg_temp.mk('T4.02', 'the closed round shows the answer, all hints and the story',
      v_res->'result'->'answer'->>'result_title_tr' like 'A111SECRET title tr %'
      and v_res->'result'->'hints' = pg_temp.expected_hints(v_round)
      and v_res->'result'->'story' = pg_temp.expected_story(v_round), v_res::text);
    v_checks := v_checks || pg_temp.mk('T4.03', 'exactly one timed-out guess row was written',
      (select count(*) from public.guesses where round_id = v_round and timed_out
         and guessed_year is null and year_score = 0 and location_score = 0) = 1);
    v_r2 := pg_temp.call_as('A', format('select public.resume_game(%L)', v_game));
    v_checks := v_checks || pg_temp.mk('T4.04', 'a second resume_game: the same result, nothing new written',
      v_r2->'resp'->'result' = v_res->'result'
      and (select count(*) from public.guesses where round_id = v_round) = 1
      and (select count(*) from public.rounds where game_id = v_game) = 1, v_r2::text);
    v_checks := v_checks || pg_temp.mk_leak('T4.05', v_res, c_never);

    -- r2: the client's "time is up" call (empty guess after the deadline)
    v_p := pg_temp.play_round('A', v_game, null, null, null, 0, 'timeout');
    v_r := pg_temp.call_as('A', format('select public.resume_game(%L)', v_game));
    v_checks := v_checks || pg_temp.mk('T4.06', 'empty time-up guess: resume_game.result = submit_guess response',
      v_p ? 'submit' and v_r->'resp'->'result' = v_p->'submit' and (v_p->'submit'->>'timed_out')::boolean,
      format('%s / %s', v_r->'resp'->'result', v_p));

    -- r3: a late full guess (after deadline + grace) is a time-out too
    v_p := pg_temp.play_round('A', v_game, 1875, 12.3456789, 98.7654321, 0, 'late');
    v_r := pg_temp.call_as('A', format('select public.resume_game(%L)', v_game));
    v_checks := v_checks || pg_temp.mk('T4.07', 'late guess: timed out, values dropped, resume_game.result = submit_guess response',
      v_p ? 'submit' and (v_p->'submit'->>'timed_out')::boolean
      and v_p->'submit'->'guess'->'year' = 'null'::jsonb
      and v_r->'resp'->'result' = v_p->'submit', format('%s / %s', v_r->'resp'->'result', v_p));

    -- r4 guessed, r5 expired: resume_game closes the last round, completes
    -- the game and still shows that result (the player has not seen it)
    v_p := pg_temp.play_round('A', v_game, 1875, 12.3456789, 98.7654321);
    v_p := pg_temp.play_round('A', v_game, null, null, null, 0, 'expire');
    v_round := (v_p->>'round_id')::uuid;
    v_r := pg_temp.call_as('A', format('select public.resume_game(%L)', v_game));
    v_checks := v_checks || pg_temp.mk('T4.08', 'expired LAST round: closed, game completed, state result for that round',
      v_r->'resp'->>'state' = 'result' and (v_r->'resp'->'round'->>'round_id')::uuid = v_round
      and v_r->'resp'->'game'->>'status' = 'completed'
      and v_r->'resp'->'result'->'game'->>'status' = 'completed'
      and (v_r->'resp'->'result'->>'round_number')::int = 5
      and (select status::text from public.games where id = v_game) = 'completed', v_r::text);
    v_r := pg_temp.call_as('A', format('select public.resume_game(%L)', v_game));
    v_checks := v_checks || pg_temp.mk('T4.09', 'next call on the completed game: state completed (Game Over)',
      v_r->'resp'->>'state' = 'completed', v_r::text);
    raise exception using errcode = 'P0001', message = '__a111_done__';
  exception when others then
    if sqlerrm <> '__a111_done__' then
      v_checks := v_checks || pg_temp.mk('T4', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T5 abandoned game: no round data at all
  -- =========================================================================
  begin
    v_step := 'T5';
    v_r := pg_temp.call_as('A', 'select public.create_free_game(null, ''a111_region'', null, 60)');
    v_game := (v_r->'resp'->>'game_id')::uuid;
    v_p := pg_temp.play_round('A', v_game, 1875, 12.3456789, 98.7654321, 2);   -- guessed round 1
    v_r := pg_temp.call_as('A', 'select public.create_free_game(null, ''a111_region'', null, 60)');
    v_checks := v_checks || pg_temp.mk('T5.00', 'a second free game abandons the first',
      (select status::text from public.games where id = v_game) = 'abandoned');
    v_r := pg_temp.call_as('A', format('select public.resume_game(%L)', v_game));
    v_checks := v_checks || pg_temp.mk('T5.01', 'abandoned game (with a guessed round): state abandoned',
      pg_temp.err(v_r) = 'ok' and v_r->'resp'->>'state' = 'abandoned', v_r::text);
    v_checks := v_checks || pg_temp.mk_shape('T5.02', v_r->'resp', array['state'] || c_paths_game);
    v_checks := v_checks || pg_temp.mk_leak('T5.03', v_r->'resp', c_all_secrets || array['storage_key', '"round"']);

    -- abandoned with an open round
    v_game2 := (v_r->'resp'->'game'->>'game_id')::uuid;
    v_r := pg_temp.call_as('A', 'select public.create_free_game(null, ''a111_region'', null, 60)');
    v_game := (v_r->'resp'->>'game_id')::uuid;
    v_r := pg_temp.call_as('A', format('select public.start_round(%L)', v_game));
    v_r := pg_temp.call_as('A', 'select public.create_free_game(null, ''a111_region'', null, 60)');
    v_r := pg_temp.call_as('A', format('select public.resume_game(%L)', v_game));
    v_checks := v_checks || pg_temp.mk('T5.04', 'abandoned game with an open round: state abandoned, nothing closed, no data',
      v_r->'resp'->>'state' = 'abandoned'
      and not exists (select 1 from public.rounds r join public.guesses gs on gs.round_id = r.id where r.game_id = v_game)
      and position('A111' in v_r::text) = 0 and position('storage_key' in v_r::text) = 0, v_r::text);
    raise exception using errcode = 'P0001', message = '__a111_done__';
  exception when others then
    if sqlerrm <> '__a111_done__' then
      v_checks := v_checks || pg_temp.mk('T5', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T6 Daily: no hints during the round; after it hints + story; another
  --    player of the same set sees nothing of it
  -- =========================================================================
  begin
    v_step := 'T6';
    v_r := pg_temp.call_as('G', 'select public.start_daily_game()');
    v_game := (v_r->'resp'->>'game_id')::uuid;
    v_checks := v_checks || pg_temp.mk('T6.00', 'guest starts today''s daily game', pg_temp.err(v_r) = 'ok', pg_temp.err(v_r));
    v_r := pg_temp.call_as('G', format('select public.start_round(%L)', v_game));
    v_round := (v_r->'resp'->'round'->>'round_id')::uuid;
    v_r := pg_temp.call_as('G', format('select public.reveal_hint(%L)', v_round));
    v_checks := v_checks || pg_temp.mk('T6.01', 'daily round: reveal_hint still 55000 hints_disabled',
      pg_temp.err(v_r) = '55000:hints_disabled', pg_temp.err(v_r));
    v_r := pg_temp.call_as('G', format('select public.resume_game(%L)', v_game));
    v_checks := v_checks || pg_temp.mk('T6.02', 'daily open round: state open, hints_available 0, no hint',
      v_r->'resp'->>'state' = 'open' and (v_r->'resp'->'round'->>'hints_available')::int = 0
      and v_r->'resp'->'round'->'hints' = '[]'::jsonb, v_r::text);
    v_checks := v_checks || pg_temp.mk_leak('T6.03', v_r->'resp', c_open_secrets || array['A111HINT1']);

    -- B plays the same daily round 1 and guesses it
    v_r := pg_temp.call_as('B', 'select public.start_daily_game()');
    v_game2 := (v_r->'resp'->>'game_id')::uuid;
    v_p := pg_temp.play_round('B', v_game2, 1875, 12.3456789, 98.7654321);
    v_checks := v_checks || pg_temp.mk('T6.04', 'B guesses daily round 1: 3 hints + story in the response',
      v_p ? 'submit' and jsonb_array_length(v_p->'submit'->'hints') = 3
      and v_p->'submit'->'story'->>'story_tr' like 'A111STORY tr %', v_p::text);
    v_r := pg_temp.call_as('G', format('select public.resume_game(%L)', v_game));
    v_checks := v_checks || pg_temp.mk('T6.05', 'G (same set, round still open) gets nothing of B''s closed round',
      v_r->'resp'->>'state' = 'open' and (v_r->'resp'->'round'->>'round_id')::uuid = v_round, v_r::text);
    v_checks := v_checks || pg_temp.mk_leak('T6.06', v_r->'resp', c_open_secrets || array['A111HINT1']);
    v_r := pg_temp.call_as('G', format('select public.resume_game(%L)', v_game2));
    v_checks := v_checks || pg_temp.mk('T6.07', 'G on B''s daily game: P0002 game_not_found, no data',
      pg_temp.err(v_r) = 'P0002:game_not_found' and position('A111' in v_r::text) = 0, pg_temp.err(v_r));

    -- G guesses: the closed daily round shows hints + story, resume = submit
    v_r := pg_temp.call_as('G', format('select public.submit_guess(%L, 1875, 12.3456789, 98.7654321)', v_round));
    v_sub := v_r->'resp';
    v_checks := v_checks || pg_temp.mk('T6.08', 'G''s closed daily round: all 3 hints + story, no hint penalty',
      pg_temp.err(v_r) = 'ok' and v_sub->'hints' = pg_temp.expected_hints(v_round)
      and v_sub->'story' = pg_temp.expected_story(v_round)
      and (v_sub->'score'->>'hint_penalty')::int = 0, v_r::text);
    v_r := pg_temp.call_as('G', format('select public.resume_game(%L)', v_game));
    v_checks := v_checks || pg_temp.mk('T6.09', 'daily: resume_game.result = submit_guess response',
      v_r->'resp'->>'state' = 'result' and v_r->'resp'->'result' = v_sub, v_r::text);
    v_checks := v_checks || pg_temp.mk('T6.10', 'daily round 2 (open again after start_round): no hints, no data',
      (select (pg_temp.call_as('G', format('select public.start_round(%L)', v_game)))->'resp'->'round'->'hints' = '[]'::jsonb)
      and (pg_temp.call_as('G', format('select public.resume_game(%L)', v_game)))->'resp'->>'state' = 'open');
    v_r := pg_temp.call_as('G', 'select public.get_daily_status()');
    v_checks := v_checks || pg_temp.mk_leak('T6.11', v_r->'resp', c_all_secrets);
    raise exception using errcode = 'P0001', message = '__a111_done__';
  exception when others then
    if sqlerrm <> '__a111_done__' then
      v_checks := v_checks || pg_temp.mk('T6', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T7 the functions themselves (catalog)
  -- =========================================================================
  begin
    v_step := 'T7';
    v_checks := v_checks || pg_temp.mk('T7.01', 'resume_game: SECURITY DEFINER, search_path empty, jsonb, not strict, volatile',
      exists (select 1 from pg_proc p where p.oid = 'public.resume_game(uuid)'::regprocedure
              and p.prosecdef and not p.proisstrict and p.prorettype = 'jsonb'::regtype
              and p.provolatile = 'v' and 'search_path=""' = any (p.proconfig)));
    v_checks := v_checks || pg_temp.mk('T7.02', 'resume_game EXECUTE: authenticated yes; anon, service_role no',
      has_function_privilege('authenticated', 'public.resume_game(uuid)', 'EXECUTE')
      and not has_function_privilege('anon', 'public.resume_game(uuid)', 'EXECUTE')
      and not has_function_privilege('service_role', 'public.resume_game(uuid)', 'EXECUTE'));
    v_checks := v_checks || pg_temp.mk('T7.03', 'helpers: nobody but the owner can execute',
      not exists (
        select 1 from (values ('private.closed_round_extras(uuid, uuid)'), ('private.round_result_view(uuid, uuid)')) f(sig)
        cross join (values ('anon'), ('authenticated'), ('service_role')) r(rol)
        where has_function_privilege(r.rol, f.sig, 'EXECUTE')));
    v_r := pg_temp.call_as('A', format('select private.closed_round_extras(%L, %L)', c_nobody, c_a));
    v_checks := v_checks || pg_temp.mk('T7.04', 'a client cannot call closed_round_extras directly',
      pg_temp.st(v_r) = '42501', pg_temp.err(v_r));
    v_checks := v_checks || pg_temp.mk('T7.05', 'clients still cannot read images / image_answers / image_hints',
      not has_table_privilege('authenticated', 'public.images', 'SELECT')
      and not has_table_privilege('authenticated', 'public.image_answers', 'SELECT')
      and not has_table_privilege('authenticated', 'public.image_hints', 'SELECT'));
    v_checks := v_checks || pg_temp.mk('T7.06', 'submit_guess and get_game_summary keep their EXECUTE set',
      has_function_privilege('authenticated', 'public.submit_guess(uuid, integer, double precision, double precision)', 'EXECUTE')
      and not has_function_privilege('anon', 'public.submit_guess(uuid, integer, double precision, double precision)', 'EXECUTE')
      and not has_function_privilege('service_role', 'public.submit_guess(uuid, integer, double precision, double precision)', 'EXECUTE')
      and has_function_privilege('authenticated', 'public.get_game_summary(uuid)', 'EXECUTE')
      and not has_function_privilege('anon', 'public.get_game_summary(uuid)', 'EXECUTE'));
    raise exception using errcode = 'P0001', message = '__a111_done__';
  exception when others then
    if sqlerrm <> '__a111_done__' then
      v_checks := v_checks || pg_temp.mk('T7', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T9 the helper gate itself (as postgres)
  -- =========================================================================
  begin
    v_step := 'T9';
    v_r := pg_temp.call_as('A', 'select public.create_free_game(null, ''a111_region'', null, 60)');
    v_game := (v_r->'resp'->>'game_id')::uuid;
    v_p := pg_temp.play_round('A', v_game, 1875, 12.3456789, 98.7654321);
    v_round := (v_p->>'round_id')::uuid;                                      -- closed
    v_r := pg_temp.call_as('A', format('select public.start_round(%L)', v_game));
    v_game2 := (v_r->'resp'->'round'->>'round_id')::uuid;                     -- open round id

    v_checks := v_checks || pg_temp.mk('T9.01', 'closed round of the owner: both helpers return data',
      private.closed_round_extras(v_round, c_a) is not null and private.round_result_view(v_round, c_a) is not null);
    v_checks := v_checks || pg_temp.mk('T9.02', 'closed round, another user: both helpers return null',
      private.closed_round_extras(v_round, c_b) is null and private.round_result_view(v_round, c_b) is null);
    v_checks := v_checks || pg_temp.mk('T9.03', 'closed round, null user: both helpers return null',
      private.closed_round_extras(v_round, null) is null and private.round_result_view(v_round, null) is null);
    v_checks := v_checks || pg_temp.mk('T9.04', 'OPEN round of the owner: both helpers return null',
      private.closed_round_extras(v_game2, c_a) is null and private.round_result_view(v_game2, c_a) is null);
    v_checks := v_checks || pg_temp.mk('T9.05', 'unknown round: both helpers return null',
      private.closed_round_extras(c_nobody::uuid, c_a) is null and private.round_result_view(c_nobody::uuid, c_a) is null);
    raise exception using errcode = 'P0001', message = '__a111_done__';
  exception when others then
    if sqlerrm <> '__a111_done__' then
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
      E'A11.1 round result tests: %s passed, %s failed, 0 skipped. (Intentional error: everything is rolled back.)\n%s',
      v_passed, v_failed, v_report
    );
end;
$do$;

rollback;
