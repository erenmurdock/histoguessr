-- A2.2 RLS and integrity tests: real row-level security behaviour per role,
-- automatic profile creation and the cross-table rules (constraint triggers).
--
-- SAFE TO RUN: nothing is kept. Everything runs inside one transaction and the
-- script ALWAYS ends with an intentional error, which rolls back all fixture
-- and test rows (even if the editor would auto-commit). The error message IS
-- the report:
--   "A2.2 RLS tests: N passed, 0 failed, 0 skipped ..." -> all good
--   any line starting with FAIL                          -> a rule is missing/wrong
--   first line "UYARI: ..."                              -> a test could not run (SKIP);
--                                                           SKIPs are never counted as passed
--
-- Run in Supabase Dashboard -> SQL Editor after `supabase db push --remote`.
--
-- How a test runs (each in its own subtransaction, always rolled back):
--   1. SET CONSTRAINTS ALL DEFERRED
--   2. actor A/B/G: SET LOCAL ROLE authenticated + request.jwt.claims (sub, role,
--      is_anonymous); actor anon: SET LOCAL ROLE anon; actor postgres: unchanged
--   3. EXECUTE the statement, remember ROW_COUNT
--   4. SET CONSTRAINTS ALL IMMEDIATE -> pending deferred rule checks fire now
--   5. raise a sentinel error -> subtransaction rollback restores role, claims, data
-- Expected value: an SQLSTATE that must be raised, '00000' = must succeed,
-- 'rows:N' = must succeed and affect/return exactly N rows (counted by the
-- harness, no CASE/division tricks).
--   42501 insufficient_privilege (missing grant, or RLS WITH CHECK violation)
--   23514 check_violation (integrity triggers)
--
-- Secret tables (images, image_answers, image_hints, daily_*) have NO grant
-- for authenticated, so reading them must fail with 42501 - not return 0 rows.
--
-- Actors: A, B = regular users; G = guest (anonymous sign-in, is_anonymous = true);
-- anon = no session; postgres = SQL editor role (bypasses RLS, used for rule tests).
-- Tokens like {A} or {I1} in statements are replaced with quoted literals.
-- Fixture ids use prefix 52..64 (A2.2), dates 1900-03-01 (past) and 2999-03-01 (future).

begin;

do $do$
declare
  c_a uuid := '52000000-0000-4000-8000-00000000000a';
  c_b uuid := '52000000-0000-4000-8000-00000000000b';
  c_g uuid := '52000000-0000-4000-8000-00000000000c';
  c_new uuid := '52000000-0000-4000-8000-00000000000d';
  c_admin_path uuid := '52000000-0000-4000-8000-00000000000e';
  c_future date := date '2999-03-01';
  c_past date := date '1900-03-01';
  v_tokens jsonb;
  v_tok record;
  t record;
  v_stmt text;
  v_claims text;
  v_rows bigint;
  v_expected_rows bigint;
  v_report text := '';
  v_warning text := '';
  v_passed int := 0;
  v_failed int := 0;
  v_skipped int := 0;
  v_step text;
  v_profile_ok boolean;
