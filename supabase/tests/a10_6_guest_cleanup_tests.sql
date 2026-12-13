-- A10.6 tests: guest (anonymous) account clean-up
--   private.cleanup_guest_accounts / private.cleanup_guest_accounts_run,
--   private.delete_account_cascade (shared with public.delete_my_account),
--   private.guest_last_activity, private.guest_retention_days,
--   private.write_system_audit.
--
-- SAFE TO RUN: nothing is kept. Everything runs inside one transaction and the
-- script ALWAYS ends with an intentional error, which rolls back all fixture
-- and test rows. The error message IS the report:
--   "A10.6 guest cleanup tests: N passed, 0 failed, 0 skipped ..." -> all good
--   any line starting with FAIL                                     -> a rule is missing/wrong
-- Run in Supabase Dashboard -> SQL Editor. Dry run (before db push): paste the
-- two A10.6 migrations right after the first `begin;` line below, then the rest.
--
-- REAL ACCOUNTS ARE NEVER TOUCHED: every clean-up call in this script goes
-- through private.cleanup_guest_accounts_run(..., p_scope => <test ids>), so
-- only the fake accounts below can be counted or deleted (and even those are
-- rolled back). The unscoped entry point is called only with dry_run = true
-- in T13 (counts real guests, deletes nothing; rolled back anyway).
--
-- Fixture (inside the transaction; ids a1060000-...-0000000000NN):
--   01 G_OLD    guest, last activity 31 days ago (profile, free game + era
--               filter + rounds + guesses, daily game, used merge ticket)  -> deleted
--   02 G_29     guest, everything 29 days ago                              -> kept
--   03 G_GUESS  guest, 40 days old but a guess 5 days ago                  -> kept
--   04 P_OLD    permanent account, 400 days old                            -> kept, never a candidate
--   05 G_ADMIN  guest 31 days, user_roles admin row                         -> skipped (role)
--   06 G_TICKET guest 40 days, valid merge ticket created now               -> kept; with a future
--                                                                              cutoff: skipped (merge_ticket)
--   07 G_EMAIL  guest 31 days, email set                                    -> skipped (not_pure_guest)
--   08 G_IDENT  guest 31 days, auth.identities row                          -> skipped (not_pure_guest)
--   09 B        permanent, active now; same daily date and same image as 01 -> untouched
--   10-14       guests 35..31 days old, no games (batch test)               -> deleted 2 + 2 + 1
--   15 P_DEL    permanent, signed in now (delete_my_account regression)
--   16 G_EDGE   guest, everything exactly 30 days ago (boundary)            -> kept
-- Profiles are created by the auth.users trigger with updated_at = now(); the
-- fixture deletes and re-inserts them with old timestamps (INSERT does not
-- fire the updated_at trigger).

begin;

create function pg_temp.uid(p_n integer)
returns uuid
language sql
as $f$
  select ('a1060000-0000-4000-8000-0000000000' || lpad(p_n::text, 2, '0'))::uuid
$f$;

create function pg_temp.img(p_n integer)
returns uuid
language sql
as $f$
  select ('a1060000-0000-4000-8000-0000000001' || lpad(p_n::text, 2, '0'))::uuid
$f$;

-- Runs p_sql as a client role ('anon', 'service_role', or a user number for
-- 'authenticated' with that sub). Returns {ok, resp} or {ok:false, state, msg}.
create function pg_temp.call_as(p_actor text, p_sql text)
returns jsonb
language plpgsql
as $f$
declare
  v_role text;
  v_res jsonb;
begin
  if p_actor in ('anon', 'service_role') then
    v_role := p_actor;
    perform set_config('request.jwt.claims', json_build_object('role', p_actor)::text, true);
  else
    v_role := 'authenticated';
    perform set_config('request.jwt.claims',
      json_build_object('sub', pg_temp.uid(p_actor::int), 'role', 'authenticated')::text, true);
  end if;
  begin
    execute format('set local role %I', v_role);
    execute p_sql into v_res;
    set local role none;
    return jsonb_build_object('ok', true, 'resp', v_res);
  exception when others then
    set local role none;
    return jsonb_build_object('ok', false, 'state', sqlstate, 'msg', sqlerrm);
  end;
end;
$f$;

create function pg_temp.st(p_r jsonb)
returns text
language sql
as $f$
  select case when (p_r->>'ok')::boolean then 'ok' else (p_r->>'state') || ':' || (p_r->>'msg') end
$f$;

-- Calls a statement as postgres and returns 'ok' or 'SQLSTATE:message'.
create function pg_temp.try(p_sql text)
returns text
language plpgsql
as $f$
begin
  execute p_sql;
  return 'ok';
