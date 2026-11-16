-- A2.1 constraint tests (negative + a few positive checks).
--
-- SAFE TO RUN: nothing is kept. Everything runs inside one transaction and the
-- script ALWAYS ends with an intentional error, which rolls back all fixture
-- and test rows (even if the editor would auto-commit). The error message IS
-- the report:
--   "A2.1 constraint tests: N passed, 0 failed ..." -> all good
--   any line starting with FAIL                    -> a constraint is missing/wrong
--
-- Run in Supabase Dashboard -> SQL Editor after `supabase db push`.
-- Fixtures use fixed ids (prefix 10000000-, 20000000-, ...) and dates in 1900.
-- A temporary auth user is created; if that is not permitted, the oldest
-- existing auth user is used instead (still rolled back, nothing changes).

begin;

do $do$
declare
  v_user uuid := '50000000-0000-4000-8000-000000000001';
  t record;
  v_report text := '';
  v_passed int := 0;
  v_failed int := 0;
begin
  -- -------------------------------------------------------------------------
  -- Fixtures
  -- -------------------------------------------------------------------------
  begin
    insert into auth.users (id, aud, role, email)
    values (v_user, 'authenticated', 'authenticated', 'a2-1-constraint-test@example.invalid');
  exception when others then
    select id into v_user from auth.users order by created_at limit 1;
    if v_user is null then
      raise exception 'No auth user available and cannot create one: %', sqlerrm;
    end if;
  end;
  perform set_config('a21.user_id', v_user::text, true);

  insert into public.profiles (user_id) values (v_user) on conflict (user_id) do nothing;
  insert into public.user_roles (user_id, role) values (v_user, 'admin') on conflict do nothing;

  -- Real images I1..I6 (draft) and AI images A1, A2 (draft)
  insert into public.images
    (id, kind, era_id, region_id, country_code, storage_key, width, height, internal_title)
  select ('10000000-0000-4000-8000-00000000000' || n)::uuid, 'real', 'early_twentieth',
         'turkey', 'TR', md5('a21-test-real-' || n) || '.webp', 1600, 1200,
         'A2.1 test real ' || n
  from generate_series(1, 6) n;

  insert into public.images
    (id, kind, era_id, region_id, country_code, storage_key, width, height, internal_title)
  select ('20000000-0000-4000-8000-00000000000' || n)::uuid, 'ai', 'ancient',
         'europe', 'IT', md5('a21-test-ai-' || n) || '.webp', 1600, 1200,
         'A2.1 test ai ' || n
  from generate_series(1, 2) n;

  update public.images set status = 'published'
  where id = '10000000-0000-4000-8000-000000000001';

  -- Answers: I1 and I4 (real), A1 (ai)
  insert into public.image_answers
    (image_id, kind, year_min, year_max, lat, lng, acceptance_radius_km,
     location_label_tr, location_label_en, result_title_tr, result_title_en,
     source_url, author, license)
  values
    ('10000000-0000-4000-8000-000000000001', 'real', 1920, 1925, 41.0, 29.0, 5,
     'Test', 'Test', 'Test', 'Test', 'https://example.org/1', 'Test Author', 'CC0'),
    ('10000000-0000-4000-8000-000000000004', 'real', 1930, 1935, 39.9, 32.8, 5,
     'Test', 'Test', 'Test', 'Test', 'https://example.org/4', 'Test Author', 'CC0');

  insert into public.image_answers
    (image_id, kind, year_min, year_max, lat, lng, acceptance_radius_km,
     location_label_tr, location_label_en, result_title_tr, result_title_en,
     ai_model, ai_prompt, ai_generated_on)
  values
    ('20000000-0000-4000-8000-000000000001', 'ai', -100, -50, 41.9, 12.5, 10,
     'Test', 'Test', 'Test', 'Test', 'test-model', 'test prompt', date '2026-11-01');

  -- Hints 1..3 for I1
  insert into public.image_hints (image_id, position, title_tr, title_en, body_tr, body_en)
  select '10000000-0000-4000-8000-000000000001', p, 'Ipucu', 'Hint', 'Metin', 'Text'
  from generate_series(1, 3) p;

  -- Daily challenges: D (1900-01-01) with I1..I5, D2 (1900-01-02) with I1
  insert into public.daily_challenges (challenge_date)
  values (date '1900-01-01'), (date '1900-01-02');
  insert into public.daily_challenge_images (challenge_date, position, image_id)
  select date '1900-01-01', n, ('10000000-0000-4000-8000-00000000000' || n)::uuid
  from generate_series(1, 5) n;
  insert into public.daily_challenge_images (challenge_date, position, image_id)
  values (date '1900-01-02', 1, '10000000-0000-4000-8000-000000000001');

  -- Games: G1 daily on D, G2 free with era filter 'ancient'
  insert into public.games (id, user_id, mode, daily_date)
  values ('30000000-0000-4000-8000-000000000001', v_user, 'daily', date '1900-01-01');
  insert into public.games (id, user_id, mode)
  values ('30000000-0000-4000-8000-000000000002', v_user, 'free');
  insert into public.game_era_filters (game_id, era_id)
  values ('30000000-0000-4000-8000-000000000002', 'ancient');

  -- Rounds: R1 (G1, round 1, I1) with a guess; R2 (G2, round 1, I1) without
  insert into public.rounds (id, game_id, round_number, image_id, hints_revealed)
  values
    ('40000000-0000-4000-8000-000000000001', '30000000-0000-4000-8000-000000000001', 1,
     '10000000-0000-4000-8000-000000000001', 1),
    ('40000000-0000-4000-8000-000000000002', '30000000-0000-4000-8000-000000000002', 1,
     '10000000-0000-4000-8000-000000000001', 0);

  insert into public.guesses
    (round_id, guessed_year, guessed_lat, guessed_lng, hints_used,
     year_score, location_score, distance_km)
  values
    ('40000000-0000-4000-8000-000000000001', 1950, 41.1, 29.1, 1, 4000, 3000, 12.5);

  -- -------------------------------------------------------------------------
  -- Tests: expected = SQLSTATE that must be raised, or '00000' = must succeed.
  -- 23514 check_violation, 23505 unique_violation, 23503 foreign_key_violation,
  -- 22P02 invalid_text_representation (bad enum value).
  -- Every statement is rolled back right after it runs (subtransaction).
  -- -------------------------------------------------------------------------
  for t in
    select * from (values
      -- images
      (1, 'AI image cannot be published with only 2 of 3 checks',
       $t$update public.images set status = 'published', ai_check_clothing = true,
          ai_check_architecture = true where id = '20000000-0000-4000-8000-000000000001'$t$,
       '23514'),
      (2, 'AI image can be published when all 3 checks are ticked',
       $t$update public.images set status = 'published', ai_check_clothing = true,
          ai_check_architecture = true, ai_check_objects_text = true
          where id = '20000000-0000-4000-8000-000000000001'$t$,
       '00000'),
      (3, 'Real photo cannot carry AI check flags',
       $t$update public.images set ai_check_clothing = true
          where id = '10000000-0000-4000-8000-000000000001'$t$,
       '23514'),
      (4, 'storage_key with a readable name (place/date) is rejected',
       $t$insert into public.images (kind, era_id, region_id, country_code, storage_key,
          width, height, internal_title)
          values ('real', 'modern', 'turkey', 'TR', 'istanbul_1923.jpg', 10, 10, 'x')$t$,
       '23514'),
      (5, 'storage_key must be unique',
       $t$insert into public.images (kind, era_id, region_id, country_code, storage_key,
          width, height, internal_title)
          values ('real', 'modern', 'turkey', 'TR', md5('a21-test-real-1') || '.webp', 10, 10, 'x')$t$,
       '23505'),
      (6, 'country_code must be upper-case ISO alpha-2',
       $t$insert into public.images (kind, era_id, region_id, country_code, storage_key,
          width, height, internal_title)
          values ('real', 'modern', 'turkey', 'tr', md5('a21-x6') || '.webp', 10, 10, 'x')$t$,
       '23514'),
      (7, 'Unknown era is rejected',
       $t$insert into public.images (kind, era_id, region_id, country_code, storage_key,
          width, height, internal_title)
          values ('real', 'stone_age', 'turkey', 'TR', md5('a21-x7') || '.webp', 10, 10, 'x')$t$,
       '23503'),
      (8, 'Image width must be positive',
       $t$insert into public.images (kind, era_id, region_id, country_code, storage_key,
          width, height, internal_title)
          values ('real', 'modern', 'turkey', 'TR', md5('a21-x8') || '.webp', 0, 10, 'x')$t$,
       '23514'),

      -- image_answers
      (10, 'Real photo answer requires source, author and license',
       $t$insert into public.image_answers (image_id, kind, year_min, year_max, lat, lng,
          acceptance_radius_km, location_label_tr, location_label_en, result_title_tr,
          result_title_en, source_url, author)
          values ('10000000-0000-4000-8000-000000000002', 'real', 1920, 1925, 41, 29, 5,
          'T', 'T', 'T', 'T', 'https://example.org/2', 'A')$t$,
       '23514'),
      (11, 'Real photo answer cannot carry AI metadata',
       $t$insert into public.image_answers (image_id, kind, year_min, year_max, lat, lng,
          acceptance_radius_km, location_label_tr, location_label_en, result_title_tr,
          result_title_en, source_url, author, license, ai_model)
          values ('10000000-0000-4000-8000-000000000002', 'real', 1920, 1925, 41, 29, 5,
          'T', 'T', 'T', 'T', 'https://example.org/2', 'A', 'CC0', 'model')$t$,
       '23514'),
      (12, 'AI answer requires model, prompt and generation date',
       $t$insert into public.image_answers (image_id, kind, year_min, year_max, lat, lng,
          acceptance_radius_km, location_label_tr, location_label_en, result_title_tr,
          result_title_en, ai_model, ai_prompt)
          values ('20000000-0000-4000-8000-000000000002', 'ai', 1920, 1925, 41, 29, 5,
          'T', 'T', 'T', 'T', 'model', 'prompt')$t$,
       '23514'),
      (13, 'Answer kind must match the image kind',
       $t$insert into public.image_answers (image_id, kind, year_min, year_max, lat, lng,
          acceptance_radius_km, location_label_tr, location_label_en, result_title_tr,
          result_title_en, ai_model, ai_prompt, ai_generated_on)
          values ('10000000-0000-4000-8000-000000000002', 'ai', 1920, 1925, 41, 29, 5,
          'T', 'T', 'T', 'T', 'model', 'prompt', date '2026-11-01')$t$,
       '23503'),
      (14, 'year_min must not exceed year_max',
       $t$insert into public.image_answers (image_id, kind, year_min, year_max, lat, lng,
          acceptance_radius_km, location_label_tr, location_label_en, result_title_tr,
          result_title_en, source_url, author, license)
          values ('10000000-0000-4000-8000-000000000002', 'real', 1930, 1920, 41, 29, 5,
          'T', 'T', 'T', 'T', 'https://example.org/2', 'A', 'CC0')$t$,
       '23514'),
      (15, 'Year below -9999 is rejected',
       $t$insert into public.image_answers (image_id, kind, year_min, year_max, lat, lng,
          acceptance_radius_km, location_label_tr, location_label_en, result_title_tr,
          result_title_en, source_url, author, license)
          values ('10000000-0000-4000-8000-000000000002', 'real', -10000, 1920, 41, 29, 5,
          'T', 'T', 'T', 'T', 'https://example.org/2', 'A', 'CC0')$t$,
       '23514'),
      (16, 'Latitude 91 is rejected',
       $t$insert into public.image_answers (image_id, kind, year_min, year_max, lat, lng,
          acceptance_radius_km, location_label_tr, location_label_en, result_title_tr,
          result_title_en, source_url, author, license)
          values ('10000000-0000-4000-8000-000000000002', 'real', 1920, 1925, 91, 29, 5,
          'T', 'T', 'T', 'T', 'https://example.org/2', 'A', 'CC0')$t$,
       '23514'),
      (17, 'Longitude -181 is rejected',
       $t$insert into public.image_answers (image_id, kind, year_min, year_max, lat, lng,
          acceptance_radius_km, location_label_tr, location_label_en, result_title_tr,
          result_title_en, source_url, author, license)
          values ('10000000-0000-4000-8000-000000000002', 'real', 1920, 1925, 41, -181, 5,
          'T', 'T', 'T', 'T', 'https://example.org/2', 'A', 'CC0')$t$,
       '23514'),
      (18, 'Acceptance radius 0 is rejected',
       $t$insert into public.image_answers (image_id, kind, year_min, year_max, lat, lng,
          acceptance_radius_km, location_label_tr, location_label_en, result_title_tr,
          result_title_en, source_url, author, license)
          values ('10000000-0000-4000-8000-000000000002', 'real', 1920, 1925, 41, 29, 0,
          'T', 'T', 'T', 'T', 'https://example.org/2', 'A', 'CC0')$t$,
       '23514'),
      (19, 'Blank English location label is rejected',
       $t$insert into public.image_answers (image_id, kind, year_min, year_max, lat, lng,
          acceptance_radius_km, location_label_tr, location_label_en, result_title_tr,
          result_title_en, source_url, author, license)
          values ('10000000-0000-4000-8000-000000000002', 'real', 1920, 1925, 41, 29, 5,
          'T', '   ', 'T', 'T', 'https://example.org/2', 'A', 'CC0')$t$,
       '23514'),
      (20, 'Valid real photo answer is accepted',
       $t$insert into public.image_answers (image_id, kind, year_min, year_max, lat, lng,
          acceptance_radius_km, location_label_tr, location_label_en, result_title_tr,
          result_title_en, source_url, author, license)
          values ('10000000-0000-4000-8000-000000000002', 'real', -499, -450, 41, 29, 5,
          'T', 'T', 'T', 'T', 'https://example.org/2', 'A', 'CC0')$t$,
       '00000'),
      (21, 'Switching a real image to AI is blocked while its answer lacks AI metadata',
       $t$update public.images set kind = 'ai' where id = '10000000-0000-4000-8000-000000000004'$t$,
       '23514'),

      -- image_hints
      (30, 'Hint position 4 is rejected',
       $t$insert into public.image_hints (image_id, position, title_tr, title_en, body_tr, body_en)
          values ('10000000-0000-4000-8000-000000000001', 4, 'T', 'T', 'B', 'B')$t$,
       '23514'),
      (31, 'Duplicate hint position is rejected',
       $t$insert into public.image_hints (image_id, position, title_tr, title_en, body_tr, body_en)
          values ('10000000-0000-4000-8000-000000000001', 1, 'T', 'T', 'B', 'B')$t$,
       '23505'),
      (32, 'Hint requires an answer row',
       $t$insert into public.image_hints (image_id, position, title_tr, title_en, body_tr, body_en)
          values ('10000000-0000-4000-8000-000000000003', 1, 'T', 'T', 'B', 'B')$t$,
       '23503'),

      -- daily challenges
      (40, 'Same image twice on the same day is rejected',
       $t$insert into public.daily_challenge_images (challenge_date, position, image_id)
          values (date '1900-01-02', 2, '10000000-0000-4000-8000-000000000001')$t$,
       '23505'),
      (41, 'Daily position 6 is rejected',
       $t$insert into public.daily_challenge_images (challenge_date, position, image_id)
          values (date '1900-01-02', 6, '10000000-0000-4000-8000-000000000002')$t$,
       '23514'),
      (42, 'Daily challenge with games cannot be deleted',
       $t$delete from public.daily_challenges where challenge_date = date '1900-01-01'$t$,
       '23503'),

      -- games
      (50, 'Daily game without a date is rejected',
       $t$insert into public.games (user_id, mode)
          values (current_setting('a21.user_id')::uuid, 'daily')$t$,
       '23514'),
      (51, 'Free game with a daily date is rejected',
       $t$insert into public.games (user_id, mode, daily_date)
          values (current_setting('a21.user_id')::uuid, 'free', date '1900-01-02')$t$,
       '23514'),
      (52, 'Daily game with a region filter is rejected',
       $t$insert into public.games (user_id, mode, daily_date, filter_region_id)
          values (current_setting('a21.user_id')::uuid, 'daily', date '1900-01-02', 'europe')$t$,
       '23514'),
      (53, 'Second daily game for the same user and day is rejected',
       $t$insert into public.games (user_id, mode, daily_date)
          values (current_setting('a21.user_id')::uuid, 'daily', date '1900-01-01')$t$,
       '23505'),
      (54, 'Daily game for a date without a challenge is rejected',
       $t$insert into public.games (user_id, mode, daily_date)
          values (current_setting('a21.user_id')::uuid, 'daily', date '1900-02-01')$t$,
       '23503'),
      (55, 'Round time limit of 5 seconds is rejected',
       $t$insert into public.games (user_id, mode, round_time_limit_seconds)
          values (current_setting('a21.user_id')::uuid, 'free', 5)$t$,
       '23514'),
      (56, 'Completed game without finished_at is rejected',
       $t$insert into public.games (user_id, mode, status)
          values (current_setting('a21.user_id')::uuid, 'free', 'completed')$t$,
       '23514'),
      (57, 'Total score above 50000 is rejected',
       $t$insert into public.games (user_id, mode, total_score)
          values (current_setting('a21.user_id')::uuid, 'free', 50001)$t$,
       '23514'),
      (58, 'Valid free game with filters is accepted',
       $t$insert into public.games (user_id, mode, filter_region_id, filter_kind, round_time_limit_seconds)
          values (current_setting('a21.user_id')::uuid, 'free', 'europe', 'real', 60)$t$,
       '00000'),
      (59, 'Deleting a free game is allowed (children cascade)',
       $t$delete from public.games where id = '30000000-0000-4000-8000-000000000002'$t$,
       '00000'),

      -- game_era_filters
      (60, 'Duplicate era filter is rejected',
       $t$insert into public.game_era_filters (game_id, era_id)
          values ('30000000-0000-4000-8000-000000000002', 'ancient')$t$,
       '23505'),
      (61, 'Unknown era filter is rejected',
       $t$insert into public.game_era_filters (game_id, era_id)
          values ('30000000-0000-4000-8000-000000000002', 'stone_age')$t$,
       '23503'),

      -- rounds
      (70, 'Same image twice in a game is rejected',
       $t$insert into public.rounds (game_id, round_number, image_id)
          values ('30000000-0000-4000-8000-000000000001', 2, '10000000-0000-4000-8000-000000000001')$t$,
       '23505'),
      (71, 'Duplicate round number is rejected',
       $t$insert into public.rounds (game_id, round_number, image_id)
          values ('30000000-0000-4000-8000-000000000001', 1, '10000000-0000-4000-8000-000000000002')$t$,
       '23505'),
      (72, 'Round number 6 is rejected',
       $t$insert into public.rounds (game_id, round_number, image_id)
          values ('30000000-0000-4000-8000-000000000001', 6, '10000000-0000-4000-8000-000000000002')$t$,
       '23514'),
      (73, 'hints_revealed 4 is rejected',
       $t$insert into public.rounds (game_id, round_number, image_id, hints_revealed)
          values ('30000000-0000-4000-8000-000000000001', 2, '10000000-0000-4000-8000-000000000002', 4)$t$,
       '23514'),
      (74, 'Deadline before start is rejected',
       $t$insert into public.rounds (game_id, round_number, image_id, started_at, deadline_at)
          values ('30000000-0000-4000-8000-000000000001', 2, '10000000-0000-4000-8000-000000000002',
          now(), now() - interval '1 minute')$t$,
       '23514'),
      (75, 'Played image cannot be deleted',
       $t$delete from public.images where id = '10000000-0000-4000-8000-000000000001'$t$,
       '23503'),

      -- guesses
      (80, 'Second guess for the same round is rejected',
       $t$insert into public.guesses (round_id, guessed_year, guessed_lat, guessed_lng, hints_used,
          year_score, location_score, distance_km)
          values ('40000000-0000-4000-8000-000000000001', 1950, 41, 29, 0, 5000, 5000, 1)$t$,
       '23505'),
      (81, 'Year score above 5000 is rejected',
       $t$insert into public.guesses (round_id, guessed_year, guessed_lat, guessed_lng, hints_used,
          year_score, location_score, distance_km)
          values ('40000000-0000-4000-8000-000000000002', 1950, 41, 29, 0, 5001, 0, 1)$t$,
       '23514'),
      (82, 'Location score above 5000 is rejected',
       $t$insert into public.guesses (round_id, guessed_year, guessed_lat, guessed_lng, hints_used,
          year_score, location_score, distance_km)
          values ('40000000-0000-4000-8000-000000000002', 1950, 41, 29, 0, 0, 5001, 1)$t$,
       '23514'),
      (83, 'Incomplete guess without timeout is rejected',
       $t$insert into public.guesses (round_id, guessed_lat, guessed_lng, hints_used,
          year_score, location_score, distance_km)
          values ('40000000-0000-4000-8000-000000000002', 41, 29, 0, 0, 100, 1)$t$,
       '23514'),
      (84, 'Latitude without longitude is rejected',
       $t$insert into public.guesses (round_id, guessed_lat, hints_used, year_score,
          location_score, timed_out)
          values ('40000000-0000-4000-8000-000000000002', 41, 0, 0, 0, true)$t$,
       '23514'),
      (85, 'NaN distance is rejected',
       $t$insert into public.guesses (round_id, guessed_year, guessed_lat, guessed_lng, hints_used,
          year_score, location_score, distance_km)
          values ('40000000-0000-4000-8000-000000000002', 1950, 41, 29, 0, 0, 0, 'NaN')$t$,
       '23514'),
      (86, 'Year score without a year guess is rejected',
       $t$insert into public.guesses (round_id, hints_used, year_score, location_score, timed_out)
          values ('40000000-0000-4000-8000-000000000002', 0, 100, 0, true)$t$,
       '23514'),
      (87, 'hints_used 4 is rejected',
       $t$insert into public.guesses (round_id, guessed_year, guessed_lat, guessed_lng, hints_used,
          year_score, location_score, distance_km)
          values ('40000000-0000-4000-8000-000000000002', 1950, 41, 29, 4, 0, 0, 1)$t$,
       '23514'),
      (88, 'round_score = 4000 + 3000 - 500 x 1 = 6500',
       $t$select 1 / (case when (select round_score from public.guesses
          where round_id = '40000000-0000-4000-8000-000000000001') = 6500 then 1 else 0 end)$t$,
       '00000'),
      (89, 'round_score never goes below 0',
       $t$with g as (
            insert into public.guesses (round_id, guessed_year, guessed_lat, guessed_lng,
              hints_used, year_score, location_score, distance_km)
            values ('40000000-0000-4000-8000-000000000002', 1950, 41, 29, 3, 100, 100, 5)
            returning round_score)
          select 1 / (case when (select round_score from g) = 0 then 1 else 0 end)$t$,
       '00000'),
      (90, 'Timed-out empty guess is accepted',
       $t$insert into public.guesses (round_id, hints_used, year_score, location_score, timed_out)
          values ('40000000-0000-4000-8000-000000000002', 0, 0, 0, true)$t$,
       '00000'),
      (91, 'round_score cannot be written directly (generated column)',
       $t$update public.guesses set round_score = 10000
          where round_id = '40000000-0000-4000-8000-000000000001'$t$,
       '428C9'),

      -- profiles, roles, lookups
      (100, 'Display name with leading space is rejected',
       $t$update public.profiles set display_name = ' Ali'
          where user_id = current_setting('a21.user_id')::uuid$t$,
       '23514'),
      (101, 'One-character display name is rejected',
       $t$update public.profiles set display_name = 'A'
          where user_id = current_setting('a21.user_id')::uuid$t$,
       '23514'),
      (102, 'Unsupported locale is rejected',
       $t$update public.profiles set locale = 'de'
          where user_id = current_setting('a21.user_id')::uuid$t$,
       '22P02'),
      (103, 'Duplicate admin role is rejected',
       $t$insert into public.user_roles (user_id, role)
          values (current_setting('a21.user_id')::uuid, 'admin')$t$,
       '23505'),
      (104, 'Era id must be a lower-case slug',
       $t$insert into public.eras (id, sort_order) values ('Bad-Id', 99)$t$,
       '23514'),
      (105, 'Region sort_order must be unique',
       $t$insert into public.regions (id, sort_order, scoring_scale_km) values ('antarctica', 1, 500)$t$,
       '23505')
    ) v(n, label, stmt, expected)
    order by n
  loop
    begin
      execute t.stmt;
      -- Statement succeeded: undo it via a sentinel error.
      raise exception using errcode = 'P0001', message = '__a21_no_error__';
    exception when others then
      if sqlerrm = '__a21_no_error__' then
        if t.expected = '00000' then
          v_passed := v_passed + 1;
          v_report := v_report || format(E'PASS %s %s\n', t.n, t.label);
        else
          v_failed := v_failed + 1;
          v_report := v_report || format(E'FAIL %s %s: expected %s, statement succeeded\n',
                                         t.n, t.label, t.expected);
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
  -- Automatic RLS still works after EXECUTE on public.rls_auto_enable() was
  -- revoked: a new table created in public must come with RLS already enabled.
  -- -------------------------------------------------------------------------
  begin
    create table public.a21_auto_rls_probe (id int);
    if (select c.relrowsecurity from pg_class c
        where c.oid = 'public.a21_auto_rls_probe'::regclass) then
      v_passed := v_passed + 1;
      v_report := v_report || E'PASS 110 New table in public gets RLS automatically\n';
    else
      v_failed := v_failed + 1;
      v_report := v_report
        || E'FAIL 110 New table in public has RLS disabled (automatic RLS not working)\n';
    end if;
    -- Remove the probe table right away (the final rollback would also drop it).
    drop table public.a21_auto_rls_probe;
  exception when others then
    v_failed := v_failed + 1;
    v_report := v_report || format(E'FAIL 110 Automatic RLS probe errored: %s (%s)\n',
                                   sqlerrm, sqlstate);
  end;

  raise notice '%', v_report;

  -- Always abort: rolls back fixtures and tests; the message is the report.
  raise exception using
    errcode = 'P0001',
    message = format(
      E'A2.1 constraint tests: %s passed, %s failed. (Intentional error: everything is rolled back.)\n%s',
      v_passed, v_failed, v_report
    );
end;
$do$;

rollback;