begin
  -- -------------------------------------------------------------------------
  -- Fixtures (as postgres). Profiles are NOT inserted here: the
  -- on_auth_user_created trigger must create them.
  -- -------------------------------------------------------------------------
  v_step := 'auth users';
  begin
    insert into auth.users (id, aud, role, email)
    values
      (c_a, 'authenticated', 'authenticated', 'a2-2-user-a@example.invalid'),
      (c_b, 'authenticated', 'authenticated', 'a2-2-user-b@example.invalid'),
      (c_g, 'authenticated', 'authenticated', null);
  exception when others then
    raise exception 'Fixture error (%): cannot create test auth users: % (%)', v_step, sqlerrm, sqlstate;
  end;

  begin
    v_step := 'user_roles';
    insert into public.user_roles (user_id, role) values (c_a, 'admin');

    -- Images (real photos) I1..I11; ids 62000000-...-0000000000NN.
    --   I1..I6, I11 published + complete; I7 draft, answer + 2 hints;
    --   I8 draft, no answer; I9 draft, complete; I10 is created by a test.
    v_step := 'images';
    insert into public.images
      (id, kind, era_id, region_id, country_code, storage_key, width, height, internal_title)
    select ('62000000-0000-4000-8000-0000000000' || lpad(n::text, 2, '0'))::uuid, 'real',
           'early_twentieth', 'turkey', 'TR', md5('a22-test-img-' || n) || '.webp',
           1600, 1200, 'A2.2 test image ' || n
    from unnest(array[1, 2, 3, 4, 5, 6, 7, 8, 9, 11]) n;

    v_step := 'image_answers';
    insert into public.image_answers
      (image_id, kind, year_min, year_max, lat, lng, acceptance_radius_km,
       location_label_tr, location_label_en, result_title_tr, result_title_en,
       source_url, author, license)
    select ('62000000-0000-4000-8000-0000000000' || lpad(n::text, 2, '0'))::uuid, 'real',
           1920, 1925, 41.0, 29.0, 5, 'Test', 'Test', 'Test', 'Test',
           'https://example.org/' || n, 'Test Author', 'CC0'
    from unnest(array[1, 2, 3, 4, 5, 6, 7, 9, 11]) n;

    v_step := 'image_hints';
    insert into public.image_hints (image_id, position, title_tr, title_en, body_tr, body_en)
    select ('62000000-0000-4000-8000-0000000000' || lpad(n::text, 2, '0'))::uuid, p,
           'Ipucu', 'Hint', 'Metin', 'Text'
    from unnest(array[1, 2, 3, 4, 5, 6, 9, 11]) n
    cross join generate_series(1, 3) p;
    insert into public.image_hints (image_id, position, title_tr, title_en, body_tr, body_en)
    select '62000000-0000-4000-8000-000000000007', p, 'Ipucu', 'Hint', 'Metin', 'Text'
    from generate_series(1, 2) p;

    v_step := 'publish';
    update public.images set status = 'published'
    where id in (
      select ('62000000-0000-4000-8000-0000000000' || lpad(n::text, 2, '0'))::uuid
      from unnest(array[1, 2, 3, 4, 5, 6, 11]) n
    );

    -- Daily challenges: future F = I1..I5, past P = I2..I6 (I6 only in the past one).
    v_step := 'daily challenges';
    insert into public.daily_challenges (challenge_date) values (c_future), (c_past);
    insert into public.daily_challenge_images (challenge_date, position, image_id)
    select c_future, n, ('62000000-0000-4000-8000-0000000000' || lpad(n::text, 2, '0'))::uuid
    from generate_series(1, 5) n;
    insert into public.daily_challenge_images (challenge_date, position, image_id)
    select c_past, n - 1, ('62000000-0000-4000-8000-0000000000' || lpad(n::text, 2, '0'))::uuid
    from generate_series(2, 6) n;

    -- Games: A daily on F (G_AD), A free with era filter (G_AF), B free with era filter (G_BF).
    v_step := 'games';
    insert into public.games (id, user_id, mode, daily_date)
    values ('63000000-0000-4000-8000-000000000001', c_a, 'daily', c_future);
    insert into public.games (id, user_id, mode)
    values ('63000000-0000-4000-8000-000000000002', c_a, 'free'),
           ('63000000-0000-4000-8000-000000000003', c_b, 'free');
    insert into public.game_era_filters (game_id, era_id)
    values ('63000000-0000-4000-8000-000000000002', 'ancient'),
           ('63000000-0000-4000-8000-000000000003', 'medieval');

    -- Rounds: A has 3 (2 with a guess), B has 1 (with a guess).
    v_step := 'rounds';
    insert into public.rounds (id, game_id, round_number, image_id)
    values
      ('64000000-0000-4000-8000-000000000001', '63000000-0000-4000-8000-000000000001', 1,
       '62000000-0000-4000-8000-000000000001'),
      ('64000000-0000-4000-8000-000000000002', '63000000-0000-4000-8000-000000000002', 1,
       '62000000-0000-4000-8000-000000000002'),
      ('64000000-0000-4000-8000-000000000003', '63000000-0000-4000-8000-000000000002', 2,
       '62000000-0000-4000-8000-000000000003'),
      ('64000000-0000-4000-8000-000000000004', '63000000-0000-4000-8000-000000000003', 1,
       '62000000-0000-4000-8000-000000000001');

    v_step := 'guesses';
    insert into public.guesses
      (round_id, guessed_year, guessed_lat, guessed_lng, hints_used,
       year_score, location_score, distance_km)
    values
      ('64000000-0000-4000-8000-000000000001', 1950, 41.1, 29.1, 0, 4000, 3000, 12.5),
      ('64000000-0000-4000-8000-000000000002', 1930, 41.1, 29.1, 1, 4500, 3000, 12.5),
      ('64000000-0000-4000-8000-000000000004', 1900, 40.0, 30.0, 0, 3000, 2000, 140.0);

    -- Fire every deferred rule check for the fixtures now: they must be valid,
    -- otherwise every test below would fail on them.
    v_step := 'deferred checks of fixtures';
    set constraints all immediate;
  exception when others then
    raise exception 'Fixture error (%): % (%)', v_step, sqlerrm, sqlstate;
  end;

  v_tokens := jsonb_build_object(
    'A', c_a, 'B', c_b, 'G', c_g, 'N', c_new,
    'F', c_future, 'P', c_past, 'F2', date '2999-03-02',
    'I1', '62000000-0000-4000-8000-000000000001',
    'I2', '62000000-0000-4000-8000-000000000002',
    'I3', '62000000-0000-4000-8000-000000000003',
    'I5', '62000000-0000-4000-8000-000000000005',
    'I6', '62000000-0000-4000-8000-000000000006',
    'I7', '62000000-0000-4000-8000-000000000007',
    'I8', '62000000-0000-4000-8000-000000000008',
    'I9', '62000000-0000-4000-8000-000000000009',
    'I10', '62000000-0000-4000-8000-000000000010',
    'I11', '62000000-0000-4000-8000-000000000011',
    'G_AD', '63000000-0000-4000-8000-000000000001',
    'G_AF', '63000000-0000-4000-8000-000000000002',
    'G_BF', '63000000-0000-4000-8000-000000000003',
    'R_AD1', '64000000-0000-4000-8000-000000000001',
    'R_AF1', '64000000-0000-4000-8000-000000000002',
    'R_BF1', '64000000-0000-4000-8000-000000000004'
  );

  -- -------------------------------------------------------------------------
  -- Tests
  -- -------------------------------------------------------------------------
  for t in
    select * from (values
      -- Own data visible, other users' data invisible (RLS)
      (1, 'A sees exactly their own 2 games', 'A',
       $t$select id from public.games$t$, 'rows:2'),
      (2, 'A cannot see B''s game', 'A',
       $t$select id from public.games where id = {G_BF}$t$, 'rows:0'),
      (3, 'B sees exactly their own 1 game', 'B',
       $t$select id from public.games$t$, 'rows:1'),
      (4, 'A sees exactly the 3 rounds of their games', 'A',
       $t$select id from public.rounds$t$, 'rows:3'),
      (5, 'A cannot see B''s round', 'A',
       $t$select id from public.rounds where id = {R_BF1}$t$, 'rows:0'),
      (6, 'A sees exactly the 2 guesses of their games', 'A',
       $t$select round_id from public.guesses$t$, 'rows:2'),
      (7, 'A cannot see B''s guess', 'A',
       $t$select round_id from public.guesses where round_id = {R_BF1}$t$, 'rows:0'),
      (8, 'A sees exactly the 1 era filter of their games', 'A',
       $t$select game_id from public.game_era_filters$t$, 'rows:1'),
      (9, 'A cannot see B''s era filter', 'A',
       $t$select game_id from public.game_era_filters where game_id = {G_BF}$t$, 'rows:0'),
      (10, 'B sees exactly their own 1 guess', 'B',
       $t$select round_id from public.guesses$t$, 'rows:1'),
      (11, 'Guest without games sees no games', 'G',
       $t$select id from public.games$t$, 'rows:0'),

      -- Secret tables: no grant at all -> permission error (not 0 rows)
      (20, 'A cannot read images', 'A',
       $t$select id from public.images$t$, '42501'),
      (21, 'A cannot read image_answers', 'A',
       $t$select image_id from public.image_answers$t$, '42501'),
      (22, 'A cannot read image_hints', 'A',
       $t$select image_id from public.image_hints$t$, '42501'),
      (23, 'A cannot read daily_challenges', 'A',
       $t$select challenge_date from public.daily_challenges$t$, '42501'),
      (24, 'A cannot read daily_challenge_images', 'A',
       $t$select image_id from public.daily_challenge_images$t$, '42501'),
      (25, 'Guest cannot read image_answers', 'G',
       $t$select year_min from public.image_answers$t$, '42501'),
      (26, 'A cannot read a single answer column either', 'A',
       $t$select lat from public.image_answers where image_id = {I1}$t$, '42501'),

      -- Lookup tables
      (30, 'A reads the 6 eras', 'A',
       $t$select id from public.eras where id in ('ancient', 'medieval', 'early_modern',
          'nineteenth_century', 'early_twentieth', 'modern')$t$, 'rows:6'),
      (31, 'A reads the 7 regions', 'A',
       $t$select id from public.regions where id in ('turkey', 'europe', 'middle_east', 'asia',
          'africa', 'americas', 'oceania')$t$, 'rows:7'),
      (32, 'A cannot insert an era', 'A',
       $t$insert into public.eras (id, sort_order) values ('a22_era', 99)$t$, '42501'),
      (33, 'A cannot update a region', 'A',
       $t$update public.regions set is_active = false where id = 'europe'$t$, '42501'),
      (34, 'A cannot delete an era', 'A',
       $t$delete from public.eras where id = 'ancient'$t$, '42501'),

      -- user_roles
      (40, 'A sees their own admin role', 'A',
       $t$select role from public.user_roles$t$, 'rows:1'),
      (41, 'B cannot see A''s role', 'B',
       $t$select role from public.user_roles where user_id = {A}$t$, 'rows:0'),
      (42, 'B cannot grant themselves admin', 'B',
       $t$insert into public.user_roles (user_id, role) values ({B}, 'admin')$t$, '42501'),
      (43, 'A cannot delete their own role', 'A',
       $t$delete from public.user_roles where user_id = {A}$t$, '42501'),
      (44, 'A cannot update roles', 'A',
       $t$update public.user_roles set granted_by = {A} where user_id = {A}$t$, '42501'),

      -- profiles
      (50, 'A sees exactly their own profile', 'A',
       $t$select user_id from public.profiles$t$, 'rows:1'),
      (51, 'A cannot see B''s profile', 'A',
       $t$select user_id from public.profiles where user_id = {B}$t$, 'rows:0'),
      -- A11.0a: display_name is written only by public.set_profile
      (52, 'A cannot update their own display_name directly (A11.0a)', 'A',
       $t$update public.profiles set display_name = 'Ayse' where user_id = {A}$t$, '42501'),
      (53, 'A updates their own locale', 'A',
       $t$update public.profiles set locale = 'en' where user_id = {A}$t$, 'rows:1'),
      (54, 'A cannot update B''s display_name (A11.0a: 42501)', 'A',
       $t$update public.profiles set display_name = 'Hacked' where user_id = {B}$t$, '42501'),
      (55, 'A cannot change user_id', 'A',
       $t$update public.profiles set user_id = {B} where user_id = {A}$t$, '42501'),
      (56, 'A cannot change created_at', 'A',
       $t$update public.profiles set created_at = now() where user_id = {A}$t$, '42501'),
      (57, 'A cannot insert a profile', 'A',
       $t$insert into public.profiles (user_id) values ({N})$t$, '42501'),
      (58, 'A cannot delete their own profile', 'A',
       $t$delete from public.profiles where user_id = {A}$t$, '42501'),
      (59, 'Guest cannot set a display_name', 'G',
       $t$update public.profiles set display_name = 'Misafir' where user_id = {G}$t$, '42501'),
      (60, 'Guest updates their own locale', 'G',
       $t$update public.profiles set locale = 'en' where user_id = {G}$t$, 'rows:1'),

      -- Game data is written only by service_role
      (70, 'A cannot insert a game', 'A',
       $t$insert into public.games (user_id, mode) values ({A}, 'free')$t$, '42501'),
      (71, 'A cannot change their total_score', 'A',
       $t$update public.games set total_score = 50000 where id = {G_AF}$t$, '42501'),
      (72, 'A cannot delete their own game', 'A',
       $t$delete from public.games where id = {G_AF}$t$, '42501'),
      (73, 'A cannot insert a guess', 'A',
       $t$insert into public.guesses (round_id, guessed_year, guessed_lat, guessed_lng,
          hints_used, year_score, location_score, distance_km)
          values ('64000000-0000-4000-8000-000000000003', 1920, 41, 29, 0, 5000, 5000, 0)$t$,
       '42501'),
      (74, 'A cannot change hints_revealed', 'A',
       $t$update public.rounds set hints_revealed = 0 where game_id = {G_AF}$t$, '42501'),
      (75, 'A cannot insert an era filter', 'A',
       $t$insert into public.game_era_filters (game_id, era_id) values ({G_AF}, 'modern')$t$,
       '42501'),
      (76, 'A cannot delete their own guess', 'A',
       $t$delete from public.guesses where round_id = {R_AF1}$t$, '42501'),
      (77, 'A cannot insert a round', 'A',
       $t$insert into public.rounds (game_id, round_number, image_id)
          values ({G_AF}, 3, {I5})$t$, '42501'),

      -- Automatic profile creation
      (80, 'New auth user gets a profile (A11.0a: automatic name, locale tr)', 'postgres',
       $t$do $x$
          begin
            insert into auth.users (id, aud, role, email)
            values ({N}, 'authenticated', 'authenticated', 'a2-2-new-user@example.invalid');
            if not exists (select 1 from public.profiles
                           where user_id = {N} and display_name ~ '^Kâşif[0-9]{4}$' and locale = 'tr') then
              raise exception 'profile was not created for the new auth user';
            end if;
          end $x$$t$,
       '00000'),
      (81, 'Fixture users A, B and guest got profiles from the trigger', 'postgres',
       $t$do $x$
          begin
            if (select count(*) from public.profiles where user_id in ({A}, {B}, {G})) <> 3 then
              raise exception 'fixture users are missing profiles';
            end if;
          end $x$$t$,
       '00000'),
      (82, 'Deleting an auth user deletes the profile', 'postgres',
       $t$do $x$
          begin
            delete from auth.users where id = {B};
            if exists (select 1 from public.profiles where user_id = {B}) then
              raise exception 'profile survived the auth user';
            end if;
          end $x$$t$,
       '00000'),

      -- Rule 1: publish completeness
      (90, 'Publishing an image with only 2 hints is rejected', 'postgres',
       $t$update public.images set status = 'published' where id = {I7}$t$, '23514'),
      (91, 'Publishing an image without an answer is rejected', 'postgres',
       $t$update public.images set status = 'published' where id = {I8}$t$, '23514'),
      (92, 'Publishing a complete image is accepted', 'postgres',
       $t$update public.images set status = 'published' where id = {I9}$t$, '00000'),
      (93, 'Published image + answer + 3 hints in one transaction is accepted', 'postgres',
       $t$do $x$
          begin
            insert into public.images (id, kind, status, era_id, region_id, country_code,
              storage_key, width, height, internal_title)
            values ({I10}, 'real', 'published', 'modern', 'europe', 'FR',
              md5('a22-test-img-10') || '.webp', 800, 600, 'A2.2 test image 10');
            insert into public.image_answers (image_id, kind, year_min, year_max, lat, lng,
              acceptance_radius_km, location_label_tr, location_label_en, result_title_tr,
              result_title_en, source_url, author, license)
            values ({I10}, 'real', 1960, 1965, 48.8, 2.3, 5, 'T', 'T', 'T', 'T',
              'https://example.org/10', 'A', 'CC0');
            insert into public.image_hints (image_id, position, title_tr, title_en, body_tr, body_en)
            select {I10}, p, 'Ipucu', 'Hint', 'Metin', 'Text' from generate_series(1, 3) p;
          end $x$$t$,
       '00000'),
      (94, 'Published image without hints is rejected', 'postgres',
       $t$do $x$
          begin
            insert into public.images (id, kind, status, era_id, region_id, country_code,
              storage_key, width, height, internal_title)
            values ({I10}, 'real', 'published', 'modern', 'europe', 'FR',
              md5('a22-test-img-10') || '.webp', 800, 600, 'A2.2 test image 10');
            insert into public.image_answers (image_id, kind, year_min, year_max, lat, lng,
              acceptance_radius_km, location_label_tr, location_label_en, result_title_tr,
              result_title_en, source_url, author, license)
            values ({I10}, 'real', 1960, 1965, 48.8, 2.3, 5, 'T', 'T', 'T', 'T',
              'https://example.org/10', 'A', 'CC0');
          end $x$$t$,
       '23514'),
      (95, 'Deleting a hint of a published image is rejected', 'postgres',
       $t$delete from public.image_hints where image_id = {I1} and position = 3$t$, '23514'),
      (96, 'Deleting the answer of a published image is rejected', 'postgres',
       $t$delete from public.image_answers where image_id = {I1}$t$, '23514'),
      (97, 'Replacing a hint of a published image in one transaction is accepted', 'postgres',
       $t$do $x$
          begin
            delete from public.image_hints where image_id = {I1} and position = 3;
            insert into public.image_hints (image_id, position, title_tr, title_en, body_tr, body_en)
            values ({I1}, 3, 'Yeni', 'New', 'Metin', 'Text');
          end $x$$t$,
       '00000'),
      (98, 'Deleting an unused published image (children cascade) is accepted', 'postgres',
       $t$delete from public.images where id = {I11}$t$, '00000'),
      (99, 'Updating another column of a published image is accepted', 'postgres',
       $t$update public.images set width = 1700 where id = {I1}$t$, '00000'),
      (100, 'Deleting a hint of a draft image is accepted', 'postgres',
       $t$delete from public.image_hints where image_id = {I7} and position = 2$t$, '00000'),

      -- Rule 2: daily challenges use only published images
      (110, 'Putting a draft image into a daily challenge is rejected', 'postgres',
       $t$do $x$
          begin
            delete from public.daily_challenge_images where challenge_date = {F} and position = 5;
            insert into public.daily_challenge_images (challenge_date, position, image_id)
            values ({F}, 5, {I7});
          end $x$$t$,
       '23514'),
      (111, 'Putting a published image into a daily challenge is accepted', 'postgres',
       $t$do $x$
          begin
            delete from public.daily_challenge_images where challenge_date = {F} and position = 5;
            insert into public.daily_challenge_images (challenge_date, position, image_id)
            values ({F}, 5, {I11});
          end $x$$t$,
       '00000'),
      (112, 'Switching a daily slot to a draft image is rejected', 'postgres',
       $t$update public.daily_challenge_images set image_id = {I7}
          where challenge_date = {F} and position = 5$t$,
       '23514'),

      -- Rule 3: exactly five images
      (120, 'Daily challenge with 4 images is rejected', 'postgres',
       $t$do $x$
          begin
            insert into public.daily_challenges (challenge_date) values ({F2});
            insert into public.daily_challenge_images (challenge_date, position, image_id)
            select {F2}, n, ('62000000-0000-4000-8000-00000000000' || n)::uuid
            from generate_series(1, 4) n;
          end $x$$t$,
       '23514'),
      (121, 'Daily challenge with 5 published images is accepted', 'postgres',
       $t$do $x$
          begin
            insert into public.daily_challenges (challenge_date) values ({F2});
            insert into public.daily_challenge_images (challenge_date, position, image_id)
            select {F2}, n, ('62000000-0000-4000-8000-00000000000' || n)::uuid
            from generate_series(1, 5) n;
          end $x$$t$,
       '00000'),
      (122, 'Daily challenge without images is rejected', 'postgres',
       $t$insert into public.daily_challenges (challenge_date) values ({F2})$t$, '23514'),
      (123, 'Removing an image from an existing daily challenge is rejected', 'postgres',
       $t$delete from public.daily_challenge_images where challenge_date = {F} and position = 5$t$,
       '23514'),
      (124, 'Deleting a whole daily challenge without games is accepted', 'postgres',
       $t$delete from public.daily_challenges where challenge_date = {P}$t$, '00000'),
      (125, 'Moving an image to another date (leaving 4 behind) is rejected', 'postgres',
       $t$do $x$
          begin
            delete from public.daily_challenge_images where challenge_date = {P} and position = 1;
            update public.daily_challenge_images set challenge_date = {P}
            where challenge_date = {F} and position = 1;
          end $x$$t$,
       '23514'),

      -- Rule 4: images of today's/upcoming daily challenges stay published
      (130, 'Unpublishing an image of an upcoming daily challenge is rejected', 'postgres',
       $t$update public.images set status = 'draft' where id = {I1}$t$, '23514'),
      (131, 'Unpublishing an image used only by a past daily challenge is accepted', 'postgres',
       $t$update public.images set status = 'draft' where id = {I6}$t$, '00000'),
      (132, 'Unpublish and republish in one transaction is accepted', 'postgres',
       $t$do $x$
          begin
            update public.images set status = 'review' where id = {I1};
            update public.images set status = 'published' where id = {I1};
          end $x$$t$,
       '00000'),

      -- Rule 5: era filters only for free games
      (140, 'Era filter on a daily game is rejected', 'postgres',
       $t$insert into public.game_era_filters (game_id, era_id) values ({G_AD}, 'ancient')$t$,
       '23514'),
      (141, 'Era filter on a free game is accepted', 'postgres',
       $t$insert into public.game_era_filters (game_id, era_id) values ({G_AF}, 'medieval')$t$,
       '00000'),
      (142, 'Turning a free game with era filters into a daily game is rejected', 'postgres',
       $t$update public.games set mode = 'daily', daily_date = {P} where id = {G_AF}$t$,
       '23514'),
      (143, 'Turning a free game without era filters into a daily game is accepted', 'postgres',
       $t$do $x$
          begin
            delete from public.game_era_filters where game_id = {G_AF};
            update public.games set mode = 'daily', daily_date = {P} where id = {G_AF};
          end $x$$t$,
       '00000'),
      (144, 'Moving an era filter onto a daily game is rejected', 'postgres',
       $t$update public.game_era_filters set game_id = {G_AD} where game_id = {G_AF}$t$,
       '23514')
    ) v(n, label, actor, stmt, expected)

    -- anon (no session) cannot read ANY table in public
    union all
    select 200 + row_number() over (order by c.relname)::int,
           format('anon cannot read %s', c.relname),
           'anon',
           format('select 1 from public.%I', c.relname),
           '42501'
    from pg_class c
    join pg_namespace ns on ns.oid = c.relnamespace
    where ns.nspname = 'public' and c.relkind in ('r', 'p', 'v', 'm')

    order by 1
  loop
    -- Replace {TOKEN} placeholders with quoted literals.
    v_stmt := t.stmt;
    for v_tok in select key, value from jsonb_each_text(v_tokens) loop
      v_stmt := replace(v_stmt, '{' || v_tok.key || '}', quote_literal(v_tok.value));
    end loop;

    v_claims := case t.actor
      when 'A' then json_build_object('sub', c_a, 'role', 'authenticated', 'is_anonymous', false)::text
      when 'B' then json_build_object('sub', c_b, 'role', 'authenticated', 'is_anonymous', false)::text
      when 'G' then json_build_object('sub', c_g, 'role', 'authenticated', 'is_anonymous', true)::text
      when 'anon' then json_build_object('role', 'anon')::text
      else null
    end;

    v_rows := null;
    begin
      set constraints all deferred;
      if t.actor in ('A', 'B', 'G') then
        perform set_config('request.jwt.claims', v_claims, true);
        set local role authenticated;
      elsif t.actor = 'anon' then
        perform set_config('request.jwt.claims', v_claims, true);
        set local role anon;
      end if;

      execute v_stmt;
      get diagnostics v_rows = row_count;

      -- Fire pending deferred rule checks inside this subtransaction.
      set constraints all immediate;

      -- Statement succeeded: undo it via a sentinel error.
      raise exception using errcode = 'P0001', message = '__a22_no_error__';
    exception when others then
      if sqlerrm = '__a22_no_error__' then
        if t.expected = '00000' then
          v_passed := v_passed + 1;
          v_report := v_report || format(E'PASS %s %s\n', t.n, t.label);
        elsif t.expected like 'rows:%' then
          v_expected_rows := substr(t.expected, 6)::bigint;
          if v_rows = v_expected_rows then
            v_passed := v_passed + 1;
            v_report := v_report || format(E'PASS %s %s (%s rows)\n', t.n, t.label, v_rows);
          else
            v_failed := v_failed + 1;
            v_report := v_report || format(E'FAIL %s %s: expected %s rows, got %s\n',
                                           t.n, t.label, v_expected_rows, v_rows);
          end if;
        else
          v_failed := v_failed + 1;
          v_report := v_report || format(E'FAIL %s %s: expected %s, statement succeeded (%s rows)\n',
                                         t.n, t.label, t.expected, v_rows);
        end if;
      elsif sqlstate = t.expected then
        v_passed := v_passed + 1;
        v_report := v_report || format(E'PASS %s %s\n', t.n, t.label);
      else
        v_failed := v_failed + 1;
        v_report := v_report || format(E'FAIL %s %s: expected %s, got %s (%s)\n',
                                       t.n, t.label, t.expected, sqlstate, sqlerrm);
      end if;
    end;
  end loop;

  -- -------------------------------------------------------------------------
  -- 300: real sign-up path. GoTrue inserts into auth.users as
  -- supabase_auth_admin, which has no USAGE on schema private and no rights on
  -- public.profiles. The trigger must still create the profile.
  -- If the editor role cannot switch to supabase_auth_admin this is a SKIP
  -- (never counted as passed) and the report starts with a warning.
  -- -------------------------------------------------------------------------
  v_profile_ok := null;
  begin
    begin
      set local role supabase_auth_admin;
    exception when others then
      v_skipped := v_skipped + 1;
      v_warning := format(
        E'UYARI: gerçek kayıt yolu test edilemedi (supabase_auth_admin rolüne geçilemedi: %s)\n',
        sqlerrm
      );
      v_report := v_report || format(
        E'SKIP 300 New user inserted as supabase_auth_admin gets a profile: cannot switch role (%s)\n',
        sqlerrm
      );
      raise exception using errcode = 'P0001', message = '__a22_skip__';
    end;

    insert into auth.users (id, aud, role, email)
    values (c_admin_path, 'authenticated', 'authenticated', 'a2-2-auth-admin-path@example.invalid');

    -- Back to the session user (postgres) to inspect profiles.
    set local role none;
    v_profile_ok := exists (
      select 1 from public.profiles
      where user_id = c_admin_path and display_name ~ '^Kâşif[0-9]{4}$' and locale = 'tr'
    );
    raise exception using errcode = 'P0001', message = '__a22_no_error__';
  exception when others then
    if sqlerrm = '__a22_skip__' then
      null;  -- already reported
    elsif sqlerrm = '__a22_no_error__' and v_profile_ok then
      v_passed := v_passed + 1;
      v_report := v_report
        || E'PASS 300 New user inserted as supabase_auth_admin gets a profile\n';
    elsif sqlerrm = '__a22_no_error__' then
      v_failed := v_failed + 1;
      v_report := v_report
        || E'FAIL 300 New user inserted as supabase_auth_admin got no profile\n';
    else
      v_failed := v_failed + 1;
      v_report := v_report || format(
        E'FAIL 300 Insert as supabase_auth_admin failed: %s (%s)\n', sqlerrm, sqlstate);
    end if;
  end;

  raise notice '%', v_warning || v_report;

  -- Always abort: rolls back fixtures and tests; the message is the report.
  raise exception using
    errcode = 'P0001',
    message = format(
      E'%sA2.2 RLS tests: %s passed, %s failed, %s skipped. (Intentional error: everything is rolled back.)\n%s',
      v_warning, v_passed, v_failed, v_skipped, v_report
    );
end;
$do$;

rollback;
