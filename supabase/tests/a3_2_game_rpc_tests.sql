-- A3.2 game RPC tests: count_free_game_images, create_free_game, start_round,
-- reveal_hint, submit_guess - including cheating attempts by a second user.
--
-- SAFE TO RUN: nothing is kept. Everything runs inside one transaction and the
-- script ALWAYS ends with an intentional error, which rolls back all fixture
-- and test rows. The error message IS the report:
--   "A3.2 game RPC tests: N passed, 0 failed, 0 skipped ..." -> all good
--   any line starting with FAIL                              -> a rule is missing/wrong
--   any line starting with SKIP                              -> a test could not run
--                                                               (never counted as passed)
--
-- Run in Supabase Dashboard -> SQL Editor after `supabase db push --remote`.
--
-- Part 1 - single calls (table driven, like a2_2_rls_tests.sql): each call runs
--   in its own subtransaction as actor A/B/G (authenticated + request.jwt.claims),
--   GHOST (a sub without auth user), NOSUB (authenticated without sub), anon,
--   service_role or postgres, and is always rolled back. Expected value:
--   '00000' = must succeed, 'SQLSTATE' = must fail with it,
--   'SQLSTATE:code' = must fail with it AND message = code AND empty detail/hint.
-- Part 2 - scenarios: multi-step flows (create -> start -> hint -> guess ...).
--   Each scenario runs in its own subtransaction and is rolled back at its end.
--   Actors switch with SET LOCAL ROLE authenticated / SET LOCAL ROLE NONE (back
--   to postgres). The clock is "moved" by shifting rounds.started_at/deadline_at
--   into the past as postgres (now() is fixed within the transaction).
-- Part 3 - response checks collected in part 2: the exact set of JSON key paths
--   of every response (nothing more, nothing less) and that no secret marker
--   string appears in a response before it may.
--
-- Fixtures: own eras/regions (a32_*) so that image pools are exact even if the
-- dev database already has images. All fixture answers share the same secret
-- values; every secret text contains a marker:
--   A32SECRET   answer texts (labels, titles, source, author, license, ai_model)
--   A32HINT<n>  hint card n
--   A32PROMPT   ai_prompt (never returned)
--   A32INTERNAL images.internal_title (never returned)
--   12.3456789 / 98.7654321 answer coordinates; years 1873-1877; radius 7.25 km
--
-- Images (all with answer + 3 hints):
--   1-6   a32_region     a32_era_one  real  published
--   7-8   a32_region     a32_era_two  real  published
--   9-10  a32_region     a32_era_one  ai    published
--   11    a32_region     a32_era_one  real  draft
--   12    a32_region     a32_era_one  real  review
--   13-16 a32_region_two a32_era_two  real  published
--   17-21 a32_region_two a32_era_one  real  published
--   22-24 a32_region     a32_era_two  ai    published
--   25-29 a32_region_daily a32_era_daily real published (today's daily set, A3.3)
-- Regions: a32_region (D 200), a32_region_two (D 300), a32_region_off (inactive).
-- Eras: a32_era_one, a32_era_two, a32_era_off (inactive).
-- Games: GA (A, a32_region, untimed, in progress; open round RA1 = image 7),
--        GB (B, a32_region, 60 s, in progress; open round RB1 = image 8),
--        GOLD (A, a32_region/a32_era_one/real, abandoned; rounds ROLD1-4 =
--        images 1-4, guessed) -> A has already seen images 1, 2, 3, 4 and 7.

begin;

do $do$
declare
  c_a uuid := '32000000-0000-4000-8000-00000000000a';
  c_b uuid := '32000000-0000-4000-8000-00000000000b';
  c_g uuid := '32000000-0000-4000-8000-00000000000c';
  c_ghost uuid := '32000000-0000-4000-8000-00000000000d';
  c_ga uuid := '33000000-0000-4000-8000-000000000001';
  c_gb uuid := '33000000-0000-4000-8000-000000000002';
  c_gold uuid := '33000000-0000-4000-8000-000000000003';
  c_ra1 uuid := '34000000-0000-4000-8000-000000000001';
  c_rb1 uuid := '34000000-0000-4000-8000-000000000002';
  c_nope uuid := '39999999-0000-4000-8000-000000000000';
  c_r constant text := 'a32_region';
  c_r2 constant text := 'a32_region_two';
  c_e1 constant text := 'a32_era_one';
  c_e2 constant text := 'a32_era_two';

  -- Expected JSON key paths (objects: a.b, array elements: a[]).
  c_paths_count constant text[] := array['count', 'enough'];
  c_paths_create constant text[] := array[
    'game_id', 'mode', 'status', 'round_count', 'round_time_limit_seconds', 'total_score',
    'filters', 'filters.era_ids', 'filters.era_ids[]', 'filters.region_id', 'filters.kind'];
  c_paths_game constant text[] := array[
    'game', 'game.game_id', 'game.status', 'game.total_score', 'game.rounds_played', 'game.round_count'];
  c_paths_round constant text[] := array[
    'round', 'round.round_id', 'round.round_number', 'round.started_at', 'round.deadline_at',
    'round.server_now', 'round.resumed', 'round.hints_revealed', 'round.hints_available',
    'round.hints', 'round.image', 'round.image.storage_key', 'round.image.kind',
    'round.image.width', 'round.image.height'];
  c_paths_round_hints constant text[] := array[
    'round.hints[]', 'round.hints[].position', 'round.hints[].title_tr', 'round.hints[].title_en',
    'round.hints[].body_tr', 'round.hints[].body_en'];
  c_paths_hint constant text[] := array[
    'round_id', 'hints_revealed', 'hint', 'hint.position', 'hint.title_tr', 'hint.title_en',
    'hint.body_tr', 'hint.body_en'];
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
  -- Secret markers.
  c_before_guess constant text[] := array[
    'A32SECRET', 'A32HINT', 'A32PROMPT', 'A32INTERNAL', '12.3456789', '98.7654321'];
  c_never constant text[] := array['A32PROMPT', 'A32INTERNAL'];

  v_cl_a text;
  v_cl_b text;
  v_cl_g text;
  v_cl_ghost text;
  v_cl_nosub text;
  v_tokens jsonb;
  v_tok record;
  t record;
  c record;
  v_stmt text;
  v_expected_state text;
  v_expected_code text;
  v_detail text;
  v_hint text;
  v_step text;
  v_report text := '';
  v_passed int := 0;
  v_failed int := 0;
  v_skipped int := 0;

  -- scenario state
  v_checks jsonb := '[]';
  v_shapes jsonb := '[]';
  v_leaks jsonb := '[]';
  v_resp jsonb;
  v_resp2 jsonb;
  v_err text;
  v_game uuid;
  v_round uuid;
  v_img uuid;
  v_imgs uuid[];
  v_n bigint;
  v_m bigint;
  v_i int;
  v_ok boolean;
  v_expected bigint;
  v_score record;
  v_actual text[];
  v_paths text[];
  v_loc_x int;
  v_loc_y int;
begin
  v_cl_a := json_build_object('sub', c_a, 'role', 'authenticated', 'is_anonymous', false)::text;
  v_cl_b := json_build_object('sub', c_b, 'role', 'authenticated', 'is_anonymous', false)::text;
  v_cl_g := json_build_object('sub', c_g, 'role', 'authenticated', 'is_anonymous', true)::text;
  v_cl_ghost := json_build_object('sub', c_ghost, 'role', 'authenticated', 'is_anonymous', false)::text;
  v_cl_nosub := json_build_object('role', 'authenticated')::text;

  -- =========================================================================
  -- Fixtures (as postgres)
  -- =========================================================================
  begin
    v_step := 'auth users';
    insert into auth.users (id, aud, role, email)
    values
      (c_a, 'authenticated', 'authenticated', 'a3-2-user-a@example.invalid'),
      (c_b, 'authenticated', 'authenticated', 'a3-2-user-b@example.invalid'),
      (c_g, 'authenticated', 'authenticated', null);

    v_step := 'eras/regions';
    insert into public.eras (id, sort_order, is_active)
    values ('a32_era_one', 931, true), ('a32_era_two', 932, true), ('a32_era_off', 933, false),
           ('a32_era_daily', 934, true);
    insert into public.regions (id, sort_order, is_active, scoring_scale_km)
    values ('a32_region', 931, true, 200), ('a32_region_two', 932, true, 300),
           ('a32_region_off', 933, false, 100), ('a32_region_daily', 934, true, 100);

    v_step := 'images';
    insert into public.images
      (id, kind, status, era_id, region_id, country_code, storage_key, width, height, internal_title,
       ai_check_clothing, ai_check_architecture, ai_check_objects_text)
    select ('31000000-0000-4000-8000-0000000000' || lpad(s.n::text, 2, '0'))::uuid,
           s.kind::public.image_kind, s.status::public.image_status, s.era, s.region, 'MM',
           md5('a32-test-img-' || s.n) || '.webp', 1600, 1000 + s.n, 'A32INTERNAL title ' || s.n,
           s.kind = 'ai', s.kind = 'ai', s.kind = 'ai'
    from (
      select n, 'a32_region' as region, 'a32_era_one' as era, 'real' as kind, 'published' as status
      from generate_series(1, 6) n
      union all select n, 'a32_region', 'a32_era_two', 'real', 'published' from generate_series(7, 8) n
      union all select n, 'a32_region', 'a32_era_one', 'ai', 'published' from generate_series(9, 10) n
      union all select 11, 'a32_region', 'a32_era_one', 'real', 'draft'
      union all select 12, 'a32_region', 'a32_era_one', 'real', 'review'
      union all select n, 'a32_region_two', 'a32_era_two', 'real', 'published' from generate_series(13, 16) n
      union all select n, 'a32_region_two', 'a32_era_one', 'real', 'published' from generate_series(17, 21) n
      union all select n, 'a32_region', 'a32_era_two', 'ai', 'published' from generate_series(22, 24) n
      -- 25-29: today's Daily Challenge (A3.3). The set is fixed here so that the
      -- RPCs do not build one from the test pools (today's daily images are not
      -- Free Play images) and the pools stay exact.
      union all select n, 'a32_region_daily', 'a32_era_daily', 'real', 'published' from generate_series(25, 29) n
    ) s;

    v_step := 'image_answers';
    insert into public.image_answers
      (image_id, kind, year_min, year_max, lat, lng, acceptance_radius_km,
       location_label_tr, location_label_en, result_title_tr, result_title_en,
       source_url, author, license, ai_model, ai_prompt, ai_generated_on)
    select i.id, i.kind, 1873, 1877, 12.3456789, 98.7654321, 7.25,
           'A32SECRET loc tr', 'A32SECRET loc en', 'A32SECRET title tr', 'A32SECRET title en',
           case when i.kind = 'real' then 'https://example.org/A32SECRET/' || i.height end,
           case when i.kind = 'real' then 'A32SECRET author' end,
           case when i.kind = 'real' then 'A32SECRET license' end,
           case when i.kind = 'ai' then 'A32SECRET model' end,
           case when i.kind = 'ai' then 'A32PROMPT prompt text' end,
           case when i.kind = 'ai' then date '2024-01-01' end
    from public.images i
    where i.id::text like '31000000-0000-4000-8000-%';

    v_step := 'image_hints';
    insert into public.image_hints (image_id, position, title_tr, title_en, body_tr, body_en)
    select i.id, p, 'A32HINT' || p || ' title tr', 'A32HINT' || p || ' title en',
           'A32HINT' || p || ' body tr', 'A32HINT' || p || ' body en'
    from public.images i
    cross join generate_series(1, 3) p
    where i.id::text like '31000000-0000-4000-8000-%';

    v_step := 'today''s daily set';
    insert into public.daily_challenges (challenge_date)
    values ((now() at time zone 'Europe/Istanbul')::date);
    insert into public.daily_challenge_images (challenge_date, position, image_id)
    select (now() at time zone 'Europe/Istanbul')::date, n - 24,
           ('31000000-0000-4000-8000-0000000000' || lpad(n::text, 2, '0'))::uuid
    from generate_series(25, 29) n;

    v_step := 'games';
    insert into public.games (id, user_id, mode, filter_region_id, round_time_limit_seconds)
    values (c_ga, c_a, 'free', 'a32_region', null),
           (c_gb, c_b, 'free', 'a32_region', 60);
    insert into public.games (id, user_id, mode, filter_region_id, filter_kind, status, finished_at, total_score)
    values (c_gold, c_a, 'free', 'a32_region', 'real', 'abandoned', now(), 36000);
    insert into public.game_era_filters (game_id, era_id) values (c_gold, 'a32_era_one');

    v_step := 'rounds';
    insert into public.rounds (id, game_id, round_number, image_id, started_at, deadline_at)
    values (c_ra1, c_ga, 1, '31000000-0000-4000-8000-000000000007', now(), null),
           (c_rb1, c_gb, 1, '31000000-0000-4000-8000-000000000008', now(), now() + interval '60 seconds');
    insert into public.rounds (id, game_id, round_number, image_id)
    select ('34000000-0000-4000-8000-0000000000' || (10 + n))::uuid, c_gold, n,
           ('31000000-0000-4000-8000-00000000000' || n)::uuid
    from generate_series(1, 4) n;

    v_step := 'guesses';
    insert into public.guesses
      (round_id, guessed_year, guessed_lat, guessed_lng, hints_used, year_score, location_score, distance_km)
    select ('34000000-0000-4000-8000-0000000000' || (10 + n))::uuid, 1875, 12.3, 98.7, 0, 5000, 4000, 5.0
    from generate_series(1, 4) n;

    v_step := 'deferred checks of fixtures';
    set constraints all immediate;
    -- Back to the production behaviour (A3.3: RPCs now write daily rows, whose
    -- 'exactly 5 images' rule must be checked at commit, not per statement).
    set constraints all deferred;
  exception when others then
    raise exception 'Fixture error (%): % (%)', v_step, sqlerrm, sqlstate;
  end;

  v_tokens := jsonb_build_object(
    'GA', c_ga, 'GB', c_gb, 'GOLD', c_gold, 'RA1', c_ra1, 'RB1', c_rb1, 'NOPE', c_nope,
    'ROLD1', '34000000-0000-4000-8000-000000000011',
    'R', c_r, 'R2', c_r2, 'ROFF', 'a32_region_off',
    'E1', c_e1, 'E2', c_e2, 'EOFF', 'a32_era_off'
  );

  -- =========================================================================
  -- Part 1: single calls
  -- =========================================================================
  for t in
    select * from (values
      -- Foreign and unknown games/rounds: same answer, nothing leaks
      (101, 'B cannot start A''s game', 'B', $t$select public.start_round({GA})$t$, 'P0002:game_not_found'),
      (102, 'B cannot reveal a hint in A''s round', 'B', $t$select public.reveal_hint({RA1})$t$,
       'P0002:round_not_found'),
      (103, 'B cannot guess in A''s round', 'B', $t$select public.submit_guess({RA1}, 1875, 12.3, 98.7)$t$,
       'P0002:round_not_found'),
      (104, 'Guest cannot start A''s game', 'G', $t$select public.start_round({GA})$t$, 'P0002:game_not_found'),
      (105, 'Unknown game id gives the same error as a foreign one', 'A',
       $t$select public.start_round({NOPE})$t$, 'P0002:game_not_found'),
      (106, 'Unknown round id (hint)', 'A', $t$select public.reveal_hint({NOPE})$t$, 'P0002:round_not_found'),
      (107, 'Unknown round id (guess)', 'A', $t$select public.submit_guess({NOPE}, 1875, 12.3, 98.7)$t$,
       'P0002:round_not_found'),
      (108, 'Null game id', 'A', $t$select public.start_round(null)$t$, 'P0002:game_not_found'),
      (109, 'Null round id', 'A', $t$select public.submit_guess(null, 1875, 12.3, 98.7)$t$,
       'P0002:round_not_found'),
      (110, 'A cannot guess in B''s round', 'A', $t$select public.submit_guess({RB1}, 1875, 12.3, 98.7)$t$,
       'P0002:round_not_found'),
      (111, 'A sub without an auth user cannot create a game', 'GHOST',
       $t$select public.create_free_game(null, {R})$t$, '42501:not_authenticated'),
      (112, 'A sub without an auth user cannot start A''s game', 'GHOST',
       $t$select public.start_round({GA})$t$, 'P0002:game_not_found'),

      -- Finished (abandoned) game: nothing can be done
      (121, 'Start round in an abandoned game', 'A', $t$select public.start_round({GOLD})$t$,
       '55000:game_finished'),
      (122, 'Hint in an abandoned game', 'A', $t$select public.reveal_hint({ROLD1})$t$, '55000:game_finished'),
      (123, 'Guess in an abandoned game', 'A', $t$select public.submit_guess({ROLD1}, 1875, 12.3, 98.7)$t$,
       '55000:game_finished'),

      -- Guess input (own open untimed round RA1)
      (131, 'Year 2101', 'A', $t$select public.submit_guess({RA1}, 2101, 12.3, 98.7)$t$, '22023:invalid_year'),
      (132, 'Year -10000', 'A', $t$select public.submit_guess({RA1}, -10000, 12.3, 98.7)$t$,
       '22023:invalid_year'),
      (133, 'Latitude 90.0001', 'A', $t$select public.submit_guess({RA1}, 1875, 90.0001, 98.7)$t$,
       '22023:invalid_latitude'),
      (134, 'Latitude -91', 'A', $t$select public.submit_guess({RA1}, 1875, -91, 98.7)$t$,
       '22023:invalid_latitude'),
      (135, 'Latitude NaN', 'A', $t$select public.submit_guess({RA1}, 1875, 'NaN'::float8, 98.7)$t$,
       '22023:invalid_latitude'),
      (136, 'Longitude 180.0001', 'A', $t$select public.submit_guess({RA1}, 1875, 12.3, 180.0001)$t$,
       '22023:invalid_longitude'),
      (137, 'Longitude -Infinity', 'A', $t$select public.submit_guess({RA1}, 1875, 12.3, '-Infinity'::float8)$t$,
       '22023:invalid_longitude'),
      (138, 'Longitude NaN', 'A', $t$select public.submit_guess({RA1}, 1875, 12.3, 'NaN'::float8)$t$,
       '22023:invalid_longitude'),
      (139, 'Year missing', 'A', $t$select public.submit_guess({RA1}, null, 12.3, 98.7)$t$,
       '22023:guess_incomplete'),
      (140, 'Latitude missing', 'A', $t$select public.submit_guess({RA1}, 1875, null, 98.7)$t$,
       '22023:guess_incomplete'),
      (141, 'Longitude missing', 'A', $t$select public.submit_guess({RA1}, 1875, 12.3, null)$t$,
       '22023:guess_incomplete'),
      (142, 'Empty guess on an untimed round', 'A', $t$select public.submit_guess({RA1}, null, null, null)$t$,
       '22023:guess_incomplete'),
      (143, 'Boundary guess -9999 / -90 / -180 accepted', 'A',
       $t$select public.submit_guess({RA1}, -9999, -90, -180)$t$, '00000'),
      (144, 'Boundary guess 2100 / 90 / 180 accepted', 'A',
       $t$select public.submit_guess({RA1}, 2100, 90, 180)$t$, '00000'),
      (145, 'First hint on own open round', 'A', $t$select public.reveal_hint({RA1})$t$, '00000'),
      (146, 'Guest starts nothing in B''s game either', 'G', $t$select public.start_round({GB})$t$,
       'P0002:game_not_found'),

      -- Free Play filters (count and create validate identically)
      (151, 'count: unknown era', 'A', $t$select public.count_free_game_images(array['nope'], {R})$t$,
       '22023:invalid_era'),
      (152, 'create: unknown era', 'A', $t$select public.create_free_game(array['nope'], {R})$t$,
       '22023:invalid_era'),
      (153, 'count: inactive era', 'A', $t$select public.count_free_game_images(array[{EOFF}], {R})$t$,
       '22023:invalid_era'),
      (154, 'create: inactive era', 'A', $t$select public.create_free_game(array[{EOFF}], {R})$t$,
       '22023:invalid_era'),
      (155, 'count: duplicate era', 'A', $t$select public.count_free_game_images(array[{E1}, {E1}], {R})$t$,
       '22023:invalid_era'),
      (156, 'create: duplicate era', 'A', $t$select public.create_free_game(array[{E1}, {E1}], {R})$t$,
       '22023:invalid_era'),
      (157, 'count: null era element', 'A',
       $t$select public.count_free_game_images(array[{E1}, null], {R})$t$, '22023:invalid_era'),
      (158, 'create: null era element', 'A', $t$select public.create_free_game(array[{E1}, null], {R})$t$,
       '22023:invalid_era'),
      (159, 'count: 2-D era array', 'A',
       $t$select public.count_free_game_images(array[array[{E1}], array[{E2}]], {R})$t$, '22023:invalid_era'),
      (160, 'create: 2-D era array', 'A',
       $t$select public.create_free_game(array[array[{E1}], array[{E2}]], {R})$t$, '22023:invalid_era'),
      (161, 'count: unknown region', 'A', $t$select public.count_free_game_images(null, 'nope')$t$,
       '22023:invalid_region'),
      (162, 'create: unknown region', 'A', $t$select public.create_free_game(null, 'nope')$t$,
       '22023:invalid_region'),
      (163, 'count: inactive region', 'A', $t$select public.count_free_game_images(null, {ROFF})$t$,
       '22023:invalid_region'),
      (164, 'create: inactive region', 'A', $t$select public.create_free_game(null, {ROFF})$t$,
       '22023:invalid_region'),
      (165, 'count: empty region id', 'A', $t$select public.count_free_game_images(null, '')$t$,
       '22023:invalid_region'),
      (166, 'create: empty region id', 'A', $t$select public.create_free_game(null, '')$t$,
       '22023:invalid_region'),
      (167, 'count: kind photo', 'A', $t$select public.count_free_game_images(null, {R}, 'photo')$t$,
       '22023:invalid_kind'),
      (168, 'create: kind photo', 'A', $t$select public.create_free_game(null, {R}, 'photo')$t$,
       '22023:invalid_kind'),
      (169, 'count: kind REAL (case)', 'A', $t$select public.count_free_game_images(null, {R}, 'REAL')$t$,
       '22023:invalid_kind'),
      (170, 'create: kind REAL (case)', 'A', $t$select public.create_free_game(null, {R}, 'REAL')$t$,
       '22023:invalid_kind'),
      (171, 'create: time limit 45', 'A', $t$select public.create_free_game(null, {R}, null, 45)$t$,
       '22023:invalid_time_limit'),
      (172, 'create: time limit 0', 'A', $t$select public.create_free_game(null, {R}, null, 0)$t$,
       '22023:invalid_time_limit'),
      (173, 'create: time limit 600 (DB allows, product does not)', 'A',
       $t$select public.create_free_game(null, {R}, null, 600)$t$, '22023:invalid_time_limit'),
      (174, 'create: time limit -30', 'A', $t$select public.create_free_game(null, {R}, null, -30)$t$,
       '22023:invalid_time_limit'),
      (175, 'create: 30 s', 'A', $t$select public.create_free_game(null, {R}, null, 30)$t$, '00000'),
      (176, 'create: 60 s', 'A', $t$select public.create_free_game(null, {R}, null, 60)$t$, '00000'),
      (177, 'create: 120 s', 'A', $t$select public.create_free_game(null, {R}, null, 120)$t$, '00000'),
      (178, 'create: untimed', 'A', $t$select public.create_free_game(null, {R}, null, null)$t$, '00000'),
      (179, 'count: empty era array = all eras', 'A',
       $t$select public.count_free_game_images(array[]::text[], {R})$t$, '00000'),
      (180, 'create: 4 matching images -> not enough', 'A',
       $t$select public.create_free_game(array[{E2}], {R2})$t$, '55000:not_enough_images'),
      (181, 'create: 0 matching images -> not enough', 'A',
       $t$select public.create_free_game(array[{E2}], {R2}, 'ai')$t$, '55000:not_enough_images'),
      (182, 'Guest (anonymous sign-in) creates a game', 'G',
       $t$select public.create_free_game(null, {R})$t$, '00000'),

      -- Clients still cannot write game tables or read secrets directly
      (191, 'A cannot insert a guess directly', 'A',
       $t$insert into public.guesses (round_id, guessed_year, guessed_lat, guessed_lng, hints_used,
          year_score, location_score, distance_km) values ({RA1}, 1875, 12.3, 98.7, 0, 5000, 5000, 1)$t$,
       '42501'),
      (192, 'A cannot change a game total', 'A',
       $t$update public.games set total_score = 50000 where id = {GA}$t$, '42501'),
      (193, 'A cannot read answers', 'A', $t$select year_min from public.image_answers$t$, '42501'),
      (194, 'A cannot read images', 'A', $t$select storage_key from public.images$t$, '42501'),
      (195, 'A cannot reveal hints by updating the round', 'A',
       $t$update public.rounds set hints_revealed = 3 where id = {RA1}$t$, '42501'),
      (196, 'Second guess row for a round is blocked by the primary key', 'postgres',
       $t$insert into public.guesses (round_id, hints_used, year_score, location_score, timed_out)
          values ({ROLD1}, 0, 0, 0, true)$t$, '23505')
    ) v(n, label, actor, stmt, expected)

    -- anon / service_role cannot execute; authenticated without sub is rejected
    union all
    select 300 + row_number() over (order by a.ord, f.k)::int,
           format('%s cannot call %s', a.actor, f.name), a.actor, f.stmt, a.expected
    from (values (1, 'anon', '42501'), (2, 'service_role', '42501'),
                 (3, 'NOSUB', '42501:not_authenticated')) a(ord, actor, expected)
    cross join (values
      (1, 'count_free_game_images', $t$select public.count_free_game_images()$t$),
      (2, 'create_free_game', $t$select public.create_free_game(null, {R})$t$),
      (3, 'start_round', $t$select public.start_round({GA})$t$),
      (4, 'reveal_hint', $t$select public.reveal_hint({RA1})$t$),
      (5, 'submit_guess', $t$select public.submit_guess({RA1}, 1875, 12.3, 98.7)$t$)
    ) f(k, name, stmt)

    order by 1
  loop
    v_stmt := t.stmt;
    for v_tok in select key, value from jsonb_each_text(v_tokens) loop
      v_stmt := replace(v_stmt, '{' || v_tok.key || '}', quote_literal(v_tok.value));
    end loop;
    v_expected_state := split_part(t.expected, ':', 1);
    v_expected_code := nullif(split_part(t.expected, ':', 2), '');

    begin
      v_step := 'set role';
      if t.actor in ('A', 'B', 'G', 'GHOST', 'NOSUB') then
        perform set_config('request.jwt.claims',
          case t.actor when 'A' then v_cl_a when 'B' then v_cl_b when 'G' then v_cl_g
                       when 'GHOST' then v_cl_ghost else v_cl_nosub end, true);
        set local role authenticated;
      elsif t.actor in ('anon', 'service_role') then
        perform set_config('request.jwt.claims', json_build_object('role', t.actor)::text, true);
        execute format('set local role %I', t.actor);
      end if;
      v_step := 'call';
      execute v_stmt;
      raise exception using errcode = 'P0001', message = '__a32_no_error__';
    exception when others then
      get stacked diagnostics v_detail = pg_exception_detail, v_hint = pg_exception_hint;
      if v_step = 'set role' then
        v_skipped := v_skipped + 1;
        v_report := v_report || format(E'SKIP %s %s: cannot switch role (%s)\n', t.n, t.label, sqlerrm);
      elsif sqlerrm = '__a32_no_error__' then
        if v_expected_state = '00000' then
          v_passed := v_passed + 1;
          v_report := v_report || format(E'PASS %s %s\n', t.n, t.label);
        else
          v_failed := v_failed + 1;
          v_report := v_report || format(E'FAIL %s %s: expected %s, call succeeded\n', t.n, t.label, t.expected);
        end if;
      elsif sqlstate = v_expected_state
            and (v_expected_code is null
                 or (sqlerrm = v_expected_code and coalesce(v_detail, '') = '' and coalesce(v_hint, '') = ''))
      then
        v_passed := v_passed + 1;
        v_report := v_report || format(E'PASS %s %s -> %s %s\n', t.n, t.label, sqlstate, sqlerrm);
      else
        v_failed := v_failed + 1;
        v_report := v_report || format(E'FAIL %s %s: expected %s, got %s %s (detail: %s, hint: %s)\n',
                                       t.n, t.label, t.expected, sqlstate, sqlerrm, v_detail, v_hint);
      end if;
    end;
  end loop;

  -- =========================================================================
  -- Part 2: scenarios
  -- =========================================================================

  -- -------------------------------------------------------------------------
  -- S1 count_free_game_images: exact counts, drafts excluded, count and
  --    create_free_game always agree.
  -- -------------------------------------------------------------------------
  for t in
    select * from (values
      ('S1.01', 'region (15 images, 13 published; draft and review excluded)', null::text[], 'a32_region',
       null::text, 13::bigint),
      ('S1.02', 'region + era one', array['a32_era_one'], 'a32_region', null, 8),
      ('S1.03', 'region + era one + real', array['a32_era_one'], 'a32_region', 'real', 6),
      ('S1.04', 'region + era one + ai', array['a32_era_one'], 'a32_region', 'ai', 2),
      ('S1.05', 'region + era two', array['a32_era_two'], 'a32_region', null, 5),
      ('S1.06', 'region + both eras', array['a32_era_one', 'a32_era_two'], 'a32_region', null, 13),
      ('S1.07', 'region + both eras (other order)', array['a32_era_two', 'a32_era_one'], 'a32_region', null, 13),
      ('S1.08', 'region + ai', null, 'a32_region', 'ai', 5),
      ('S1.09', 'region + empty era list', array[]::text[], 'a32_region', null, 13),
      ('S1.10', 'region two', null, 'a32_region_two', null, 9),
      ('S1.11', 'region two + era two (4)', array['a32_era_two'], 'a32_region_two', null, 4),
      ('S1.12', 'region two + era one (exactly 5)', array['a32_era_one'], 'a32_region_two', null, 5),
      ('S1.13', 'region two + era two + ai (0)', array['a32_era_two'], 'a32_region_two', 'ai', 0),
      ('S1.14', 'region + era two + real', array['a32_era_two'], 'a32_region', 'real', 2),
      ('S1.15', 'test eras, all regions', array['a32_era_one', 'a32_era_two'], null, null, 22),
      ('S1.16', 'no filter (whole database, independent count)', null, null, null, null),
      ('S1.17', 'only real (whole database, independent count)', null, null, 'real', null),
      ('S1.18', 'only ai (whole database, independent count)', null, null, 'ai', null)
    ) v(id, label, eras, region, kind, expected)
  loop
    begin
      v_step := t.id || ' expected';
      v_expected := coalesce(t.expected, (
        select count(*) from public.images i
        where i.status = 'published'
          and (t.eras is null or i.era_id = any (t.eras))
          and (t.region is null or i.region_id = t.region)
          and (t.kind is null or i.kind::text = t.kind)
          -- A3.3: today's (Istanbul date) daily images are not Free Play images.
          and not exists (
            select 1 from public.daily_challenge_images d
            where d.image_id = i.id
              and d.challenge_date = (now() at time zone 'Europe/Istanbul')::date)
      ));

      v_step := t.id || ' count';
      perform set_config('request.jwt.claims', v_cl_a, true);
      set local role authenticated;
      v_resp := public.count_free_game_images(t.eras, t.region, t.kind);
      set local role none;

      v_checks := v_checks || jsonb_build_array(jsonb_build_object(
        'id', t.id, 'label', 'count: ' || t.label,
        'ok', (v_resp->>'count')::bigint = v_expected
              and (v_resp->>'enough')::boolean = (v_expected >= 5),
        'info', format('expected %s, got %s', v_expected, v_resp)));
      v_shapes := v_shapes || jsonb_build_array(jsonb_build_object(
        'id', t.id || '.shape', 'resp', v_resp, 'paths', to_jsonb(c_paths_count)));

      v_step := t.id || ' create';
      begin
        perform set_config('request.jwt.claims', v_cl_a, true);
        set local role authenticated;
        perform public.create_free_game(t.eras, t.region, t.kind, null);
        v_err := 'ok';
        raise exception using errcode = 'P0001', message = '__a32_undo__';
      exception when others then
        if sqlerrm <> '__a32_undo__' then
          v_err := sqlstate || ':' || sqlerrm;
        end if;
      end;
      set local role none;

      v_checks := v_checks || jsonb_build_array(jsonb_build_object(
        'id', t.id || '.create', 'label', 'create_free_game agrees with enough: ' || t.label,
        'ok', case when (v_resp->>'enough')::boolean then v_err = 'ok'
                   else v_err = '55000:not_enough_images' end,
        'info', format('enough %s, create %s', v_resp->>'enough', v_err)));

      raise exception using errcode = 'P0001', message = '__a32_done__';
    exception when others then
      if sqlerrm <> '__a32_done__' then
        v_checks := v_checks || jsonb_build_array(jsonb_build_object(
          'id', t.id, 'label', 'scenario aborted at ' || v_step, 'ok', false, 'info', sqlstate || ' ' || sqlerrm));
      end if;
    end;
  end loop;

  -- -------------------------------------------------------------------------
  -- S2 create_free_game: response, stored filters, older game abandoned.
  -- -------------------------------------------------------------------------
  begin
    v_step := 'S2 create';
    perform set_config('request.jwt.claims', v_cl_a, true);
    set local role authenticated;
    v_resp := public.create_free_game(array[c_e2, c_e1], c_r, 'real', 60);
    set local role none;
    v_game := (v_resp->>'game_id')::uuid;

    v_shapes := v_shapes || jsonb_build_array(jsonb_build_object(
      'id', 'S2.shape', 'resp', v_resp, 'paths', to_jsonb(c_paths_create)));
    v_leaks := v_leaks || jsonb_build_array(jsonb_build_object(
      'id', 'S2.leak', 'resp', v_resp, 'forbidden', to_jsonb(c_before_guess)));

    v_checks := v_checks || jsonb_build_array(jsonb_build_object(
      'id', 'S2.01', 'label', 'create response values (sorted eras, region, kind, 60 s, 5 rounds, score 0)',
      'ok', v_resp->'filters'->'era_ids' = jsonb_build_array(c_e1, c_e2)
            and v_resp->'filters'->>'region_id' = c_r
            and v_resp->'filters'->>'kind' = 'real'
            and (v_resp->>'round_time_limit_seconds')::int = 60
            and v_resp->>'mode' = 'free' and v_resp->>'status' = 'in_progress'
            and (v_resp->>'round_count')::int = 5 and (v_resp->>'total_score')::int = 0,
      'info', v_resp::text));

    select count(*) into v_n from public.games g
    where g.id = v_game and g.user_id = c_a and g.mode = 'free' and g.status = 'in_progress'
      and g.filter_region_id = c_r and g.filter_kind = 'real' and g.round_time_limit_seconds = 60;
    select count(*) into v_m from public.game_era_filters f where f.game_id = v_game and f.era_id in (c_e1, c_e2);
    v_checks := v_checks || jsonb_build_array(jsonb_build_object(
      'id', 'S2.02', 'label', 'game row of the caller with the filters and 2 era filter rows',
      'ok', v_n = 1 and v_m = 2, 'info', format('game rows %s, era rows %s', v_n, v_m)));

    v_checks := v_checks || jsonb_build_array(jsonb_build_object(
      'id', 'S2.03', 'label', 'older in-progress Free Play game GA became abandoned with finished_at',
      'ok', exists (select 1 from public.games g where g.id = c_ga and g.status = 'abandoned'
                    and g.finished_at is not null),
      'info', (select g.status::text from public.games g where g.id = c_ga)));
    v_checks := v_checks || jsonb_build_array(jsonb_build_object(
      'id', 'S2.04', 'label', 'exactly one in-progress Free Play game of A; B''s game untouched',
      'ok', (select count(*) from public.games g where g.user_id = c_a and g.mode = 'free'
             and g.status = 'in_progress') = 1
            and exists (select 1 from public.games g where g.id = c_gb and g.status = 'in_progress'),
      'info', ''));

    v_step := 'S2 world create';
    perform set_config('request.jwt.claims', v_cl_a, true);
    set local role authenticated;
    v_resp := public.create_free_game();
    set local role none;
    v_checks := v_checks || jsonb_build_array(jsonb_build_object(
      'id', 'S2.05', 'label', 'create without filters: eras/region/kind null, untimed, previous game abandoned',
      'ok', jsonb_typeof(v_resp->'filters'->'era_ids') = 'null'
            and jsonb_typeof(v_resp->'filters'->'region_id') = 'null'
            and jsonb_typeof(v_resp->'filters'->'kind') = 'null'
            and jsonb_typeof(v_resp->'round_time_limit_seconds') = 'null'
            and exists (select 1 from public.games g where g.id = v_game and g.status = 'abandoned')
            and not exists (select 1 from public.game_era_filters f where f.game_id = (v_resp->>'game_id')::uuid),
      'info', v_resp::text));

    raise exception using errcode = 'P0001', message = '__a32_done__';
  exception when others then
    if sqlerrm <> '__a32_done__' then
      v_checks := v_checks || jsonb_build_array(jsonb_build_object(
        'id', 'S2', 'label', 'scenario aborted at ' || v_step, 'ok', false, 'info', sqlstate || ' ' || sqlerrm));
    end if;
  end;

  -- -------------------------------------------------------------------------
  -- S3 full untimed game: start, resume, unseen first, no repeats, 5 rounds,
  --    completion, nothing after completion.
  -- -------------------------------------------------------------------------
  begin
    v_step := 'S3 create';
    perform set_config('request.jwt.claims', v_cl_a, true);
    set local role authenticated;
    v_resp := public.create_free_game(array[c_e1], c_r, 'real', null);
    v_game := (v_resp->>'game_id')::uuid;
    v_step := 'S3 start 1';
    v_resp := public.start_round(v_game);
    set local role none;
    v_round := (v_resp->'round'->>'round_id')::uuid;
    select r.image_id into v_img from public.rounds r where r.id = v_round;

    v_shapes := v_shapes || jsonb_build_array(jsonb_build_object(
      'id', 'S3.shape.start', 'resp', v_resp, 'paths', to_jsonb(c_paths_game || c_paths_round)));
    v_leaks := v_leaks || jsonb_build_array(jsonb_build_object(
      'id', 'S3.leak.start', 'resp', v_resp, 'forbidden', to_jsonb(c_before_guess)));

    v_checks := v_checks || jsonb_build_array(jsonb_build_object(
      'id', 'S3.01', 'label', 'first round: number 1, not resumed, no hints, untimed, 0 played',
      'ok', (v_resp->'round'->>'round_number')::int = 1
            and (v_resp->'round'->>'resumed')::boolean = false
            and (v_resp->'round'->>'hints_revealed')::int = 0
            and (v_resp->'round'->>'hints_available')::int = 3
            and v_resp->'round'->'hints' = '[]'::jsonb
            and jsonb_typeof(v_resp->'round'->'deadline_at') = 'null'
            and (v_resp->'game'->>'rounds_played')::int = 0
            and v_resp->'game'->>'status' = 'in_progress',
      'info', v_resp::text));
    v_checks := v_checks || jsonb_build_array(jsonb_build_object(
      'id', 'S3.02', 'label', 'image fields equal the round''s image; image is published and matches the filter',
      'ok', exists (
        select 1 from public.images i
        where i.id = v_img
          and i.storage_key = v_resp->'round'->'image'->>'storage_key'
          and i.kind::text = v_resp->'round'->'image'->>'kind'
          and i.width = (v_resp->'round'->'image'->>'width')::int
          and i.height = (v_resp->'round'->'image'->>'height')::int
          and i.status = 'published' and i.region_id = c_r and i.era_id = c_e1 and i.kind = 'real'),
      'info', v_resp->'round'->>'image'));
    v_checks := v_checks || jsonb_build_array(jsonb_build_object(
      'id', 'S3.03', 'label', 'unseen images first: round 1 is image 5 or 6 (A saw 1-4 before)',
      'ok', v_img in ('31000000-0000-4000-8000-000000000005', '31000000-0000-4000-8000-000000000006'),
      'info', v_img::text));
    v_checks := v_checks || jsonb_build_array(jsonb_build_object(
      'id', 'S3.04', 'label', 'round start time is the server time (now())',
      'ok', exists (select 1 from public.rounds r where r.id = v_round and r.started_at = now()
                    and r.deadline_at is null),
      'info', ''));

    v_step := 'S3 resume';
    perform set_config('request.jwt.claims', v_cl_a, true);
    set local role authenticated;
    v_resp2 := public.start_round(v_game);
    set local role none;
    v_checks := v_checks || jsonb_build_array(jsonb_build_object(
      'id', 'S3.05', 'label', 'start_round on an open round resumes it (same round, no new round)',
      'ok', (v_resp2->'round'->>'round_id')::uuid = v_round
            and (v_resp2->'round'->>'resumed')::boolean
            and v_resp2->'round'->'image' = v_resp->'round'->'image'
            and (select count(*) from public.rounds r where r.game_id = v_game) = 1,
      'info', v_resp2::text));
    v_leaks := v_leaks || jsonb_build_array(jsonb_build_object(
      'id', 'S3.leak.resume', 'resp', v_resp2, 'forbidden', to_jsonb(c_before_guess)));

    -- Rounds 1..5
    v_imgs := array[v_img];
    for v_i in 1..5 loop
      v_step := 'S3 guess ' || v_i;
      perform set_config('request.jwt.claims', v_cl_a, true);
      set local role authenticated;
      v_resp := public.submit_guess(v_round, 1875, 12.3456789, 98.7654321);
      if v_i < 5 then
        v_step := 'S3 start ' || (v_i + 1);
        v_resp2 := public.start_round(v_game);
        v_round := (v_resp2->'round'->>'round_id')::uuid;
      end if;
      set local role none;
      if v_i < 5 then
        select r.image_id into v_img from public.rounds r where r.id = v_round;
        v_imgs := v_imgs || v_img;
      end if;
    end loop;

    v_checks := v_checks || jsonb_build_array(jsonb_build_object(
      'id', 'S3.06', 'label', 'rounds 1-2 are the unseen images 5 and 6, rounds 3-5 are 1-4',
      'ok', (select array_agg(x order by x) from unnest(v_imgs[1:2]) x)
              = array['31000000-0000-4000-8000-000000000005', '31000000-0000-4000-8000-000000000006']::uuid[]
            and v_imgs[3:5] <@ array['31000000-0000-4000-8000-000000000001',
                                     '31000000-0000-4000-8000-000000000002',
                                     '31000000-0000-4000-8000-000000000003',
                                     '31000000-0000-4000-8000-000000000004']::uuid[],
      'info', v_imgs::text));
    v_checks := v_checks || jsonb_build_array(jsonb_build_object(
      'id', 'S3.07', 'label', 'five different images, all published and matching the filter',
      'ok', (select count(distinct x) from unnest(v_imgs) x) = 5
            and (select count(*) from public.images i where i.id = any (v_imgs)
                 and i.status = 'published' and i.region_id = c_r and i.era_id = c_e1 and i.kind = 'real') = 5,
      'info', v_imgs::text));
    v_checks := v_checks || jsonb_build_array(jsonb_build_object(
      'id', 'S3.08', 'label', 'after round 5: game completed, 5 played, total = sum of guess scores',
      'ok', v_resp->'game'->>'status' = 'completed'
            and (v_resp->'game'->>'rounds_played')::int = 5
            and exists (
              select 1 from public.games g
              where g.id = v_game and g.status = 'completed' and g.finished_at is not null
                and g.total_score = (v_resp->'game'->>'total_score')::int
                and g.total_score = (select sum(gs.round_score) from public.rounds r
                                     join public.guesses gs on gs.round_id = r.id where r.game_id = v_game)
                and g.total_score = 50000),
      'info', v_resp->>'game'));

    v_step := 'S3 after completion';
    begin
      perform set_config('request.jwt.claims', v_cl_a, true);
      set local role authenticated;
      perform public.start_round(v_game);
      v_err := 'no error';
    exception when others then
      v_err := sqlstate || ':' || sqlerrm;
    end;
    set local role none;
    v_checks := v_checks || jsonb_build_array(jsonb_build_object(
      'id', 'S3.09', 'label', 'no 6th round: start_round on a completed game -> game_finished',
      'ok', v_err = '55000:game_finished', 'info', v_err));
    begin
      perform set_config('request.jwt.claims', v_cl_a, true);
      set local role authenticated;
      perform public.reveal_hint(v_round);
      v_err := 'no error';
    exception when others then
      v_err := sqlstate || ':' || sqlerrm;
    end;
    set local role none;
    v_checks := v_checks || jsonb_build_array(jsonb_build_object(
      'id', 'S3.10', 'label', 'hint in a completed game -> game_finished', 'ok', v_err = '55000:game_finished',
      'info', v_err));
    begin
      perform set_config('request.jwt.claims', v_cl_a, true);
      set local role authenticated;
      perform public.submit_guess(v_round, 1875, 12.3, 98.7);
      v_err := 'no error';
    exception when others then
      v_err := sqlstate || ':' || sqlerrm;
    end;
    set local role none;
    v_checks := v_checks || jsonb_build_array(jsonb_build_object(
      'id', 'S3.11', 'label', 'guess in a completed game -> game_finished', 'ok', v_err = '55000:game_finished',
      'info', v_err));

    raise exception using errcode = 'P0001', message = '__a32_done__';
  exception when others then
    if sqlerrm <> '__a32_done__' then
      v_checks := v_checks || jsonb_build_array(jsonb_build_object(
        'id', 'S3', 'label', 'scenario aborted at ' || v_step, 'ok', false, 'info', sqlstate || ' ' || sqlerrm));
    end if;
  end;

  -- -------------------------------------------------------------------------
  -- S4 hints: one at a time, in order, only the revealed one, max 3, penalty,
  --    nothing after the guess, single guess.
  -- -------------------------------------------------------------------------
  begin
    v_step := 'S4 create/start';
    perform set_config('request.jwt.claims', v_cl_a, true);
    set local role authenticated;
    v_resp := public.create_free_game(null, c_r);
    v_game := (v_resp->>'game_id')::uuid;
    v_resp := public.start_round(v_game);
    v_round := (v_resp->'round'->>'round_id')::uuid;
    v_step := 'S4 hint 1';
    v_resp := public.reveal_hint(v_round);
    set local role none;

    v_shapes := v_shapes || jsonb_build_array(jsonb_build_object(
      'id', 'S4.shape.hint', 'resp', v_resp, 'paths', to_jsonb(c_paths_hint)));
    v_leaks := v_leaks || jsonb_build_array(jsonb_build_object(
      'id', 'S4.leak.hint1', 'resp', v_resp,
      'forbidden', to_jsonb(array['A32SECRET', 'A32HINT2', 'A32HINT3', 'A32PROMPT', 'A32INTERNAL',
                                  '12.3456789', '98.7654321'])));
    v_checks := v_checks || jsonb_build_array(jsonb_build_object(
      'id', 'S4.01', 'label', 'first reveal returns hint 1 (both languages)',
      'ok', (v_resp->>'hints_revealed')::int = 1 and (v_resp->'hint'->>'position')::int = 1
            and v_resp->'hint'->>'title_tr' = 'A32HINT1 title tr'
            and v_resp->'hint'->>'body_en' = 'A32HINT1 body en'
            and (v_resp->>'round_id')::uuid = v_round,
      'info', v_resp::text));

    v_step := 'S4 resume with hint';
    perform set_config('request.jwt.claims', v_cl_a, true);
    set local role authenticated;
    v_resp := public.start_round(v_game);
    set local role none;
    v_shapes := v_shapes || jsonb_build_array(jsonb_build_object(
      'id', 'S4.shape.resume', 'resp', v_resp,
      'paths', to_jsonb(c_paths_game || c_paths_round || c_paths_round_hints)));
    v_leaks := v_leaks || jsonb_build_array(jsonb_build_object(
      'id', 'S4.leak.resume', 'resp', v_resp,
      'forbidden', to_jsonb(array['A32SECRET', 'A32HINT2', 'A32HINT3', 'A32PROMPT', 'A32INTERNAL',
                                  '12.3456789', '98.7654321'])));
    v_checks := v_checks || jsonb_build_array(jsonb_build_object(
      'id', 'S4.02', 'label', 'resumed round lists exactly the revealed hint 1',
      'ok', jsonb_array_length(v_resp->'round'->'hints') = 1
            and (v_resp->'round'->'hints'->0->>'position')::int = 1
            and (v_resp->'round'->>'hints_revealed')::int = 1,
      'info', v_resp->'round'->>'hints'));

    v_step := 'S4 hints 2, 3';
    perform set_config('request.jwt.claims', v_cl_a, true);
    set local role authenticated;
    v_resp := public.reveal_hint(v_round);
    v_resp2 := public.reveal_hint(v_round);
    set local role none;
    v_checks := v_checks || jsonb_build_array(jsonb_build_object(
      'id', 'S4.03', 'label', 'second and third reveal return hints 2 and 3 in order',
      'ok', (v_resp->'hint'->>'position')::int = 2 and v_resp->'hint'->>'title_en' = 'A32HINT2 title en'
            and (v_resp2->'hint'->>'position')::int = 3 and (v_resp2->>'hints_revealed')::int = 3,
      'info', v_resp::text || ' / ' || v_resp2::text));
    v_leaks := v_leaks || jsonb_build_array(jsonb_build_object(
      'id', 'S4.leak.hint2', 'resp', v_resp,
      'forbidden', to_jsonb(array['A32SECRET', 'A32HINT1', 'A32HINT3', 'A32PROMPT', 'A32INTERNAL'])));

    begin
      perform set_config('request.jwt.claims', v_cl_a, true);
      set local role authenticated;
      perform public.reveal_hint(v_round);
      v_err := 'no error';
    exception when others then
      v_err := sqlstate || ':' || sqlerrm;
    end;
    set local role none;
    v_checks := v_checks || jsonb_build_array(jsonb_build_object(
      'id', 'S4.04', 'label', 'fourth reveal -> no_more_hints; round keeps 3',
      'ok', v_err = '55000:no_more_hints'
            and (select r.hints_revealed from public.rounds r where r.id = v_round) = 3,
      'info', v_err));

    v_step := 'S4 guess';
    perform set_config('request.jwt.claims', v_cl_a, true);
    set local role authenticated;
    v_resp := public.submit_guess(v_round, 1875, 12.3456789, 98.7654321);
    set local role none;
    v_checks := v_checks || jsonb_build_array(jsonb_build_object(
      'id', 'S4.05', 'label', 'exact guess with 3 hints: 5000 + 5000 - 1500 = 8500; hints_used from the server',
      'ok', (v_resp->'score'->>'year_score')::int = 5000 and (v_resp->'score'->>'location_score')::int = 5000
            and (v_resp->'score'->>'hint_penalty')::int = 1500 and (v_resp->'score'->>'round_score')::int = 8500
            and exists (select 1 from public.guesses gs where gs.round_id = v_round and gs.hints_used = 3
                        and gs.round_score = 8500 and not gs.timed_out),
      'info', v_resp->>'score'));

    begin
      perform set_config('request.jwt.claims', v_cl_a, true);
      set local role authenticated;
      perform public.reveal_hint(v_round);
      v_err := 'no error';
    exception when others then
      v_err := sqlstate || ':' || sqlerrm;
    end;
    set local role none;
    v_checks := v_checks || jsonb_build_array(jsonb_build_object(
      'id', 'S4.06', 'label', 'hint after the guess -> round_already_guessed', 'ok',
      v_err = '55000:round_already_guessed', 'info', v_err));

    begin
      perform set_config('request.jwt.claims', v_cl_a, true);
      set local role authenticated;
      perform public.submit_guess(v_round, 1875, 12.3456789, 98.7654321);
      v_err := 'no error';
    exception when others then
      v_err := sqlstate || ':' || sqlerrm;
    end;
    set local role none;
    v_checks := v_checks || jsonb_build_array(jsonb_build_object(
      'id', 'S4.07', 'label', 'second guess on the same round -> round_already_guessed; still one guess row',
      'ok', v_err = '55000:round_already_guessed'
            and (select count(*) from public.guesses gs where gs.round_id = v_round) = 1,
      'info', v_err));

    raise exception using errcode = 'P0001', message = '__a32_done__';
  exception when others then
    if sqlerrm <> '__a32_done__' then
      v_checks := v_checks || jsonb_build_array(jsonb_build_object(
        'id', 'S4', 'label', 'scenario aborted at ' || v_step, 'ok', false, 'info', sqlstate || ' ' || sqlerrm));
    end if;
  end;

  -- -------------------------------------------------------------------------
  -- S5 scoring: equals private.score_round_with_scale; D from the game's
  --    region (200 / 300), world 1500 without region; answer after the guess;
  --    AI answer without the prompt.
  -- -------------------------------------------------------------------------
  for t in
    select * from (values
      ('S5.R', 'region a32_region (D 200)', null::text[], 'a32_region', null::text, 200::float8),
      ('S5.R2', 'region a32_region_two (D 300)', null, 'a32_region_two', null, 300),
      ('S5.W', 'no region (world, D 1500)', array['a32_era_one', 'a32_era_two'], null, null, 1500),
      ('S5.AI', 'AI images (D 200)', null, 'a32_region', 'ai', 200)
    ) v(id, label, eras, region, kind, scale)
  loop
    begin
      v_step := t.id || ' play';
      perform set_config('request.jwt.claims', v_cl_a, true);
      set local role authenticated;
      v_resp := public.create_free_game(t.eras, t.region, t.kind, null);
      v_game := (v_resp->>'game_id')::uuid;
      v_resp := public.start_round(v_game);
      v_round := (v_resp->'round'->>'round_id')::uuid;
      v_resp2 := v_resp;
      v_resp := public.submit_guess(v_round, 1880, 15.0, 100.0);
      set local role none;

      select * into v_score
      from private.score_round_with_scale(1873, 1877, 12.3456789, 98.7654321, 7.25, 1880, 15.0, 100.0, 0, t.scale);

      v_shapes := v_shapes || jsonb_build_array(jsonb_build_object(
        'id', t.id || '.shape', 'resp', v_resp, 'paths', to_jsonb(c_paths_submit)));
      v_leaks := v_leaks || jsonb_build_array(jsonb_build_object(
        'id', t.id || '.leak', 'resp', v_resp,
        -- A11.1: hint cards are shown after the guess; prompt / internal title never
        'forbidden', to_jsonb(array['A32PROMPT', 'A32INTERNAL'])));

      v_checks := v_checks || jsonb_build_array(jsonb_build_object(
        'id', t.id || '.01', 'label', t.label || ': score = private.score_round_with_scale with D ' || t.scale,
        'ok', (v_resp->'score'->>'distance_scale_km')::float8 = t.scale
              and (v_resp->'score'->>'year_score')::int = v_score.year_score
              and (v_resp->'score'->>'location_score')::int = v_score.location_score
              and (v_resp->'score'->>'round_score')::int = v_score.total_score
              and (v_resp->'score'->>'year_error')::int = v_score.year_error
              and abs((v_resp->'score'->>'distance_km')::float8 - v_score.distance_km) < 1e-9
              and (v_resp->'score'->>'hint_penalty')::int = 0
              and (v_resp->>'timed_out')::boolean = false,
        'info', format('got %s, expected %s', v_resp->'score', row_to_json(v_score))));
      v_checks := v_checks || jsonb_build_array(jsonb_build_object(
        'id', t.id || '.02', 'label', t.label || ': guess row and game total match the response',
        'ok', exists (
          select 1 from public.guesses gs
          where gs.round_id = v_round and gs.guessed_year = 1880 and gs.guessed_lat = 15.0
            and gs.guessed_lng = 100.0 and gs.hints_used = 0 and not gs.timed_out
            and gs.year_score = v_score.year_score and gs.location_score = v_score.location_score
            and gs.round_score = v_score.total_score)
          and (select g.total_score from public.games g where g.id = v_game) = v_score.total_score
          and (v_resp->'game'->>'total_score')::int = v_score.total_score
          and (v_resp->'game'->>'rounds_played')::int = 1
          and v_resp->'guess' = jsonb_build_object('year', 1880, 'lat', 15.0, 'lng', 100.0),
        'info', v_resp->>'game'));
      v_checks := v_checks || jsonb_build_array(jsonb_build_object(
        'id', t.id || '.03', 'label', t.label || ': answer is revealed after the guess',
        'ok', (v_resp->'answer'->>'year_min')::int = 1873 and (v_resp->'answer'->>'year_max')::int = 1877
              and (v_resp->'answer'->>'lat')::float8 = 12.3456789 and (v_resp->'answer'->>'lng')::float8 = 98.7654321
              and (v_resp->'answer'->>'acceptance_radius_km')::float8 = 7.25
              and v_resp->'answer'->>'location_label_tr' = 'A32SECRET loc tr'
              and v_resp->'answer'->>'result_title_en' = 'A32SECRET title en'
              and case when v_resp2->'round'->'image'->>'kind' = 'ai'
                       then v_resp->'answer'->>'ai_model' = 'A32SECRET model'
                            and v_resp->'answer'->>'ai_generated_on' = '2024-01-01'
                            and jsonb_typeof(v_resp->'answer'->'source_url') = 'null'
                       else v_resp->'answer'->>'author' = 'A32SECRET author'
                            and jsonb_typeof(v_resp->'answer'->'ai_model') = 'null'
                  end
              and (t.kind is null or v_resp2->'round'->'image'->>'kind' = t.kind),
        'info', v_resp->>'answer'));

      if t.id = 'S5.R' then
        v_loc_x := v_score.location_score;
      elsif t.id = 'S5.R2' then
        v_loc_y := v_score.location_score;
      end if;

      raise exception using errcode = 'P0001', message = '__a32_done__';
    exception when others then
      if sqlerrm <> '__a32_done__' then
        v_checks := v_checks || jsonb_build_array(jsonb_build_object(
          'id', t.id, 'label', 'scenario aborted at ' || v_step, 'ok', false, 'info', sqlstate || ' ' || sqlerrm));
      end if;
    end;
  end loop;
  v_checks := v_checks || jsonb_build_array(jsonb_build_object(
    'id', 'S5.04', 'label', 'same guess, larger region scale -> more location points (D 300 > D 200)',
    'ok', v_loc_y > v_loc_x, 'info', format('D200: %s, D300: %s', v_loc_x, v_loc_y)));

  -- -------------------------------------------------------------------------
  -- S6 server time: grace, timeout, closed hints, empty "time is up" guess,
  --    abandoned round, untimed round never expires, timed-out last round.
  -- -------------------------------------------------------------------------
  -- S6a: 30 s round, guess 2 s after the deadline (inside the 3 s grace) is scored.
  begin
    v_step := 'S6a';
    perform set_config('request.jwt.claims', v_cl_a, true);
    set local role authenticated;
    v_resp := public.create_free_game(null, c_r, null, 30);
    v_game := (v_resp->>'game_id')::uuid;
    v_resp := public.start_round(v_game);
    v_round := (v_resp->'round'->>'round_id')::uuid;
    set local role none;

    v_checks := v_checks || jsonb_build_array(jsonb_build_object(
      'id', 'S6.01', 'label', '30 s round: deadline = server start + 30 s (response and row)',
      'ok', exists (select 1 from public.rounds r where r.id = v_round and r.started_at = now()
                    and r.deadline_at = now() + interval '30 seconds')
            and (v_resp->'round'->>'deadline_at')::timestamptz = now() + interval '30 seconds'
            and (v_resp->'round'->>'server_now')::timestamptz = now(),
      'info', v_resp->>'round'));

    update public.rounds set started_at = now() - interval '32 seconds', deadline_at = now() - interval '2 seconds'
    where id = v_round;

    perform set_config('request.jwt.claims', v_cl_a, true);
    set local role authenticated;
    v_resp := public.submit_guess(v_round, 1875, 12.3456789, 98.7654321);
    set local role none;
    v_checks := v_checks || jsonb_build_array(jsonb_build_object(
      'id', 'S6.02', 'label', 'guess 2 s after the deadline (grace 3 s) is scored normally',
      'ok', (v_resp->>'timed_out')::boolean = false and (v_resp->'score'->>'round_score')::int = 10000,
      'info', v_resp->>'score'));

    raise exception using errcode = 'P0001', message = '__a32_done__';
  exception when others then
    if sqlerrm <> '__a32_done__' then
      v_checks := v_checks || jsonb_build_array(jsonb_build_object(
        'id', 'S6a', 'label', 'scenario aborted at ' || v_step, 'ok', false, 'info', sqlstate || ' ' || sqlerrm));
    end if;
  end;

  -- S6b: 4 s after the deadline: hint closed, guess -> timed out, 0 points, answer shown.
  begin
    v_step := 'S6b';
    perform set_config('request.jwt.claims', v_cl_a, true);
    set local role authenticated;
    v_resp := public.create_free_game(null, c_r, null, 30);
    v_game := (v_resp->>'game_id')::uuid;
    v_resp := public.start_round(v_game);
    v_round := (v_resp->'round'->>'round_id')::uuid;
    set local role none;
    update public.rounds set started_at = now() - interval '34 seconds', deadline_at = now() - interval '4 seconds'
    where id = v_round;

    begin
      perform set_config('request.jwt.claims', v_cl_a, true);
      set local role authenticated;
      perform public.reveal_hint(v_round);
      v_err := 'no error';
    exception when others then
      v_err := sqlstate || ':' || sqlerrm;
    end;
    set local role none;
    v_checks := v_checks || jsonb_build_array(jsonb_build_object(
      'id', 'S6.03', 'label', 'hint after deadline + grace -> round_closed', 'ok', v_err = '55000:round_closed',
      'info', v_err));

    perform set_config('request.jwt.claims', v_cl_a, true);
    set local role authenticated;
    v_resp := public.submit_guess(v_round, 1875, 12.3456789, 98.7654321);
    set local role none;
    v_shapes := v_shapes || jsonb_build_array(jsonb_build_object(
      'id', 'S6b.shape', 'resp', v_resp, 'paths', to_jsonb(c_paths_submit)));
    v_checks := v_checks || jsonb_build_array(jsonb_build_object(
      'id', 'S6.04', 'label', 'late perfect guess -> timed out, values dropped, 0 points, answer shown',
      'ok', (v_resp->>'timed_out')::boolean
            and v_resp->'guess' = jsonb_build_object('year', null, 'lat', null, 'lng', null)
            and (v_resp->'score'->>'year_score')::int = 0 and (v_resp->'score'->>'location_score')::int = 0
            and (v_resp->'score'->>'round_score')::int = 0
            and jsonb_typeof(v_resp->'score'->'distance_km') = 'null'
            and (v_resp->'answer'->>'year_min')::int = 1873
            and (v_resp->'game'->>'total_score')::int = 0 and (v_resp->'game'->>'rounds_played')::int = 1,
      'info', v_resp::text));
    v_checks := v_checks || jsonb_build_array(jsonb_build_object(
      'id', 'S6.05', 'label', 'timed-out guess row: no year/location, 0 points',
      'ok', exists (select 1 from public.guesses gs where gs.round_id = v_round and gs.timed_out
                    and gs.guessed_year is null and gs.guessed_lat is null and gs.guessed_lng is null
                    and gs.distance_km is null and gs.round_score = 0),
      'info', ''));

    raise exception using errcode = 'P0001', message = '__a32_done__';
  exception when others then
    if sqlerrm <> '__a32_done__' then
      v_checks := v_checks || jsonb_build_array(jsonb_build_object(
        'id', 'S6b', 'label', 'scenario aborted at ' || v_step, 'ok', false, 'info', sqlstate || ' ' || sqlerrm));
    end if;
  end;

  -- S6c: empty guess = "time is up": rejected before the deadline, accepted after it.
  begin
    v_step := 'S6c';
    perform set_config('request.jwt.claims', v_cl_a, true);
    set local role authenticated;
    v_resp := public.create_free_game(null, c_r, null, 30);
    v_game := (v_resp->>'game_id')::uuid;
    v_resp := public.start_round(v_game);
    v_round := (v_resp->'round'->>'round_id')::uuid;
    set local role none;

    begin
      perform set_config('request.jwt.claims', v_cl_a, true);
      set local role authenticated;
      perform public.submit_guess(v_round, null, null, null);
      v_err := 'no error';
    exception when others then
      v_err := sqlstate || ':' || sqlerrm;
    end;
    set local role none;
    v_checks := v_checks || jsonb_build_array(jsonb_build_object(
      'id', 'S6.06', 'label', 'empty guess before the deadline -> guess_incomplete',
      'ok', v_err = '22023:guess_incomplete', 'info', v_err));

    update public.rounds set started_at = now() - interval '31 seconds', deadline_at = now() - interval '1 second'
    where id = v_round;
    perform set_config('request.jwt.claims', v_cl_a, true);
    set local role authenticated;
    v_resp := public.submit_guess(v_round, null, null, null);
    set local role none;
    v_checks := v_checks || jsonb_build_array(jsonb_build_object(
      'id', 'S6.07', 'label', 'empty guess after the deadline -> timed out, 0 points, answer shown',
      'ok', (v_resp->>'timed_out')::boolean and (v_resp->'score'->>'round_score')::int = 0
            and (v_resp->'answer'->>'year_max')::int = 1877,
      'info', v_resp::text));

    raise exception using errcode = 'P0001', message = '__a32_done__';
  exception when others then
    if sqlerrm <> '__a32_done__' then
      v_checks := v_checks || jsonb_build_array(jsonb_build_object(
        'id', 'S6c', 'label', 'scenario aborted at ' || v_step, 'ok', false, 'info', sqlstate || ' ' || sqlerrm));
    end if;
  end;

  -- S6d: abandoned timed round is closed by the next start_round.
  begin
    v_step := 'S6d';
    perform set_config('request.jwt.claims', v_cl_a, true);
    set local role authenticated;
    v_resp := public.create_free_game(null, c_r, null, 30);
    v_game := (v_resp->>'game_id')::uuid;
    v_resp := public.start_round(v_game);
    v_round := (v_resp->'round'->>'round_id')::uuid;
    set local role none;
    update public.rounds set started_at = now() - interval '94 seconds', deadline_at = now() - interval '64 seconds'
    where id = v_round;

    perform set_config('request.jwt.claims', v_cl_a, true);
    set local role authenticated;
    v_resp := public.start_round(v_game);
    set local role none;
    v_checks := v_checks || jsonb_build_array(jsonb_build_object(
      'id', 'S6.08', 'label', 'expired open round closed with 0 points; next call starts round 2',
      'ok', (v_resp->'round'->>'round_number')::int = 2 and (v_resp->'round'->>'resumed')::boolean = false
            and (v_resp->'game'->>'rounds_played')::int = 1 and (v_resp->'game'->>'total_score')::int = 0
            and exists (select 1 from public.guesses gs where gs.round_id = v_round and gs.timed_out
                        and gs.round_score = 0),
      'info', v_resp::text));

    raise exception using errcode = 'P0001', message = '__a32_done__';
  exception when others then
    if sqlerrm <> '__a32_done__' then
      v_checks := v_checks || jsonb_build_array(jsonb_build_object(
        'id', 'S6d', 'label', 'scenario aborted at ' || v_step, 'ok', false, 'info', sqlstate || ' ' || sqlerrm));
    end if;
  end;

  -- S6e: an untimed round never expires.
  begin
    v_step := 'S6e';
    perform set_config('request.jwt.claims', v_cl_a, true);
    set local role authenticated;
    v_resp := public.create_free_game(null, c_r);
    v_game := (v_resp->>'game_id')::uuid;
    v_resp := public.start_round(v_game);
    v_round := (v_resp->'round'->>'round_id')::uuid;
    set local role none;
    update public.rounds set started_at = now() - interval '2 days' where id = v_round;

    perform set_config('request.jwt.claims', v_cl_a, true);
    set local role authenticated;
    v_resp := public.start_round(v_game);
    v_resp2 := public.submit_guess(v_round, 1875, 12.3456789, 98.7654321);
    set local role none;
    v_checks := v_checks || jsonb_build_array(jsonb_build_object(
      'id', 'S6.09', 'label', 'untimed round 2 days old: still resumed and scored',
      'ok', (v_resp->'round'->>'round_id')::uuid = v_round and (v_resp->'round'->>'resumed')::boolean
            and (v_resp2->>'timed_out')::boolean = false and (v_resp2->'score'->>'round_score')::int = 10000,
      'info', v_resp2->>'score'));

    raise exception using errcode = 'P0001', message = '__a32_done__';
  exception when others then
    if sqlerrm <> '__a32_done__' then
      v_checks := v_checks || jsonb_build_array(jsonb_build_object(
        'id', 'S6e', 'label', 'scenario aborted at ' || v_step, 'ok', false, 'info', sqlstate || ' ' || sqlerrm));
    end if;
  end;

  -- S6f: the expired 5th round is closed by start_round and the game ends (round: null).
  begin
    v_step := 'S6f';
    perform set_config('request.jwt.claims', v_cl_a, true);
    set local role authenticated;
    v_resp := public.create_free_game(null, c_r, null, 30);
    v_game := (v_resp->>'game_id')::uuid;
    for v_i in 1..4 loop
      v_resp := public.start_round(v_game);
      perform public.submit_guess((v_resp->'round'->>'round_id')::uuid, 1875, 12.3456789, 98.7654321);
    end loop;
    v_resp := public.start_round(v_game);
    v_round := (v_resp->'round'->>'round_id')::uuid;
    set local role none;
    update public.rounds set started_at = now() - interval '40 seconds', deadline_at = now() - interval '10 seconds'
    where id = v_round;

    perform set_config('request.jwt.claims', v_cl_a, true);
    set local role authenticated;
    v_resp := public.start_round(v_game);
    set local role none;
    v_shapes := v_shapes || jsonb_build_array(jsonb_build_object(
      'id', 'S6f.shape', 'resp', v_resp, 'paths', to_jsonb(c_paths_game || array['round'])));
    v_checks := v_checks || jsonb_build_array(jsonb_build_object(
      'id', 'S6.10', 'label', 'expired round 5 closed by start_round: round null, game completed, 40000 points',
      'ok', jsonb_typeof(v_resp->'round') = 'null' and v_resp->'game'->>'status' = 'completed'
            and (v_resp->'game'->>'rounds_played')::int = 5 and (v_resp->'game'->>'total_score')::int = 40000
            and exists (select 1 from public.games g where g.id = v_game and g.status = 'completed'
                        and g.finished_at is not null and g.total_score = 40000)
            and (select count(*) from public.rounds r where r.game_id = v_game) = 5,
      'info', v_resp::text));

    raise exception using errcode = 'P0001', message = '__a32_done__';
  exception when others then
    if sqlerrm <> '__a32_done__' then
      v_checks := v_checks || jsonb_build_array(jsonb_build_object(
        'id', 'S6f', 'label', 'scenario aborted at ' || v_step, 'ok', false, 'info', sqlstate || ' ' || sqlerrm));
    end if;
  end;

  -- -------------------------------------------------------------------------
  -- S7 images unpublished during a game: not_enough_images, nothing changes.
  -- -------------------------------------------------------------------------
  begin
    v_step := 'S7 create/start';
    perform set_config('request.jwt.claims', v_cl_a, true);
    set local role authenticated;
    v_resp := public.create_free_game(array[c_e1], c_r2);
    v_game := (v_resp->>'game_id')::uuid;
    v_resp := public.start_round(v_game);
    v_round := (v_resp->'round'->>'round_id')::uuid;
    set local role none;
    select r.image_id into v_img from public.rounds r where r.id = v_round;

    v_step := 'S7 unpublish';
    update public.images set status = 'draft'
    where id::text like '31000000-0000-4000-8000-%' and region_id = c_r2 and era_id = c_e1 and id <> v_img;

    perform set_config('request.jwt.claims', v_cl_a, true);
    set local role authenticated;
    perform public.submit_guess(v_round, 1875, 12.3, 98.7);
    set local role none;

    begin
      perform set_config('request.jwt.claims', v_cl_a, true);
      set local role authenticated;
      perform public.start_round(v_game);
      v_err := 'no error';
    exception when others then
      v_err := sqlstate || ':' || sqlerrm;
    end;
    set local role none;
    v_checks := v_checks || jsonb_build_array(jsonb_build_object(
      'id', 'S7.01', 'label', 'no matching image left -> not_enough_images; no round added, game still running',
      'ok', v_err = '55000:not_enough_images'
            and (select count(*) from public.rounds r where r.game_id = v_game) = 1
            and exists (select 1 from public.games g where g.id = v_game and g.status = 'in_progress'),
      'info', v_err));

    perform set_config('request.jwt.claims', v_cl_a, true);
    set local role authenticated;
    v_resp := public.count_free_game_images(array[c_e1], c_r2);
    set local role none;
    begin
      perform set_config('request.jwt.claims', v_cl_a, true);
      set local role authenticated;
      perform public.create_free_game(array[c_e1], c_r2);
      v_err := 'no error';
    exception when others then
      v_err := sqlstate || ':' || sqlerrm;
    end;
    set local role none;
    v_checks := v_checks || jsonb_build_array(jsonb_build_object(
      'id', 'S7.02', 'label', 'count drops to 1 (not enough); create fails and does not abandon the running game',
      'ok', (v_resp->>'count')::int = 1 and (v_resp->>'enough')::boolean = false
            and v_err = '55000:not_enough_images'
            and exists (select 1 from public.games g where g.id = v_game and g.status = 'in_progress'),
      'info', v_resp::text || ' / ' || v_err));

    raise exception using errcode = 'P0001', message = '__a32_done__';
  exception when others then
    if sqlerrm <> '__a32_done__' then
      v_checks := v_checks || jsonb_build_array(jsonb_build_object(
        'id', 'S7', 'label', 'scenario aborted at ' || v_step, 'ok', false, 'info', sqlstate || ' ' || sqlerrm));
    end if;
  end;

  -- -------------------------------------------------------------------------
  -- S8 B attacks A's game: every attempt fails and changes nothing; the error
  --    does not echo ids.
  -- -------------------------------------------------------------------------
  begin
    v_step := 'S8';
    v_ok := true;
    v_err := '';
    for v_stmt in
      select unnest(array[
        format('select public.start_round(%L)', c_ga),
        format('select public.reveal_hint(%L)', c_ra1),
        format('select public.submit_guess(%L, 1875, 12.3456789, 98.7654321)', c_ra1),
        format('select public.submit_guess(%L, null, null, null)', c_ra1)
      ])
    loop
      begin
        perform set_config('request.jwt.claims', v_cl_b, true);
        set local role authenticated;
        execute v_stmt;
        v_ok := false;
        v_err := v_err || ' succeeded: ' || v_stmt;
      exception when others then
        if sqlstate <> 'P0002' or position(c_ga::text in sqlerrm) > 0 or position(c_ra1::text in sqlerrm) > 0 then
          v_ok := false;
          v_err := v_err || ' ' || sqlstate || ':' || sqlerrm;
        end if;
      end;
      set local role none;
    end loop;
    v_checks := v_checks || jsonb_build_array(jsonb_build_object(
      'id', 'S8.01', 'label', 'B''s calls on A''s game/round all fail with P0002 and no ids in the message',
      'ok', v_ok, 'info', v_err));
    v_checks := v_checks || jsonb_build_array(jsonb_build_object(
      'id', 'S8.02', 'label', 'A''s game unchanged: 1 round, 0 hints, no guess, still in progress',
      'ok', (select count(*) from public.rounds r where r.game_id = c_ga) = 1
            and (select r.hints_revealed from public.rounds r where r.id = c_ra1) = 0
            and not exists (select 1 from public.guesses gs where gs.round_id = c_ra1)
            and exists (select 1 from public.games g where g.id = c_ga and g.status = 'in_progress'),
      'info', ''));

    raise exception using errcode = 'P0001', message = '__a32_done__';
  exception when others then
    if sqlerrm <> '__a32_done__' then
      v_checks := v_checks || jsonb_build_array(jsonb_build_object(
        'id', 'S8', 'label', 'scenario aborted at ' || v_step, 'ok', false, 'info', sqlstate || ' ' || sqlerrm));
    end if;
  end;

  -- -------------------------------------------------------------------------
  -- S9 a guest (anonymous sign-in) plays a round; the game is theirs.
  -- -------------------------------------------------------------------------
  begin
    v_step := 'S9';
    perform set_config('request.jwt.claims', v_cl_g, true);
    set local role authenticated;
    v_resp := public.create_free_game(null, c_r);
    v_game := (v_resp->>'game_id')::uuid;
    v_resp := public.start_round(v_game);
    v_round := (v_resp->'round'->>'round_id')::uuid;
    v_resp2 := public.reveal_hint(v_round);
    v_resp := public.submit_guess(v_round, 1875, 12.3456789, 98.7654321);
    set local role none;
    v_checks := v_checks || jsonb_build_array(jsonb_build_object(
      'id', 'S9.01', 'label', 'guest plays: game owned by the guest, 1 hint, 9500 points',
      'ok', exists (select 1 from public.games g where g.id = v_game and g.user_id = c_g)
            and (v_resp->'score'->>'round_score')::int = 9500,
      'info', v_resp->>'score'));

    raise exception using errcode = 'P0001', message = '__a32_done__';
  exception when others then
    if sqlerrm <> '__a32_done__' then
      v_checks := v_checks || jsonb_build_array(jsonb_build_object(
        'id', 'S9', 'label', 'scenario aborted at ' || v_step, 'ok', false, 'info', sqlstate || ' ' || sqlerrm));
    end if;
  end;

  -- -------------------------------------------------------------------------
  -- S10 signatures: no RPC accepts a time, a score, a hint count or a scale
  --     from the client.
  -- -------------------------------------------------------------------------
  v_checks := v_checks || jsonb_build_array(jsonb_build_object(
    'id', 'S10.01', 'label', 'RPC signatures are exactly the documented ones (no client time/score/hints/scale)',
    'ok', (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
           where n.nspname = 'public'
             and p.proname in ('count_free_game_images', 'create_free_game', 'start_round',
                               'reveal_hint', 'submit_guess')) = 5
          and to_regprocedure('public.count_free_game_images(text[], text, text)') is not null
          and to_regprocedure('public.create_free_game(text[], text, text, integer)') is not null
          and to_regprocedure('public.start_round(uuid)') is not null
          and to_regprocedure('public.reveal_hint(uuid)') is not null
          and to_regprocedure('public.submit_guess(uuid, integer, double precision, double precision)') is not null,
    'info', ''));

  -- =========================================================================
  -- Part 3: response shapes and secret markers
  -- =========================================================================
  for c in select e from jsonb_array_elements(v_shapes) x(e)
  loop
    with recursive kp(path, val) as (
      select j.k, j.v from jsonb_each(c.e->'resp') j(k, v)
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
    select coalesce(array_agg(distinct kp.path order by kp.path), '{}') into v_actual from kp;
    select coalesce(array_agg(distinct x order by x), '{}') into v_paths
    from jsonb_array_elements_text(c.e->'paths') x;

    v_checks := v_checks || jsonb_build_array(jsonb_build_object(
      'id', c.e->>'id', 'label', 'response has exactly the allowed fields',
      'ok', v_actual = v_paths,
      'info', format('extra %s, missing %s',
                     (select array_agg(x) from unnest(v_actual) x where x <> all (v_paths)),
                     (select array_agg(x) from unnest(v_paths) x where x <> all (v_actual)))));
  end loop;

  for c in select e from jsonb_array_elements(v_leaks) x(e)
  loop
    select array_agg(m) into v_actual
    from jsonb_array_elements_text(c.e->'forbidden') m
    where position(m in (c.e->'resp')::text) > 0;
    v_checks := v_checks || jsonb_build_array(jsonb_build_object(
      'id', c.e->>'id', 'label', 'response contains no secret that is not yet allowed',
      'ok', v_actual is null, 'info', format('found %s', v_actual)));
  end loop;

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
      E'A3.2 game RPC tests: %s passed, %s failed, %s skipped. (Intentional error: everything is rolled back.)\n%s',
      v_passed, v_failed, v_skipped, v_report
    );
end;
$do$;

rollback;