exception when others then
  return sqlstate || ':' || sqlerrm;
end;
$f$;

create function pg_temp.mk(p_id text, p_label text, p_ok boolean, p_info text default '')
returns jsonb
language sql
as $f$
  select jsonb_build_array(jsonb_build_object(
    'id', p_id, 'label', p_label, 'ok', coalesce(p_ok, false), 'info', coalesce(p_info, '')))
$f$;

create function pg_temp.exists_user(p_n integer)
returns boolean
language sql
as $f$
  select exists (select 1 from auth.users where id = pg_temp.uid(p_n))
$f$;

-- One scoped clean-up call over the given fixture numbers.
create function pg_temp.run(p_dry boolean, p_batch integer, p_users integer[], p_cutoff timestamptz default null)
returns jsonb
language sql
as $f$
  select private.cleanup_guest_accounts_run(
    p_dry, p_batch, (select array_agg(pg_temp.uid(n)) from unnest(p_users) n), p_cutoff)
$f$;

create function pg_temp.skip(p_r jsonb, p_key text)
returns integer
language sql
as $f$
  select (p_r->'skipped'->>p_key)::int
$f$;

do $do$
declare
  c_all constant integer[] := array[1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 16];
  c_batch constant integer[] := array[10, 11, 12, 13, 14];
  c_result_keys constant text[] := array[
    'batch_size', 'cutoff', 'deleted', 'dry_run', 'duration_ms', 'eligible', 'more_remaining',
    'retention_days', 'scoped', 'skipped', 'would_delete_this_run'];
  c_skip_keys constant text[] := array['busy', 'changed', 'error', 'merge_ticket', 'not_pure_guest', 'role'];
  v_checks jsonb := '[]';
  v_step text := 'fixtures';
  v_r jsonb;
  v_r2 jsonb;
  v_audit_before integer;
  v_audit_after integer;
  v_calls integer := 0;
  v_free uuid := 'a1060000-0000-4000-8000-000000000201';
  v_daily uuid := 'a1060000-0000-4000-8000-000000000202';
  v_b_free uuid := 'a1060000-0000-4000-8000-000000000203';
  v_b_daily uuid := 'a1060000-0000-4000-8000-000000000204';
  v_g3_game uuid := 'a1060000-0000-4000-8000-000000000205';
  v_g2_game uuid := 'a1060000-0000-4000-8000-000000000206';
  c_daily_date constant date := date '2001-01-02';
  v_n integer;
  v_row record;
  v_report text := '';
  v_passed int := 0;
  v_failed int := 0;
  c record;
