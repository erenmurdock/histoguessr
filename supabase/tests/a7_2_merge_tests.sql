-- A7.2 tests: public.create_merge_ticket() / public.claim_merge_ticket(token)
-- (guest -> existing permanent account game transfer).
--
-- SAFE TO RUN: nothing is kept. Everything runs inside one transaction and the
-- script ALWAYS ends with an intentional error, which rolls back all fixture
-- and test rows. The error message IS the report:
--   "A7.2 merge tests: N passed, 0 failed, 0 skipped ..." -> all good
--   any line starting with FAIL                            -> a rule is missing/wrong
-- Run in Supabase Dashboard -> SQL Editor. Dry run (before db push): paste the
-- two A7.2 migrations right after the first `begin;` line below, then the rest.
--
-- Fixture (inside the transaction): every existing image is set to 'draft';
-- 10 published images: 1-5 in region a72_region (Free Play pool), 6-10 in
-- a72_other. Today's Daily set is created by hand = images 6-10.
--
-- Actors (auth.users rows; is_anonymous is set in the table):
--   G1..G5 guests (anonymous), A, B permanent.
--   G3 acts with a JWT claim is_anonymous=false although the TABLE says
--   anonymous; BL is B with a JWT claim is_anonymous=true although the table
--   says permanent. The table must win in both cases.
--   NOSUB (authenticated without sub), anon, service_role.
--
-- Every scenario block ends with an intentional error (its own changes are
-- rolled back), so each block is self-contained.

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
    when 'G1' then '{"sub":"72000000-0000-4000-8000-000000000001","role":"authenticated","is_anonymous":true}'
    when 'G2' then '{"sub":"72000000-0000-4000-8000-000000000002","role":"authenticated","is_anonymous":true}'
    when 'G3' then '{"sub":"72000000-0000-4000-8000-000000000003","role":"authenticated","is_anonymous":false}'
    when 'G4' then '{"sub":"72000000-0000-4000-8000-000000000004","role":"authenticated","is_anonymous":true}'
    when 'G5' then '{"sub":"72000000-0000-4000-8000-000000000005","role":"authenticated","is_anonymous":true}'
    when 'A' then '{"sub":"72000000-0000-4000-8000-00000000000a","role":"authenticated","is_anonymous":false}'
    when 'B' then '{"sub":"72000000-0000-4000-8000-00000000000b","role":"authenticated","is_anonymous":false}'
    when 'BL' then '{"sub":"72000000-0000-4000-8000-00000000000b","role":"authenticated","is_anonymous":true}'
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

create function pg_temp.img(p_n integer)
returns uuid
language sql
as $f$
  select ('72100000-0000-4000-8000-0000000000' || lpad(p_n::text, 2, '0'))::uuid
$f$;

create function pg_temp.uid(p_who text)
returns uuid
language sql
as $f$
  select case p_who
    when 'A' then '72000000-0000-4000-8000-00000000000a'
    when 'B' then '72000000-0000-4000-8000-00000000000b'
    else '72000000-0000-4000-8000-00000000000' || right(p_who, 1)
  end::uuid
$f$;

-- A fresh ticket token of an actor ('' when the call failed).
create function pg_temp.tok(p_actor text)
returns text
language plpgsql
as $f$
declare
  v_r jsonb;
begin
  v_r := pg_temp.call_as(p_actor, 'select to_jsonb(public.create_merge_ticket())');
  if not (v_r->>'ok')::boolean then
    return '';
  end if;
  return v_r->'resp' #>> '{}';
end;
$f$;

-- Moves a ticket's lifetime into the past (keeps the lifetime check valid).
create function pg_temp.expire(p_token text)
returns void
language sql
as $f$
  update private.merge_tickets
  set created_at = created_at - interval '2 hours', expires_at = expires_at - interval '2 hours'
  where token_hash = sha256(convert_to(p_token, 'utf8'))
$f$;

-- Names of every table (public, private, auth.users) whose rows contain the text.
create function pg_temp.leaks(p_text text)
returns text
language plpgsql
as $f$
declare
  c record;
  v_n bigint;
  v_found text := '';