begin
  begin
    -- =======================================================================
    -- Fixtures (as postgres)
    -- =======================================================================
    insert into auth.users (id, aud, role, email, is_anonymous, created_at, last_sign_in_at)
    values
      (pg_temp.uid(1), 'authenticated', 'authenticated', null, true, now() - interval '60 days', now() - interval '60 days'),
      (pg_temp.uid(2), 'authenticated', 'authenticated', null, true, now() - interval '29 days', now() - interval '29 days'),
      (pg_temp.uid(3), 'authenticated', 'authenticated', null, true, now() - interval '40 days', now() - interval '40 days'),
      (pg_temp.uid(4), 'authenticated', 'authenticated', 'a10-6-p-old@example.invalid', false,
       now() - interval '400 days', now() - interval '400 days'),
      (pg_temp.uid(5), 'authenticated', 'authenticated', null, true, now() - interval '31 days', now() - interval '31 days'),
      (pg_temp.uid(6), 'authenticated', 'authenticated', null, true, now() - interval '40 days', now() - interval '40 days'),
      (pg_temp.uid(7), 'authenticated', 'authenticated', 'a10-6-g-email@example.invalid', true,
       now() - interval '31 days', now() - interval '31 days'),
      (pg_temp.uid(8), 'authenticated', 'authenticated', null, true, now() - interval '31 days', now() - interval '31 days'),
      (pg_temp.uid(9), 'authenticated', 'authenticated', 'a10-6-b@example.invalid', false, now() - interval '90 days', now()),
      (pg_temp.uid(15), 'authenticated', 'authenticated', 'a10-6-p-del@example.invalid', false, now() - interval '90 days', now()),
      (pg_temp.uid(16), 'authenticated', 'authenticated', null, true, now() - interval '30 days', now() - interval '30 days');
    insert into auth.users (id, aud, role, email, is_anonymous, created_at, last_sign_in_at)
    select pg_temp.uid(n), 'authenticated', 'authenticated', null, true,
           now() - make_interval(days => 45 - n), now() - make_interval(days => 45 - n)
    from generate_series(10, 14) n;  -- 10 = 35 days ... 14 = 31 days

    -- profiles with old timestamps (the trigger made them with now())
    delete from public.profiles where user_id in (select pg_temp.uid(n) from generate_series(1, 16) n);
    insert into public.profiles (user_id, created_at, updated_at)
    select u.id, coalesce(u.last_sign_in_at, u.created_at), coalesce(u.last_sign_in_at, u.created_at)
    from auth.users u
    where u.id in (select pg_temp.uid(n) from generate_series(1, 16) n);

    insert into public.user_roles (user_id, role) values (pg_temp.uid(5), 'admin');

    insert into auth.identities (id, provider_id, user_id, identity_data, provider, created_at, updated_at)
    values ('a1060000-0000-4000-8000-000000000301', 'a10-6-ident', pg_temp.uid(8),
            '{"sub":"a10-6-ident"}'::jsonb, 'email', now() - interval '31 days', now() - interval '31 days');

    insert into public.eras (id, sort_order, is_active) values ('a106_era', 1061, true);
    insert into public.regions (id, sort_order, is_active, scoring_scale_km) values ('a106_region', 1061, true, 200);
    insert into public.images
      (id, kind, status, era_id, region_id, country_code, storage_key, width, height, internal_title)
    select pg_temp.img(n), 'real', 'draft', 'a106_era', 'a106_region', 'MM',
           md5('a106-test-img-' || n) || '.webp', 1600, 1000, 'A106 test image ' || n
    from generate_series(1, 5) n;

    -- the daily set of c_daily_date (deferred "published / five" checks never
    -- run: the transaction is rolled back)
    insert into public.daily_challenges (challenge_date) values (c_daily_date);
    insert into public.daily_challenge_images (challenge_date, position, image_id)
    select c_daily_date, n, pg_temp.img(n) from generate_series(1, 5) n;

    -- G_OLD: a completed free game (35 days), era filter, 2 rounds + guesses (31 days),
    -- a daily game (40 days) with one round + guess
    insert into public.games (id, user_id, mode, status, total_score, started_at, finished_at, created_at, updated_at)
    values (v_free, pg_temp.uid(1), 'free', 'completed', 100,
            now() - interval '36 days', now() - interval '31 days 1 hour', now() - interval '36 days',
            now() - interval '31 days 1 hour');
    insert into public.game_era_filters (game_id, era_id, created_at) values (v_free, 'a106_era', now() - interval '36 days');
    insert into public.games (id, user_id, mode, daily_date, status, started_at, created_at, updated_at, round_time_limit_seconds)
    values (v_daily, pg_temp.uid(1), 'daily', c_daily_date, 'in_progress',
            now() - interval '40 days', now() - interval '40 days', now() - interval '40 days', 120);
    insert into public.rounds (id, game_id, round_number, image_id, started_at, created_at, updated_at)
    values
      ('a1060000-0000-4000-8000-000000000401', v_free, 1, pg_temp.img(1),
       now() - interval '36 days', now() - interval '36 days', now() - interval '31 days 2 hours'),
      ('a1060000-0000-4000-8000-000000000402', v_free, 2, pg_temp.img(2),
       now() - interval '36 days', now() - interval '36 days', now() - interval '31 days 2 hours'),
      ('a1060000-0000-4000-8000-000000000403', v_daily, 1, pg_temp.img(1),
       now() - interval '40 days', now() - interval '40 days', now() - interval '40 days');
    insert into public.guesses (round_id, guessed_year, guessed_lat, guessed_lng, hints_used,
                                year_score, location_score, distance_km, timed_out, submitted_at, created_at)
    values
      ('a1060000-0000-4000-8000-000000000401', 1900, 10, 10, 0, 50, 50, 100, false,
       now() - interval '31 days 1 hour', now() - interval '31 days 1 hour'),
      ('a1060000-0000-4000-8000-000000000402', null, null, null, 0, 0, 0, null, true,
       now() - interval '31 days 1 hour', now() - interval '31 days 1 hour'),
      ('a1060000-0000-4000-8000-000000000403', 1900, 10, 10, 0, 50, 50, 100, false,
       now() - interval '40 days', now() - interval '40 days');
    -- G_OLD: a used merge ticket (45 days, claimed by B)
    insert into private.merge_tickets (token_hash, source_user_id, created_at, expires_at, used_at, used_by)
    values (decode(md5('a106-ticket-1') || md5('a106-ticket-1b'), 'hex'), pg_temp.uid(1),
            now() - interval '45 days', now() - interval '45 days' + interval '30 minutes',
            now() - interval '45 days' + interval '1 minute', pg_temp.uid(9));

    -- G_29: a game 29 days ago
    insert into public.games (id, user_id, mode, status, started_at, created_at, updated_at)
    values (v_g2_game, pg_temp.uid(2), 'free', 'in_progress',
            now() - interval '29 days', now() - interval '29 days', now() - interval '29 days');

    -- G_GUESS: game and round 40 days ago, but the guess 5 days ago
    insert into public.games (id, user_id, mode, status, started_at, created_at, updated_at)
    values (v_g3_game, pg_temp.uid(3), 'free', 'in_progress',
            now() - interval '40 days', now() - interval '40 days', now() - interval '40 days');
    insert into public.rounds (id, game_id, round_number, image_id, started_at, created_at, updated_at)
    values ('a1060000-0000-4000-8000-000000000404', v_g3_game, 1, pg_temp.img(3),
            now() - interval '40 days', now() - interval '40 days', now() - interval '40 days');
    insert into public.guesses (round_id, guessed_year, guessed_lat, guessed_lng, hints_used,
                                year_score, location_score, distance_km, timed_out, submitted_at, created_at)
    values ('a1060000-0000-4000-8000-000000000404', 1900, 10, 10, 0, 50, 50, 100, false,
            now() - interval '5 days', now() - interval '5 days');

    -- G_TICKET: a valid ticket created now
    insert into private.merge_tickets (token_hash, source_user_id, created_at, expires_at)
    values (decode(md5('a106-ticket-6') || md5('a106-ticket-6b'), 'hex'), pg_temp.uid(6),
            now(), now() + interval '30 minutes');

    -- B: the same daily date and the same image as G_OLD, active now
    insert into public.games (id, user_id, mode, daily_date, status, started_at, round_time_limit_seconds)
    values (v_b_daily, pg_temp.uid(9), 'daily', c_daily_date, 'in_progress', now(), 120);
    insert into public.games (id, user_id, mode, status, started_at)
    values (v_b_free, pg_temp.uid(9), 'free', 'in_progress', now());
    insert into public.rounds (id, game_id, round_number, image_id)
    values ('a1060000-0000-4000-8000-000000000405', v_b_daily, 1, pg_temp.img(1)),
           ('a1060000-0000-4000-8000-000000000406', v_b_free, 1, pg_temp.img(1));
    insert into public.guesses (round_id, guessed_year, guessed_lat, guessed_lng, hints_used,
                                year_score, location_score, distance_km, timed_out)
    values ('a1060000-0000-4000-8000-000000000405', 1900, 10, 10, 0, 50, 50, 100, false);

    select count(*) into v_audit_before from private.admin_audit where action like 'guest_cleanup.%';

    -- =======================================================================
    -- T13: retention in one place; last activity
    -- =======================================================================
    v_step := 'T13';
    v_checks := v_checks || pg_temp.mk('T13.01', 'guest_retention_days() = 30', private.guest_retention_days() = 30);
    v_checks := v_checks || pg_temp.mk('T13.02', 'last activity of G_OLD = its latest guess (31 days 1 hour)',
      private.guest_last_activity(pg_temp.uid(1)) = now() - interval '31 days 1 hour',
      coalesce(private.guest_last_activity(pg_temp.uid(1))::text, 'null'));
    v_checks := v_checks || pg_temp.mk('T13.03', 'last activity of G_GUESS = the guess 5 days ago',
      private.guest_last_activity(pg_temp.uid(3)) = now() - interval '5 days',
      coalesce(private.guest_last_activity(pg_temp.uid(3))::text, 'null'));
    v_checks := v_checks || pg_temp.mk('T13.04', 'last activity of G_TICKET = the ticket (now)',
      private.guest_last_activity(pg_temp.uid(6)) = now());
    v_checks := v_checks || pg_temp.mk('T13.05', 'last activity of an unknown account is null',
      private.guest_last_activity('a1060000-0000-4000-8000-0000000000ff') is null);

    -- =======================================================================
    -- T9: dry run (counts only, nothing deleted) and argument checks
    -- =======================================================================
    v_step := 'T9';
    v_r := pg_temp.run(true, 500, c_all);
    v_calls := v_calls + 1;
    v_checks := v_checks || pg_temp.mk('T9.01', 'dry run: eligible = G_OLD + 5 batch guests = 6',
      (v_r->>'eligible')::int = 6, v_r::text);
    v_checks := v_checks || pg_temp.mk('T9.02', 'dry run: deleted 0, would_delete_this_run 6, more_remaining false',
      (v_r->>'deleted')::int = 0 and (v_r->>'would_delete_this_run')::int = 6
      and (v_r->>'more_remaining')::boolean = false and (v_r->>'dry_run')::boolean, v_r::text);
    v_checks := v_checks || pg_temp.mk('T9.03', 'dry run: skipped role 1, not_pure_guest 2, merge_ticket 0, busy/changed/error 0',
      pg_temp.skip(v_r, 'role') = 1 and pg_temp.skip(v_r, 'not_pure_guest') = 2 and pg_temp.skip(v_r, 'merge_ticket') = 0
      and pg_temp.skip(v_r, 'busy') = 0 and pg_temp.skip(v_r, 'changed') = 0 and pg_temp.skip(v_r, 'error') = 0,
      v_r::text);
    select count(*) into v_n from auth.users where id in (select pg_temp.uid(n) from unnest(c_all) n);
    v_checks := v_checks || pg_temp.mk('T9.04', 'dry run deleted nothing (all 15 fixture accounts still there)',
      v_n = 15, v_n::text);
    select count(*) into v_n from public.games where id in (v_free, v_daily);
    v_checks := v_checks || pg_temp.mk('T9.05', 'dry run kept the games of G_OLD', v_n = 2);
    v_r2 := pg_temp.run(true, 4, c_all);
    v_calls := v_calls + 1;
    v_checks := v_checks || pg_temp.mk('T9.06', 'dry run with batch 4: would_delete_this_run 4, more_remaining true',
      (v_r2->>'would_delete_this_run')::int = 4 and (v_r2->>'more_remaining')::boolean, v_r2::text);
    v_checks := v_checks || pg_temp.mk('T9.07', 'batch size 0 -> 22023 invalid_batch_size',
      pg_temp.try('select private.cleanup_guest_accounts_run(true, 0, null, null)') = '22023:invalid_batch_size',
      pg_temp.try('select private.cleanup_guest_accounts_run(true, 0, null, null)'));
    v_checks := v_checks || pg_temp.mk('T9.08', 'batch size 1001 -> 22023 invalid_batch_size',
      pg_temp.try('select private.cleanup_guest_accounts(true, 1001)') = '22023:invalid_batch_size');
    v_checks := v_checks || pg_temp.mk('T9.09', 'batch size null -> 22023 invalid_batch_size',
      pg_temp.try('select private.cleanup_guest_accounts(true, null)') = '22023:invalid_batch_size');
    v_checks := v_checks || pg_temp.mk('T9.10', 'dry_run null -> 22023 invalid_dry_run',
      pg_temp.try('select private.cleanup_guest_accounts(null, 10)') = '22023:invalid_dry_run');
    v_checks := v_checks || pg_temp.mk('T9.11', 'cutoff override without a scope -> 22023 scope_required',
      pg_temp.try('select private.cleanup_guest_accounts_run(true, 10, null, now())') = '22023:scope_required');
    v_checks := v_checks || pg_temp.mk('T9.12', 'response has exactly the agreed keys (no id, no e-mail, no list)',
      (select array_agg(k order by k) from jsonb_object_keys(v_r) k) = c_result_keys
      and (select array_agg(k order by k) from jsonb_object_keys(v_r->'skipped') k) = c_skip_keys,
      (select array_agg(k order by k) from jsonb_object_keys(v_r) k)::text);
    v_checks := v_checks || pg_temp.mk('T9.13', 'response: scoped = true, retention_days = 30, cutoff = now() - 30 days',
      (v_r->>'scoped')::boolean and (v_r->>'retention_days')::int = 30
      and (v_r->>'cutoff')::timestamptz = now() - interval '30 days', v_r->>'cutoff');

    -- =======================================================================
    -- T8: batch limit and idempotency (only the five batch guests in scope)
    -- =======================================================================
    v_step := 'T8';
    v_r := pg_temp.run(false, 2, c_batch);
    v_calls := v_calls + 1;
    v_checks := v_checks || pg_temp.mk('T8.01', 'batch 2, call 1: deleted 2, eligible 5, more_remaining true',
      (v_r->>'deleted')::int = 2 and (v_r->>'eligible')::int = 5 and (v_r->>'more_remaining')::boolean, v_r::text);
    v_checks := v_checks || pg_temp.mk('T8.02', 'the oldest go first (35 and 34 days: 10, 11 gone; 12-14 there)',
      not pg_temp.exists_user(10) and not pg_temp.exists_user(11)
      and pg_temp.exists_user(12) and pg_temp.exists_user(13) and pg_temp.exists_user(14));
    v_r := pg_temp.run(false, 2, c_batch);
    v_calls := v_calls + 1;
    v_checks := v_checks || pg_temp.mk('T8.03', 'call 2: deleted 2, more_remaining true',
      (v_r->>'deleted')::int = 2 and (v_r->>'more_remaining')::boolean, v_r::text);
    v_r := pg_temp.run(false, 2, c_batch);
    v_calls := v_calls + 1;
    v_checks := v_checks || pg_temp.mk('T8.04', 'call 3: deleted 1, more_remaining false',
      (v_r->>'deleted')::int = 1 and not (v_r->>'more_remaining')::boolean, v_r::text);
    v_r := pg_temp.run(false, 2, c_batch);
    v_calls := v_calls + 1;
    v_checks := v_checks || pg_temp.mk('T8.05', 'call 4 (repeat): eligible 0, deleted 0 (idempotent)',
      (v_r->>'deleted')::int = 0 and (v_r->>'eligible')::int = 0, v_r::text);
    select count(*) into v_n from public.profiles where user_id in (select pg_temp.uid(n) from unnest(c_batch) n);
    v_checks := v_checks || pg_temp.mk('T8.06', 'profiles of the five batch guests are gone', v_n = 0, v_n::text);

    -- =======================================================================
    -- T1 - T7: the real run over every fixture account
    -- =======================================================================
    v_step := 'T1';
    v_r := pg_temp.run(false, 500, c_all);
    v_calls := v_calls + 1;
    v_checks := v_checks || pg_temp.mk('T1.01', 'real run: deleted 1 (G_OLD), not dry run',
      (v_r->>'deleted')::int = 1 and not (v_r->>'dry_run')::boolean and (v_r->>'eligible')::int = 1, v_r::text);
    v_checks := v_checks || pg_temp.mk('T1.02', 'G_OLD auth user is gone', not pg_temp.exists_user(1));
    v_checks := v_checks || pg_temp.mk('T1.03', 'G_OLD profile is gone',
      not exists (select 1 from public.profiles where user_id = pg_temp.uid(1)));
    v_checks := v_checks || pg_temp.mk('T1.04', 'G_OLD games (free + daily) are gone',
      not exists (select 1 from public.games where id in (v_free, v_daily) or user_id = pg_temp.uid(1)));
    v_checks := v_checks || pg_temp.mk('T1.05', 'G_OLD rounds are gone',
      not exists (select 1 from public.rounds where id in ('a1060000-0000-4000-8000-000000000401',
        'a1060000-0000-4000-8000-000000000402', 'a1060000-0000-4000-8000-000000000403')));
    v_checks := v_checks || pg_temp.mk('T1.06', 'G_OLD guesses are gone',
      not exists (select 1 from public.guesses where round_id in ('a1060000-0000-4000-8000-000000000401',
        'a1060000-0000-4000-8000-000000000402', 'a1060000-0000-4000-8000-000000000403')));
    v_checks := v_checks || pg_temp.mk('T1.07', 'G_OLD era filter is gone',
      not exists (select 1 from public.game_era_filters where game_id = v_free));
    v_checks := v_checks || pg_temp.mk('T1.08', 'G_OLD merge ticket is gone',
      not exists (select 1 from private.merge_tickets where source_user_id = pg_temp.uid(1)));

    v_step := 'T2';
    v_checks := v_checks || pg_temp.mk('T2.01', 'G_29 (29 days) is kept with its game',
      pg_temp.exists_user(2) and exists (select 1 from public.games where id = v_g2_game));
    v_checks := v_checks || pg_temp.mk('T2.02', 'G_GUESS (40 days old, guess 5 days ago) is kept with its guess',
      pg_temp.exists_user(3)
      and exists (select 1 from public.guesses where round_id = 'a1060000-0000-4000-8000-000000000404'));
    v_checks := v_checks || pg_temp.mk('T2.03', 'G_EDGE (exactly 30 days) is kept (strictly older than the cutoff only)',
      pg_temp.exists_user(16));

    v_step := 'T3';
    v_checks := v_checks || pg_temp.mk('T3.01', 'P_OLD (permanent, 400 days) is kept with its profile',
      pg_temp.exists_user(4) and exists (select 1 from public.profiles where user_id = pg_temp.uid(4)));
    v_r2 := pg_temp.run(true, 500, array[4]);
    v_calls := v_calls + 1;
    v_checks := v_checks || pg_temp.mk('T3.02', 'a permanent account is never counted (eligible 0, no skip)',
      (v_r2->>'eligible')::int = 0 and pg_temp.skip(v_r2, 'role') + pg_temp.skip(v_r2, 'not_pure_guest')
      + pg_temp.skip(v_r2, 'merge_ticket') = 0, v_r2::text);

    v_step := 'T4';
    v_checks := v_checks || pg_temp.mk('T4.01', 'G_ADMIN (role row) skipped and kept with its role',
      pg_temp.skip(v_r, 'role') = 1 and pg_temp.exists_user(5)
      and exists (select 1 from public.user_roles where user_id = pg_temp.uid(5)), v_r::text);

    v_step := 'T6';
    v_checks := v_checks || pg_temp.mk('T6.01', 'G_EMAIL and G_IDENT skipped as not_pure_guest and kept',
      pg_temp.skip(v_r, 'not_pure_guest') = 2 and pg_temp.exists_user(7) and pg_temp.exists_user(8), v_r::text);

    v_step := 'T5';
    v_checks := v_checks || pg_temp.mk('T5.01', 'G_TICKET kept (a new ticket is activity)',
      pg_temp.exists_user(6) and pg_temp.skip(v_r, 'merge_ticket') = 0, v_r::text);
    v_r2 := pg_temp.run(false, 500, array[6], now() + interval '1 minute');
    v_calls := v_calls + 1;
    v_checks := v_checks || pg_temp.mk('T5.02', 'even past the cutoff an active merge ticket is skipped, not deleted',
      pg_temp.skip(v_r2, 'merge_ticket') = 1 and (v_r2->>'deleted')::int = 0 and pg_temp.exists_user(6), v_r2::text);

    v_step := 'T7';
    select count(*) into v_n from public.games where user_id = pg_temp.uid(9);
    v_checks := v_checks || pg_temp.mk('T7.01', 'B keeps both games', v_n = 2, v_n::text);
    select count(*) into v_n from public.rounds where game_id in (v_b_daily, v_b_free);
    v_checks := v_checks || pg_temp.mk('T7.02', 'B keeps both rounds (same image as G_OLD)', v_n = 2, v_n::text);
    v_checks := v_checks || pg_temp.mk('T7.03', 'B keeps its guess',
      exists (select 1 from public.guesses where round_id = 'a1060000-0000-4000-8000-000000000405'));
    v_checks := v_checks || pg_temp.mk('T7.04', 'the daily set of that date is untouched (row + 5 images)',
      exists (select 1 from public.daily_challenges where challenge_date = c_daily_date)
      and (select count(*) from public.daily_challenge_images where challenge_date = c_daily_date) = 5);
    v_checks := v_checks || pg_temp.mk('T7.05', 'the images are untouched',
      (select count(*) from public.images where id in (select pg_temp.img(n) from generate_series(1, 5) n)) = 5);
    v_checks := v_checks || pg_temp.mk('T7.06', 'B is still there',
      pg_temp.exists_user(9) and exists (select 1 from public.profiles where user_id = pg_temp.uid(9)));

    -- =======================================================================
    -- T12: the shared deletion step and delete_my_account
    -- =======================================================================
    v_step := 'T12';
    v_checks := v_checks || pg_temp.mk('T12.01', 'delete_account_cascade(guest, expect permanent) -> false, guest kept',
      private.delete_account_cascade(pg_temp.uid(2), false) = false and pg_temp.exists_user(2));
    v_checks := v_checks || pg_temp.mk('T12.02', 'delete_account_cascade(permanent, expect anonymous) -> false, account kept',
      private.delete_account_cascade(pg_temp.uid(4), true) = false and pg_temp.exists_user(4));
    v_checks := v_checks || pg_temp.mk('T12.03', 'delete_account_cascade(null, ..) -> false',
      private.delete_account_cascade(null, true) = false and private.delete_account_cascade(pg_temp.uid(2), null) = false);
    v_r2 := pg_temp.call_as('15', 'select to_jsonb(public.delete_my_account(''NO''))');
    v_checks := v_checks || pg_temp.mk('T12.04', 'delete_my_account still checks the confirmation',
      pg_temp.st(v_r2) = '22023:confirm_mismatch' and pg_temp.exists_user(15), pg_temp.st(v_r2));
    v_r2 := pg_temp.call_as('2', 'select to_jsonb(public.delete_my_account(''DELETE''))');
    v_checks := v_checks || pg_temp.mk('T12.05', 'delete_my_account still refuses a guest (not_permanent)',
      pg_temp.st(v_r2) = '55000:not_permanent' and pg_temp.exists_user(2), pg_temp.st(v_r2));
    v_r2 := pg_temp.call_as('15', 'select to_jsonb(public.delete_my_account(''DELETE''))');
    v_checks := v_checks || pg_temp.mk('T12.06', 'delete_my_account still deletes a fresh permanent account',
      pg_temp.st(v_r2) = 'ok' and not pg_temp.exists_user(15)
      and not exists (select 1 from public.profiles where user_id = pg_temp.uid(15)), pg_temp.st(v_r2));

    -- =======================================================================
    -- T11: no client role can run any of it; still 28 public RPCs (A8.5)
    -- =======================================================================
    v_step := 'T11';
    for v_row in
      select a.actor, s.sql
      from (values ('anon'), ('service_role'), ('9'), ('2')) a(actor)
      cross join (values
        ('select private.cleanup_guest_accounts(true, 10)'),
        ('select private.cleanup_guest_accounts_run(true, 10, null, null)'),
        ('select to_jsonb(private.delete_account_cascade(''a1060000-0000-4000-8000-000000000002'', true))'),
        ('select to_jsonb(private.guest_last_activity(''a1060000-0000-4000-8000-000000000002''))'),
        ('select to_jsonb(private.write_system_audit(''guest_cleanup.run'', ''{}''))'),
        ('select to_jsonb(private.guest_retention_days())')
      ) s(sql)
    loop
      v_r2 := pg_temp.call_as(v_row.actor, v_row.sql);
      v_checks := v_checks || pg_temp.mk('T11.' || v_row.actor, 'client role cannot call: ' || v_row.sql,
        not (v_r2->>'ok')::boolean and v_r2->>'state' = '42501', pg_temp.st(v_r2));
    end loop;
    v_checks := v_checks || pg_temp.mk('T11.02', 'G_29 still exists after the client attempts', pg_temp.exists_user(2));
    v_checks := v_checks || pg_temp.mk('T11.03', 'no clean-up function in public',
      not exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                  where n.nspname = 'public' and p.proname ~* '(cleanup|guest|delete_account_cascade|system_audit)'));
    select count(*) into v_n
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and has_function_privilege('authenticated', p.oid, 'EXECUTE')
      and not exists (select 1 from pg_depend d
                      where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e');
    v_checks := v_checks || pg_temp.mk('T11.04', 'exactly 28 public RPCs (A11.0a: + set_profile, check_nickname; A8.5: + 3)', v_n = 28, v_n::text);

    -- =======================================================================
    -- T10: audit, one summary row per call, no personal data
    -- =======================================================================
    v_step := 'T10';
    select count(*) into v_audit_after from private.admin_audit where action like 'guest_cleanup.%';
    v_checks := v_checks || pg_temp.mk('T10.01', 'one audit row per clean-up call',
      v_audit_after - v_audit_before = v_calls, format('%s rows for %s calls', v_audit_after - v_audit_before, v_calls));
    v_checks := v_checks || pg_temp.mk('T10.02', 'audit rows: actor and target null, action dry_run / run',
      not exists (select 1 from (select * from private.admin_audit where action like 'guest_cleanup.%'
                                 order by id desc limit v_calls) a
                  where a.actor_user_id is not null or a.target_id is not null
                     or a.action not in ('guest_cleanup.dry_run', 'guest_cleanup.run')));
    v_checks := v_checks || pg_temp.mk('T10.03', 'dry runs are logged as guest_cleanup.dry_run, real runs as guest_cleanup.run',
      (select count(*) from (select * from private.admin_audit where action like 'guest_cleanup.%'
                             order by id desc limit v_calls) a
       where (a.action = 'guest_cleanup.dry_run') <> (a.detail->>'dry_run')::boolean) = 0);
    v_checks := v_checks || pg_temp.mk('T10.04', 'audit detail has exactly the response keys',
      not exists (select 1 from (select * from private.admin_audit where action like 'guest_cleanup.%'
                                 order by id desc limit v_calls) a
                  where (select array_agg(k order by k) from jsonb_object_keys(a.detail) k) <> c_result_keys));
    v_checks := v_checks || pg_temp.mk('T10.05', 'audit detail contains no account id and no e-mail',
      not exists (select 1 from (select * from private.admin_audit where action like 'guest_cleanup.%'
                                 order by id desc limit v_calls) a
                  where a.detail::text ~* '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}'
                     or a.detail::text ~ '@' or a.detail::text ~* 'a1060000'));

    -- =======================================================================
    -- T13 (cont.): the unscoped entry point, dry run only (deletes nothing)
    -- =======================================================================
    v_step := 'T13b';
    select count(*) into v_n from auth.users;
    v_r := private.cleanup_guest_accounts();
    v_checks := v_checks || pg_temp.mk('T13.06', 'cleanup_guest_accounts() without arguments is a dry run of batch 500',
      (v_r->>'dry_run')::boolean and (v_r->>'batch_size')::int = 500 and not (v_r->>'scoped')::boolean
      and (v_r->>'deleted')::int = 0 and (select count(*) from auth.users) = v_n, v_r::text);

    raise exception using errcode = 'P0001', message = '__a106_done__';
  exception when others then
    if sqlerrm <> '__a106_done__' then
      v_checks := v_checks || pg_temp.mk(v_step, 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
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
      E'A10.6 guest cleanup tests: %s passed, %s failed, 0 skipped. (Intentional error: everything is rolled back.)\n%s',
      v_passed, v_failed, v_report
    );
end;
$do$;

rollback;