begin
  for c in
    select cl.oid::regclass::text as rel
    from pg_class cl
    join pg_namespace n on n.oid = cl.relnamespace
    where cl.relkind in ('r', 'p')
      and (n.nspname in ('public', 'private') or (n.nspname = 'auth' and cl.relname = 'users'))
  loop
    execute format('select count(*) from %s t where t::text like %L', c.rel, '%' || p_text || '%') into v_n;
    if v_n > 0 then
      v_found := v_found || c.rel || ' ';
    end if;
  end loop;
  return v_found;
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
  v_t text;
  v_t2 text;
  v_toks text[];
  v_g_free uuid;
  v_g_daily uuid;
  v_g_b uuid;
  v_n_rounds int;
  v_n_guesses int;
  v_errs jsonb[];
  v_e jsonb;
  v_all_same boolean;
  v_i int;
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
      (pg_temp.uid('G1'), 'authenticated', 'authenticated', null, true),
      (pg_temp.uid('G2'), 'authenticated', 'authenticated', null, true),
      (pg_temp.uid('G3'), 'authenticated', 'authenticated', null, true),
      (pg_temp.uid('G4'), 'authenticated', 'authenticated', null, true),
      (pg_temp.uid('G5'), 'authenticated', 'authenticated', null, true),
      (pg_temp.uid('A'), 'authenticated', 'authenticated', 'a7-2-user-a@example.invalid', false),
      (pg_temp.uid('B'), 'authenticated', 'authenticated', 'a7-2-user-b@example.invalid', false);

    v_today := private.daily_date_at(now());

    delete from public.games where mode = 'daily';
    delete from public.daily_challenge_images;
    delete from public.daily_challenges;
    update public.images set status = 'draft' where status <> 'draft';

    insert into public.eras (id, sort_order, is_active) values ('a72_era', 972, true);
    insert into public.regions (id, sort_order, is_active, scoring_scale_km)
    values ('a72_region', 972, true, 200), ('a72_other', 973, true, 200);

    insert into public.images
      (id, kind, status, era_id, region_id, country_code, storage_key, width, height, internal_title,
       ai_check_clothing, ai_check_architecture, ai_check_objects_text)
    select pg_temp.img(n), 'real'::public.image_kind, 'published'::public.image_status, 'a72_era',
           case when n <= 5 then 'a72_region' else 'a72_other' end, 'MM',
           md5('a72-test-img-' || n) || '.webp', 1600, 1000 + n, 'A72 title ' || n,
           false, false, false
    from generate_series(1, 10) n;

    insert into public.image_answers
      (image_id, kind, year_min, year_max, lat, lng, acceptance_radius_km,
       location_label_tr, location_label_en, result_title_tr, result_title_en,
       source_url, author, license)
    select i.id, i.kind, 1873, 1877, 12.3456789, 98.7654321, 7.25,
           'loc tr', 'loc en', 'title tr', 'title en', 'https://example.org/a72', 'A72AUTHOR', 'CC0'
    from public.images i
    where i.id::text like '72100000-0000-4000-8000-%';

    insert into public.image_hints (image_id, position, title_tr, title_en, body_tr, body_en)
    select i.id, p, 'h' || p, 'h' || p, 'b' || p, 'b' || p
    from public.images i
    cross join generate_series(1, 3) p
    where i.id::text like '72100000-0000-4000-8000-%';

    insert into public.daily_challenges (challenge_date) values (v_today);
    insert into public.daily_challenge_images (challenge_date, position, image_id)
    select v_today, n - 5, pg_temp.img(n) from generate_series(6, 10) n;

    set constraints all immediate;
    set constraints all deferred;
  exception when others then
    raise exception 'Fixture error (%): % (%)', v_step, sqlerrm, sqlstate;
  end;

  -- =========================================================================
  -- T1 create_merge_ticket
  -- =========================================================================
  begin
    v_step := 'T1';
    v_t := pg_temp.tok('G1');
    v_checks := v_checks || pg_temp.mk('T1.01', 'a guest gets a 64-hex token', v_t ~ '^[0-9a-f]{64}$', v_t);
    v_checks := v_checks || pg_temp.mk('T1.02', 'exactly one row: sha256(token), source G1, 30 min, unused',
      (select count(*) from private.merge_tickets t
       where t.token_hash = sha256(convert_to(v_t, 'utf8'))
         and t.source_user_id = pg_temp.uid('G1')
         and t.expires_at = t.created_at + interval '30 minutes'
         and t.used_at is null and t.used_by is null) = 1);
    v_checks := v_checks || pg_temp.mk('T1.03', 'the plain token is stored in no table',
      pg_temp.leaks(v_t) = '', pg_temp.leaks(v_t));
    v_t2 := pg_temp.tok('G1');
    v_checks := v_checks || pg_temp.mk('T1.04', 'a second token differs', v_t2 ~ '^[0-9a-f]{64}$' and v_t2 <> v_t);

    v_r := pg_temp.call_as('A', 'select to_jsonb(public.create_merge_ticket())');
    v_checks := v_checks || pg_temp.mk('T1.05', 'a permanent account cannot create a ticket',
      pg_temp.err(v_r) = '55000:not_anonymous', pg_temp.err(v_r));
    v_r := pg_temp.call_as('BL', 'select to_jsonb(public.create_merge_ticket())');
    v_checks := v_checks || pg_temp.mk('T1.06', 'JWT says anonymous, table says permanent: refused (table wins)',
      pg_temp.err(v_r) = '55000:not_anonymous', pg_temp.err(v_r));
    v_t2 := pg_temp.tok('G3');
    v_checks := v_checks || pg_temp.mk('T1.07', 'JWT says permanent, table says anonymous: allowed (table wins)',
      v_t2 ~ '^[0-9a-f]{64}$');
    v_r := pg_temp.call_as('NOSUB', 'select to_jsonb(public.create_merge_ticket())');
    v_checks := v_checks || pg_temp.mk('T1.08', 'authenticated without sub: 42501 not_authenticated',
      pg_temp.err(v_r) = '42501:not_authenticated', pg_temp.err(v_r));
    v_r := pg_temp.call_as('anon', 'select to_jsonb(public.create_merge_ticket())');
    v_checks := v_checks || pg_temp.mk('T1.09', 'anon cannot execute', pg_temp.st(v_r) = '42501', pg_temp.err(v_r));
    v_r := pg_temp.call_as('service_role', 'select to_jsonb(public.create_merge_ticket())');
    v_checks := v_checks || pg_temp.mk('T1.10', 'service_role cannot execute', pg_temp.st(v_r) = '42501', pg_temp.err(v_r));

    -- limit: 5 valid tickets
    v_toks := '{}';
    for v_i in 1..5 loop
      v_toks := v_toks || pg_temp.tok('G2');
    end loop;
    v_checks := v_checks || pg_temp.mk('T1.11', 'five valid tickets for one guest',
      (select count(*) from unnest(v_toks) x where x ~ '^[0-9a-f]{64}$') = 5);
    v_r := pg_temp.call_as('G2', 'select to_jsonb(public.create_merge_ticket())');
    v_checks := v_checks || pg_temp.mk('T1.12', 'the 6th is refused: 55000 too_many_tickets',
      pg_temp.err(v_r) = '55000:too_many_tickets', pg_temp.err(v_r));
    perform pg_temp.expire(v_toks[1]);
    v_t := pg_temp.tok('G2');
    v_checks := v_checks || pg_temp.mk('T1.13', 'an expired ticket does not count: a new one is issued',
      v_t ~ '^[0-9a-f]{64}$');
    v_checks := v_checks || pg_temp.mk('T1.14', 'the expired row was cleaned up (5 rows left)',
      (select count(*) from private.merge_tickets where source_user_id = pg_temp.uid('G2')) = 5);
    v_checks := v_checks || pg_temp.mk('T1.15', 'another guest is not affected by the limit',
      pg_temp.tok('G4') ~ '^[0-9a-f]{64}$');
    raise exception using errcode = 'P0001', message = '__a72_done__';
  exception when others then
    if sqlerrm <> '__a72_done__' then
      v_checks := v_checks || pg_temp.mk('T1', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T2 claim: move, replay, uniform errors, not_permanent
  -- =========================================================================
  begin
    v_step := 'T2';
    -- G1: one open Free Play game (2 rounds) and today's Daily (1 round)
    v_r := pg_temp.call_as('G1', 'select public.create_free_game(null, ''a72_region'', null, 60)');
    v_g_free := (v_r->'resp'->>'game_id')::uuid;
    v_p := pg_temp.play_round('G1', v_g_free, 1875, 12.3456789, 98.7654321);
    v_checks := v_checks || pg_temp.mk('T2.00a', 'G1 free round 1', v_p ? 'submit', v_p::text);
    v_p := pg_temp.play_round('G1', v_g_free, 1880, 13, 99);
    v_checks := v_checks || pg_temp.mk('T2.00b', 'G1 free round 2', v_p ? 'submit', v_p::text);
    v_r := pg_temp.call_as('G1', 'select public.start_daily_game()');
    v_g_daily := (v_r->'resp'->>'game_id')::uuid;
    v_p := pg_temp.play_round('G1', v_g_daily, 1875, 12.3456789, 98.7654321);
    v_checks := v_checks || pg_temp.mk('T2.00c', 'G1 daily round 1', v_p ? 'submit', v_p::text);
    -- B has a game of its own
    v_r := pg_temp.call_as('B', 'select public.create_free_game(null, ''a72_region'', null, 60)');
    v_g_b := (v_r->'resp'->>'game_id')::uuid;
    -- roles stay where they are
    insert into public.user_roles (user_id, role) values (pg_temp.uid('G1'), 'admin');

    select count(*) into v_n_rounds from public.rounds r where r.game_id in (v_g_free, v_g_daily);
    select count(*) into v_n_guesses from public.guesses g
      join public.rounds r on r.id = g.round_id where r.game_id in (v_g_free, v_g_daily);

    v_t := pg_temp.tok('G1');
    v_r := pg_temp.call_as('A', format('select public.claim_merge_ticket(%L)', v_t));
    v_checks := v_checks || pg_temp.mk('T2.01', 'A claims the ticket', pg_temp.err(v_r) = 'ok', pg_temp.err(v_r));
    v_checks := v_checks || pg_temp.mk('T2.02', 'response: exactly moved_games and skipped_daily_dates',
      (select array_agg(k order by k) from jsonb_object_keys(v_r->'resp') k) = array['moved_games', 'skipped_daily_dates'],
      v_r::text);
    v_checks := v_checks || pg_temp.mk('T2.03', '2 games moved, nothing skipped',
      (v_r->'resp'->>'moved_games')::int = 2 and v_r->'resp'->'skipped_daily_dates' = '[]'::jsonb, v_r::text);
    v_checks := v_checks || pg_temp.mk('T2.04', 'both games belong to A now; G1 has none',
      (select count(*) from public.games where id in (v_g_free, v_g_daily) and user_id = pg_temp.uid('A')) = 2
      and (select count(*) from public.games where user_id = pg_temp.uid('G1')) = 0);
    v_checks := v_checks || pg_temp.mk('T2.05', 'rounds and guesses follow the games (same counts)',
      (select count(*) from public.rounds r where r.game_id in (v_g_free, v_g_daily)) = v_n_rounds
      and (select count(*) from public.guesses g join public.rounds r on r.id = g.round_id
           where r.game_id in (v_g_free, v_g_daily)) = v_n_guesses and v_n_rounds >= 3);
    v_checks := v_checks || pg_temp.mk('T2.06', 'the open Free Play game is abandoned (finished_at set)',
      (select status::text || (finished_at is not null)::text from public.games where id = v_g_free) = 'abandonedtrue');
    v_checks := v_checks || pg_temp.mk('T2.07', 'the daily game is still in progress',
      (select status::text from public.games where id = v_g_daily) = 'in_progress');
    v_checks := v_checks || pg_temp.mk('T2.08', 'B''s game is untouched',
      (select user_id from public.games where id = v_g_b) = pg_temp.uid('B'));
    v_checks := v_checks || pg_temp.mk('T2.09', 'user_roles stay with the guest; A gains no role',
      (select count(*) from public.user_roles where user_id = pg_temp.uid('G1')) = 1
      and (select count(*) from public.user_roles where user_id = pg_temp.uid('A')) = 0);
    v_checks := v_checks || pg_temp.mk('T2.10', 'ticket marked used by A',
      (select used_by = pg_temp.uid('A') and used_at is not null from private.merge_tickets
       where token_hash = sha256(convert_to(v_t, 'utf8'))));
    v_checks := v_checks || pg_temp.mk('T2.11', 'guest profile and auth user are kept',
      exists (select 1 from public.profiles where user_id = pg_temp.uid('G1'))
      and exists (select 1 from auth.users where id = pg_temp.uid('G1')));
    v_r := pg_temp.call_as('A', 'select public.get_daily_status()');
    v_checks := v_checks || pg_temp.mk('T2.12', 'A sees the moved daily game in get_daily_status',
      v_r->'resp'->>'status' = 'in_progress' and jsonb_array_length(v_r->'resp'->'rounds') = 1, v_r::text);

    -- replay
    v_r := pg_temp.call_as('A', format('select public.claim_merge_ticket(%L)', v_t));
    v_checks := v_checks || pg_temp.mk('T2.13', 'the same ticket again: P0002 ticket_invalid',
      pg_temp.err(v_r) = 'P0002:ticket_invalid', pg_temp.err(v_r));

    -- uniform errors
    v_errs := '{}';
    v_errs := v_errs || pg_temp.call_as('A', format('select public.claim_merge_ticket(%L)', repeat('ab', 32)));  -- unknown
    v_errs := v_errs || pg_temp.call_as('A', 'select public.claim_merge_ticket(''not-a-token'')');              -- malformed
    v_errs := v_errs || pg_temp.call_as('A', 'select public.claim_merge_ticket(null)');                         -- null
    v_errs := v_errs || pg_temp.call_as('A', 'select public.claim_merge_ticket('''')');                         -- empty
    v_errs := v_errs || pg_temp.call_as('A', format('select public.claim_merge_ticket(%L)', upper(repeat('ab', 32)))); -- upper case
    v_errs := v_errs || pg_temp.call_as('A', format('select public.claim_merge_ticket(%L)', v_t));              -- used
    v_t2 := pg_temp.tok('G4');
    perform pg_temp.expire(v_t2);
    v_errs := v_errs || pg_temp.call_as('A', format('select public.claim_merge_ticket(%L)', v_t2));             -- expired
    insert into private.merge_tickets (token_hash, source_user_id, created_at, expires_at)
    values (sha256(convert_to(repeat('cd', 32), 'utf8')), pg_temp.uid('A'), now(), now() + interval '30 minutes');
    v_errs := v_errs || pg_temp.call_as('A', format('select public.claim_merge_ticket(%L)', repeat('cd', 32)));  -- own
    v_t2 := pg_temp.tok('G5');
    update auth.users set is_anonymous = false where id = pg_temp.uid('G5');
    v_errs := v_errs || pg_temp.call_as('A', format('select public.claim_merge_ticket(%L)', v_t2));             -- source became permanent
    v_all_same := true;
    foreach v_e in array v_errs loop
      if v_e is distinct from v_errs[1] then
        v_all_same := false;
      end if;
    end loop;
    v_checks := v_checks || pg_temp.mk('T2.14', 'unknown/malformed/null/empty/case/used/expired/own/source-permanent: ALL the same error object',
      v_all_same and pg_temp.err(v_errs[1]) = 'P0002:ticket_invalid' and array_length(v_errs, 1) = 9,
      (select string_agg(pg_temp.err(e), ' | ') from unnest(v_errs) e));
    v_checks := v_checks || pg_temp.mk('T2.15', 'failed claims left no game behind',
      (select count(*) from public.games where user_id = pg_temp.uid('A')) = 2);

    -- not permanent
    v_t2 := pg_temp.tok('G2');
    v_r := pg_temp.call_as('G2', format('select public.claim_merge_ticket(%L)', v_t2));
    v_checks := v_checks || pg_temp.mk('T2.16', 'a guest cannot claim: 55000 not_permanent',
      pg_temp.err(v_r) = '55000:not_permanent', pg_temp.err(v_r));
    v_checks := v_checks || pg_temp.mk('T2.17', 'the ticket stays unused after the refused claim',
      (select used_at is null from private.merge_tickets where token_hash = sha256(convert_to(v_t2, 'utf8'))));
    v_r := pg_temp.call_as('G3', format('select public.claim_merge_ticket(%L)', v_t2));
    v_checks := v_checks || pg_temp.mk('T2.18', 'JWT says permanent, table says anonymous: claim refused (table wins)',
      pg_temp.err(v_r) = '55000:not_permanent', pg_temp.err(v_r));
    v_r := pg_temp.call_as('BL', format('select public.claim_merge_ticket(%L)', v_t2));
    v_checks := v_checks || pg_temp.mk('T2.19', 'JWT says anonymous, table says permanent: claim works (table wins)',
      pg_temp.err(v_r) = 'ok' and (v_r->'resp'->>'moved_games')::int = 0, pg_temp.err(v_r));

    v_r := pg_temp.call_as('NOSUB', format('select public.claim_merge_ticket(%L)', v_t2));
    v_checks := v_checks || pg_temp.mk('T2.20', 'authenticated without sub: 42501 not_authenticated',
      pg_temp.err(v_r) = '42501:not_authenticated', pg_temp.err(v_r));
    v_r := pg_temp.call_as('anon', format('select public.claim_merge_ticket(%L)', v_t2));
    v_checks := v_checks || pg_temp.mk('T2.21', 'anon cannot execute', pg_temp.st(v_r) = '42501', pg_temp.err(v_r));
    v_r := pg_temp.call_as('service_role', format('select public.claim_merge_ticket(%L)', v_t2));
    v_checks := v_checks || pg_temp.mk('T2.22', 'service_role cannot execute', pg_temp.st(v_r) = '42501', pg_temp.err(v_r));
    raise exception using errcode = 'P0001', message = '__a72_done__';
  exception when others then
    if sqlerrm <> '__a72_done__' then
      v_checks := v_checks || pg_temp.mk('T2', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T3 daily conflict
  -- =========================================================================
  begin
    v_step := 'T3';
    -- A plays today's Daily itself
    v_r := pg_temp.call_as('A', 'select public.start_daily_game()');
    v_g_daily := (v_r->'resp'->>'game_id')::uuid;
    -- G3 (guest) also has today's Daily and an open Free Play game
    v_r := pg_temp.call_as('G3', 'select public.start_daily_game()');
    v_g_b := (v_r->'resp'->>'game_id')::uuid;
    v_p := pg_temp.play_round('G3', v_g_b, 1875, 12.3456789, 98.7654321);
    v_checks := v_checks || pg_temp.mk('T3.00', 'G3 daily round 1', v_p ? 'submit', v_p::text);
    v_r := pg_temp.call_as('G3', 'select public.create_free_game(null, ''a72_region'', null, null)');
    v_g_free := (v_r->'resp'->>'game_id')::uuid;
    v_checks := v_checks || pg_temp.mk('T3.01', 'fixture: A daily and G3 daily are different games',
      v_g_daily <> v_g_b and (select count(*) from public.games where mode = 'daily') = 2);

    v_t := pg_temp.tok('G3');
    v_r := pg_temp.call_as('A', format('select public.claim_merge_ticket(%L)', v_t));
    v_checks := v_checks || pg_temp.mk('T3.02', 'claim succeeds', pg_temp.err(v_r) = 'ok', pg_temp.err(v_r));
    v_checks := v_checks || pg_temp.mk('T3.03', 'only the Free Play game moved',
      (v_r->'resp'->>'moved_games')::int = 1, v_r::text);
    v_checks := v_checks || pg_temp.mk('T3.04', 'the clashing date is listed',
      v_r->'resp'->'skipped_daily_dates' = to_jsonb(array[private.daily_date_at(now())]), v_r::text);
    v_checks := v_checks || pg_temp.mk('T3.05', 'G3''s daily game stays with G3, A''s own daily is unchanged',
      (select user_id from public.games where id = v_g_b) = pg_temp.uid('G3')
      and (select user_id from public.games where id = v_g_daily) = pg_temp.uid('A')
      and (select count(*) from public.games where user_id = pg_temp.uid('A') and mode = 'daily') = 1);
    v_checks := v_checks || pg_temp.mk('T3.06', 'the moved Free Play game is abandoned and belongs to A',
      (select user_id = pg_temp.uid('A') and status = 'abandoned' from public.games where id = v_g_free));
    v_checks := v_checks || pg_temp.mk('T3.07', 'ticket is used even with a skipped date',
      (select used_by = pg_temp.uid('A') from private.merge_tickets where token_hash = sha256(convert_to(v_t, 'utf8'))));
    raise exception using errcode = 'P0001', message = '__a72_done__';
  exception when others then
    if sqlerrm <> '__a72_done__' then
      v_checks := v_checks || pg_temp.mk('T3', 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- =========================================================================
  -- T4 catalog: properties, privileges, table closed to clients
  -- =========================================================================
  begin
    v_step := 'T4';
    v_checks := v_checks || pg_temp.mk('T4.01', 'both RPCs: SECURITY DEFINER, search_path empty, not strict, owner postgres',
      (select count(*) from pg_proc p
       where p.oid in ('public.create_merge_ticket()'::regprocedure, 'public.claim_merge_ticket(text)'::regprocedure)
         and p.prosecdef and not p.proisstrict and 'search_path=""' = any (p.proconfig)
         and pg_get_userbyid(p.proowner) = 'postgres') = 2);
    v_checks := v_checks || pg_temp.mk('T4.02', 'return types: text and jsonb',
      (select p.prorettype from pg_proc p where p.oid = 'public.create_merge_ticket()'::regprocedure) = 'text'::regtype
      and (select p.prorettype from pg_proc p where p.oid = 'public.claim_merge_ticket(text)'::regprocedure) = 'jsonb'::regtype);
    v_checks := v_checks || pg_temp.mk('T4.03', 'EXECUTE: authenticated yes; anon, service_role no',
      has_function_privilege('authenticated', 'public.create_merge_ticket()', 'EXECUTE')
      and has_function_privilege('authenticated', 'public.claim_merge_ticket(text)', 'EXECUTE')
      and not has_function_privilege('anon', 'public.create_merge_ticket()', 'EXECUTE')
      and not has_function_privilege('anon', 'public.claim_merge_ticket(text)', 'EXECUTE')
      and not has_function_privilege('service_role', 'public.create_merge_ticket()', 'EXECUTE')
      and not has_function_privilege('service_role', 'public.claim_merge_ticket(text)', 'EXECUTE'));
    v_checks := v_checks || pg_temp.mk('T4.04', 'merge_tickets: RLS on, no policy, no client privilege, schema closed',
      (select cl.relrowsecurity from pg_class cl where cl.oid = 'private.merge_tickets'::regclass)
      and not exists (select 1 from pg_policies where schemaname = 'private')
      and not has_table_privilege('authenticated', 'private.merge_tickets', 'SELECT')
      and not has_table_privilege('anon', 'private.merge_tickets', 'SELECT')
      and not has_table_privilege('service_role', 'private.merge_tickets', 'SELECT')
      and not has_schema_privilege('authenticated', 'private', 'USAGE'));
    v_checks := v_checks || pg_temp.mk('T4.05', 'a client cannot read the ticket table',
      pg_temp.st(pg_temp.call_as('A', 'select to_jsonb(count(*)) from private.merge_tickets')) = '42501');
    v_checks := v_checks || pg_temp.mk('T4.06', 'no new client table access: still 9 policies in public',
      (select count(*) from pg_policies where schemaname = 'public') = 9);
    raise exception using errcode = 'P0001', message = '__a72_done__';
  exception when others then
    if sqlerrm <> '__a72_done__' then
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
      E'A7.2 merge tests: %s passed, %s failed, 0 skipped. (Intentional error: everything is rolled back.)\n%s',
      v_passed, v_failed, v_report
    );
end;
$do$;

rollback;
