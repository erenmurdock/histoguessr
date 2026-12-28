-- A13.3 tests: the room mode meets the rest of the game (copies of finished
-- games, profile, export, guest transfer, account deletion, guest activity,
-- photo lock, clean-up).
--
-- SAFE TO RUN: nothing is kept. Everything runs inside one transaction and the
-- script ALWAYS ends with an intentional error, which rolls back all fixture
-- and test rows. The error message IS the report:
--   "A13.3 room links tests: N passed, 0 failed, 0 skipped ..." -> all good
--   any line starting with FAIL                                 -> a rule is missing/wrong
-- Run in Supabase Dashboard -> SQL Editor. Dry run (before db push): see
-- supabase/tests/README.md, "A13.3 kuru deneme ve test sırası". pg_cron is not
-- needed here (a13_3_cron_tests.sql covers the job).
--
-- Actors: G1..G13 guests, M1..M6 members, ADM = M6 with aal2 (admin in T7).
-- Time: pg_temp.pass() / shift() move the stored stamps back. What needs two
-- real connections is in a13_3_room_race.py (local only).

begin;

create temp table t_checks (n serial, id text, label text, ok boolean, info text) on commit drop;
create temp table t_log (n serial, actor text, call text, res jsonb) on commit drop;

create function pg_temp.uid(p_who text)
returns uuid
language sql
as $f$
  select case
    when p_who ~ '^G[0-9]+$' then ('13300000-0000-4000-8000-0000000001' || lpad(substr(p_who, 2), 2, '0'))::uuid
    when p_who ~ '^M[0-9]+$' then ('13300000-0000-4000-8000-0000000002' || lpad(substr(p_who, 2), 2, '0'))::uuid
    when p_who = 'X' then '13300000-0000-4000-8000-0000000009ff'::uuid
  end
$f$;

create function pg_temp.claims(p_actor text)
returns text
language sql
as $f$
  select case
    when pg_temp.uid(p_actor) is not null then jsonb_build_object(
      'sub', pg_temp.uid(p_actor), 'role', 'authenticated', 'is_anonymous', p_actor like 'G%', 'aal', 'aal1')
    when p_actor = 'ADM' then jsonb_build_object('sub', pg_temp.uid('M6'), 'role', 'authenticated', 'is_anonymous', false, 'aal', 'aal2')
    when p_actor = 'NOSUB' then jsonb_build_object('role', 'authenticated')
    when p_actor = 'NONE' then null
    else jsonb_build_object('role', p_actor)
  end::text
$f$;

-- Runs p_sql (must return one jsonb value) as the client role of p_actor and
-- keeps every answer for the leak scan at the end.
create function pg_temp.call_as(p_actor text, p_sql text)
returns jsonb
language plpgsql
as $f$
declare
  v_role text := case when p_actor in ('anon', 'service_role') then p_actor else 'authenticated' end;
  v_res jsonb;
  v_detail text;
  v_hint text;
begin
  perform set_config('request.jwt.claims', coalesce(pg_temp.claims(p_actor), ''), true);
  begin
    execute format('set local role %I', v_role);
    execute p_sql into v_res;
    set local role none;
    v_res := jsonb_build_object('ok', true, 'resp', v_res);
  exception when others then
    get stacked diagnostics v_detail = pg_exception_detail, v_hint = pg_exception_hint;
    set local role none;
    v_res := jsonb_build_object('ok', false, 'state', sqlstate, 'msg', sqlerrm,
                                'detail', coalesce(v_detail, ''), 'hint', coalesce(v_hint, ''));
  end;
  insert into t_log (actor, call, res) values (p_actor, p_sql, v_res);
  return v_res;
end;
$f$;

-- The status of an answer, or 'SQLSTATE:message' of an error.
create function pg_temp.s(p_r jsonb)
returns text
language sql
as $f$
  select case when (p_r->>'ok')::boolean then coalesce(p_r->'resp'->>'status', 'no status')
         else (p_r->>'state') || ':' || (p_r->>'msg')
              || case when p_r->>'detail' <> '' or p_r->>'hint' <> '' then ' [detail/hint present]' else '' end
         end
$f$;

create function pg_temp.chk(p_id text, p_label text, p_ok boolean, p_info text default '')
returns void
language sql
as $f$
  insert into t_checks (id, label, ok, info) values (p_id, p_label, coalesce(p_ok, false), coalesce(p_info, 'null'))
$f$;

create function pg_temp.eq(p_id text, p_label text, p_got text, p_want text)
returns void
language sql
as $f$
  select pg_temp.chk(p_id, p_label, p_got is not distinct from p_want, format('got %s, want %s', p_got, p_want))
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

-- ---- the RPCs --------------------------------------------------------------
create function pg_temp.mkroom(p_actor text, p_leave boolean default false)
returns jsonb
language sql
as $f$
  select pg_temp.call_as(p_actor, format('select public.create_room(p_leave_current => %L)', p_leave))
$f$;

create function pg_temp.enter(p_actor text, p_code text, p_leave boolean default false)
returns jsonb
language sql
as $f$
  select pg_temp.call_as(p_actor, format('select public.join_room(%L, %L)', p_code, p_leave))
$f$;

create function pg_temp.state(p_actor text, p_room uuid, p_known integer default null)
returns jsonb
language sql
as $f$
  select pg_temp.call_as(p_actor, format('select public.get_room_state(%L, %L)', p_room, p_known))
$f$;

create function pg_temp.leave(p_actor text, p_room uuid)
returns jsonb
language sql
as $f$
  select pg_temp.call_as(p_actor, format('select public.leave_room(%L)', p_room))
$f$;

create function pg_temp.rid(p_r jsonb)
returns uuid
language sql
as $f$
  select (p_r->'resp'->'room'->>'room_id')::uuid
$f$;

create function pg_temp.code(p_room uuid)
returns text
language sql
as $f$
  select code from private.rooms where id = p_room
$f$;

create function pg_temp.pl(p_room uuid, p_who text)
returns private.room_players
language sql
as $f$
  select p from private.room_players p where p.room_id = p_room and p.user_id = pg_temp.uid(p_who)
$f$;

create function pg_temp.ver(p_room uuid)
returns integer
language sql
as $f$
  select version from private.rooms where id = p_room
$f$;

create function pg_temp.active(p_room uuid)
returns integer
language sql
as $f$
  select count(*)::integer from private.room_players where room_id = p_room and left_at is null
$f$;

-- ---- the game ---------------------------------------------------------------
create function pg_temp.img(p_n integer)
returns uuid
language sql
as $f$
  select ('a1330000-0000-4000-8000-0000000001' || lpad(p_n::text, 2, '0'))::uuid
$f$;

-- a room of p_who[1] with the others inside
create function pg_temp.mk(p_who text[], p_era text default 'a133_a', p_region text default null, p_seconds integer default 60)
returns uuid
language plpgsql
as $f$
declare
  v uuid;
begin
  v := pg_temp.rid(pg_temp.call_as(p_who[1], format('select public.create_room(array[%L], %L, null, %L, true)',
                                                    p_era, p_region, p_seconds)));
  for i in 2..cardinality(p_who) loop
    perform pg_temp.enter(p_who[i], pg_temp.code(v), true);
  end loop;
  return v;
end;
$f$;

create function pg_temp.start(p_actor text, p_room uuid)
returns jsonb
language sql
as $f$
  select pg_temp.call_as(p_actor, format('select public.start_room(%L)', p_room))
$f$;

create function pg_temp.guess(p_actor text, p_room uuid, p_round integer, p_year integer default -7000,
                              p_lat double precision default 13, p_lng double precision default 99)
returns jsonb
language sql
as $f$
  select pg_temp.call_as(p_actor, format('select public.submit_room_guess(%L, %L, %L, %L, %L)', p_room, p_round, p_year, p_lat, p_lng))
$f$;

create function pg_temp.reopen(p_actor text, p_room uuid)
returns jsonb
language sql
as $f$
  select pg_temp.call_as(p_actor, format('select public.reopen_room(%L)', p_room))
$f$;

create function pg_temp.room(p_room uuid)
returns private.rooms
language sql
as $f$
  select r from private.rooms r where r.id = p_room
$f$;

create function pg_temp.game(p_room uuid)
returns uuid
language sql
as $f$
  select g.id from private.room_games g join private.rooms r on r.id = g.room_id and r.game_no = g.game_no where r.id = p_room
$f$;

create function pg_temp.rd(p_room uuid, p_n integer)
returns private.room_rounds
language sql
as $f$
  select rr from private.room_rounds rr where rr.game_id = pg_temp.game(p_room) and rr.round_number = p_n
$f$;

-- everything in this room happened p_by earlier
create function pg_temp.shift(p_room uuid, p_by interval)
returns void
language plpgsql
as $f$
begin
  update private.rooms set created_at = created_at - p_by, last_activity_at = last_activity_at - p_by,
    phase_ends_at = phase_ends_at - p_by where id = p_room;
  update private.room_players set joined_at = joined_at - p_by, last_seen_at = last_seen_at - p_by, left_at = left_at - p_by
  where room_id = p_room;
  update private.room_guesses gu set submitted_at = submitted_at - p_by
  from private.room_rounds rr join private.room_games g on g.id = rr.game_id
  where gu.round_id = rr.id and g.room_id = p_room;
  update private.room_rounds rr set started_at = rr.started_at - p_by, deadline_at = rr.deadline_at - p_by, closed_at = rr.closed_at - p_by
  from private.room_games g where g.id = rr.game_id and g.room_id = p_room;
  update private.room_game_players gp set left_at = gp.left_at - p_by
  from private.room_games g where g.id = gp.game_id and g.room_id = p_room;
  update private.room_games set started_at = started_at - p_by, finished_at = finished_at - p_by where room_id = p_room;
end;
$f$;

-- p_seconds go by while the pages of p_open are open (they ask every 5 s)
create function pg_temp.pass(p_room uuid, p_seconds numeric, p_open text[] default '{}')
returns void
language plpgsql
as $f$
declare
  v_left numeric := p_seconds;
  v_step numeric;
  v_who text;
begin
  while v_left > 0 loop
    v_step := case when cardinality(p_open) = 0 then v_left else least(v_left, 5) end;
    perform pg_temp.shift(p_room, make_interval(secs => v_step::double precision));
    foreach v_who in array p_open loop
      perform pg_temp.state(v_who, p_room);
    end loop;
    v_left := v_left - v_step;
  end loop;
end;
$f$;

-- start and wait for the first photo
create function pg_temp.go(p_room uuid, p_open text[])
returns void
language plpgsql
as $f$
begin
  perform pg_temp.start(p_open[1], p_room);
  perform pg_temp.pass(p_room, 3.01, p_open);
end;
$f$;

create function pg_temp.g(p_r jsonb)
returns jsonb
language sql
as $f$
  select p_r->'resp'->'game'
$f$;

create function pg_temp.phase(p_room uuid)
returns text
language sql
as $f$
  select r.phase || case when r.phase in ('playing', 'result')
         then ' ' || (select max(rr.round_number) from private.room_rounds rr
                      where rr.game_id = pg_temp.game(p_room) and rr.started_at is not null) else '' end
  from private.rooms r where r.id = p_room
$f$;

create function pg_temp.reset()
returns void
language sql
as $f$
  delete from private.rooms;
  delete from private.room_attempts;
$f$;

-- Any trace of an answer (every fixture photo carries these marks).
create function pg_temp.leaks(p_text text)
returns boolean
language sql immutable
as $f$
  select p_text ~ 'A133SECRET|A133STORY|A133HINT|A133PROMPT|A133INTERNAL|12\.345678|98\.765432|(-7391|-7387)(?![0-9a-f-])'
$f$;

-- ---- fixtures ---------------------------------------------------------------
do $do$
begin
  -- The rooms of real people are hidden from the tests, and come back with the
  -- rollback.
  perform pg_temp.reset();
  insert into auth.users (id, aud, role, email, is_anonymous, last_sign_in_at)
  select pg_temp.uid('G' || i), 'authenticated', 'authenticated', null, true, now() from generate_series(1, 13) i
  union all
  select pg_temp.uid('M' || i), 'authenticated', 'authenticated', 'a13-3-m' || i || '@example.invalid', false, now()
  from generate_series(1, 6) i;
  insert into public.eras (id, sort_order, is_active)
  select 'a133_' || e, 9300 + ord, true from unnest(array['a', 'b', 'c', 'd', 'z']) with ordinality x(e, ord);
  insert into public.regions (id, sort_order, is_active, scoring_scale_km) values ('a133_region', 9133, true, 200);

  -- a: 1-12, b: 13-22, c: 23-26 (only 4), d: 27-35, z: 36-40 (the daily set)
  insert into public.images (id, kind, status, era_id, region_id, country_code, storage_key, width, height, internal_title)
  select pg_temp.img(n), 'real', 'published',
         case when n <= 12 then 'a133_a' when n <= 22 then 'a133_b' when n <= 26 then 'a133_c' when n <= 35 then 'a133_d' else 'a133_z' end,
         'a133_region', 'MM', md5('a133-test-img-' || n) || '.webp', 1600, 1000 + n, 'A133INTERNAL ' || n
  from generate_series(1, 40) n;
  insert into public.image_answers
    (image_id, kind, year_min, year_max, lat, lng, acceptance_radius_km, location_label_tr, location_label_en,
     result_title_tr, result_title_en, source_url, author, license, story_tr, story_en, story_source_url, theme_tags)
  select pg_temp.img(n), 'real', -7391, -7387, 12.345678, 98.765432, 7.25, 'A133SECRET yer', 'A133SECRET place',
         'A133SECRET baslik ' || n, 'A133SECRET title ' || n, 'https://example.org/A133SECRET/' || n, 'A133SECRET author', 'CC0',
         'A133STORY tr ' || n, 'A133STORY en ' || n, 'https://example.org/A133STORY/' || n, array['a133tag']
  from generate_series(1, 40) n;
  insert into public.image_hints (image_id, position, title_tr, title_en, body_tr, body_en)
  select pg_temp.img(n), p, 'A133HINT', 'A133HINT', 'A133HINT', 'A133HINT' from generate_series(1, 40) n cross join generate_series(1, 3) p;
  -- Today's set: the real one, or photos of era z.
  if not exists (select 1 from public.daily_challenges where challenge_date = private.daily_date_at(now())) then
    insert into public.daily_challenges (challenge_date) values (private.daily_date_at(now()));
    insert into public.daily_challenge_images (challenge_date, position, image_id)
    select private.daily_date_at(now()), n, pg_temp.img(35 + n) from generate_series(1, 5) n;
  end if;
  set constraints all immediate;
  set constraints all deferred;
end;
$do$;

-- ---- A13.3 helpers ----------------------------------------------------------
-- time goes by to the end of the phase, whatever the machine needed so far
create function pg_temp.nxt(p_room uuid, p_open text[])
returns void
language sql
as $f$
  select pg_temp.pass(p_room, greatest(extract(epoch from r.phase_ends_at - clock_timestamp()), 0)::numeric + 0.01, p_open)
  from private.rooms r where r.id = p_room
$f$;

-- Everybody in p_who guesses in rounds p_from..p_to; ends on the next photo,
-- or on the final screen after round 5.
create function pg_temp.play(p_room uuid, p_who text[], p_from integer default 1, p_to integer default 5)
returns void
language plpgsql
as $f$
begin
  for i in p_from..p_to loop
    for j in 1..cardinality(p_who) loop
      perform pg_temp.guess(p_who[j], p_room, i, -7389 + i * j * 7, 12 + 0.3 * i * j, 98 + 0.2 * j);
    end loop;
    perform pg_temp.nxt(p_room, p_who);
  end loop;
end;
$f$;

-- the copies of one person, oldest first
create function pg_temp.copies(p_who text)
returns uuid[]
language sql
as $f$
  select coalesce(array_agg(g.id order by g.finished_at, g.id), '{}') from public.games g
  where g.user_id = pg_temp.uid(p_who) and g.is_room
$f$;

-- "M1:1 M2:0": how many copies each of them has
create function pg_temp.ncopies(p_who text[])
returns text
language sql
as $f$
  select string_agg(w || ':' || cardinality(pg_temp.copies(w)), ' ' order by n) from unnest(p_who) with ordinality x(w, n)
$f$;

-- What differs between a copy and the room game; '' = nothing. pass() may have
-- moved the room (never the copy) by a moment since: one offset for all times.
create function pg_temp.diff(p_copy uuid, p_room uuid, p_who text, p_game_no integer default null)
returns text
language sql
as $f$
  with g as (select x.* from private.room_games x join private.rooms r on r.id = x.room_id
             where r.id = p_room and x.game_no = coalesce(p_game_no, r.game_no)),
  o as (select coalesce((select c.finished_at from public.games c where c.id = p_copy) - g.finished_at, interval '0') as d from g),
  want as (
    select rr.round_number, rr.image_id, rr.started_at + o.d, rr.deadline_at + o.d, gu.guessed_year, gu.guessed_lat, gu.guessed_lng,
           gu.year_score, gu.location_score, gu.round_score, gu.distance_km, gu.timed_out, gu.submitted_at + o.d
    from g cross join o join private.room_rounds rr on rr.game_id = g.id
    left join private.room_guesses gu on gu.round_id = rr.id and gu.player_id = (pg_temp.pl(p_room, p_who)).id),
  got as (
    select ro.round_number, ro.image_id, ro.started_at, ro.deadline_at, gs.guessed_year, gs.guessed_lat, gs.guessed_lng,
           gs.year_score, gs.location_score, gs.round_score, gs.distance_km, gs.timed_out, gs.submitted_at
    from public.rounds ro left join public.guesses gs on gs.round_id = ro.id
    where ro.game_id = p_copy and ro.hints_revealed = 0 and gs.hints_used = 0)
  select concat_ws('; ',
    (select 'rounds differ: ' || count(*) from ((select * from want except select * from got)
                                                union all (select * from got except select * from want)) d having count(*) > 0),
    (select 'not 5 rounds' where (select count(*) from got) <> 5),
    (select 'moved by ' || o.d from o where p_game_no is null and o.d not between interval '0' and interval '6 seconds'),
    (select 'game row differs' from public.games c, g, o
     where c.id = p_copy
       and not (c.user_id = pg_temp.uid(p_who) and c.mode = 'free' and c.status = 'completed' and c.is_room and c.daily_date is null
                and c.started_at = g.started_at + o.d and c.updated_at = c.finished_at
                and c.filter_region_id is not distinct from g.filter_region_id and c.filter_kind is not distinct from g.filter_kind
                and c.round_time_limit_seconds = g.round_time_limit_seconds
                and c.total_score = (select sum(round_score) from want)
                and (select array_agg(f.era_id order by f.era_id) from public.game_era_filters f where f.game_id = c.id)
                    is not distinct from (select array_agg(e order by e) from unnest(g.filter_era_ids) e))),
    (select 'no copy' where not exists (select 1 from public.games c where c.id = p_copy)))
$f$;

create function pg_temp.clean(p_room uuid default null, p_batch integer default 100)
returns jsonb
language sql
as $f$
  select private.cleanup_rooms(p_batch, case when p_room is not null then array[p_room] end)
$f$;

create function pg_temp.n(p_j jsonb, p_keys text)
returns text
language sql
as $f$
  select string_agg(k || '=' || (p_j->>k), ' ' order by o) from unnest(string_to_array(p_keys, ',')) with ordinality x(k, o)
$f$;

create function pg_temp.audits()
returns integer
language sql
as $f$
  select count(*)::integer from private.admin_audit where action = 'room_cleanup.problem'
$f$;

-- ===========================================================================
-- T1. End to end: 3 people, 3 copies, same numbers everywhere
-- ===========================================================================
do $do$
declare
  v_a uuid;
  v_who text[] := array['M1', 'M2', 'M3'];
  w text;
  v_c uuid;
  v_state jsonb;
  v_r jsonb;
  v_o jsonb;
  v_free uuid;
  v_total integer;
  v_bad text := '';
  v_n integer;
begin
  v_free := (pg_temp.call_as('M1', 'select public.create_free_game(array[''a133_b''], null, null, 60)')->'resp'->>'game_id')::uuid;
  perform pg_temp.call_as('M1', format('select public.start_round(%L)', v_free));
  v_a := pg_temp.mk(v_who, 'a133_a', 'a133_region');
  perform pg_temp.go(v_a, v_who);
  perform pg_temp.play(v_a, v_who, 1, 2);
  -- M3 lets round 3 pass
  perform pg_temp.guess('M1', v_a, 3);
  perform pg_temp.guess('M2', v_a, 3, -7380, 12.5, 98);
  perform pg_temp.nxt(v_a, v_who);
  perform pg_temp.nxt(v_a, v_who);
  perform pg_temp.play(v_a, v_who, 4, 4);
  for i in 1..3 loop perform pg_temp.guess(v_who[i], v_a, 5, -7389, 12 + i, 98); end loop;
  perform pg_temp.eq('T1.01', 'on the last result screen nothing is copied yet', pg_temp.phase(v_a) || ' ' || pg_temp.ncopies(v_who), 'result 5 M1:0 M2:0 M3:0');
  v_r := pg_temp.call_as('M1', 'select public.export_my_data()')->'resp';
  perform pg_temp.chk('T1.02', 'the export of a player in a running room shows no trace of it',
    (select count(*) = 1 and bool_and(e->>'id' = v_free::text and not (e->>'is_room')::boolean) from jsonb_array_elements(v_r->'games') e), v_r->>'games');
  perform pg_temp.nxt(v_a, v_who);
  perform pg_temp.eq('T1.03', 'finished: one copy each, in the same request', pg_temp.phase(v_a) || ' ' || pg_temp.ncopies(v_who), 'finished M1:1 M2:1 M3:1');

  v_state := pg_temp.g(pg_temp.state('M2', v_a));
  foreach w in array v_who loop
    v_c := (pg_temp.copies(w))[1];
    select total_score into v_total from public.games where id = v_c;
    perform pg_temp.eq('T1.04.' || w, w || ': every round, guess, score, time and setting as in the room', pg_temp.diff(v_c, v_a, w), '');
    perform pg_temp.eq('T1.05.' || w, w || ': the total is the one on the final screen of the room', v_total::text,
      (select e->>'total_score' from jsonb_array_elements(v_state->'standings') e where (e->>'seat')::int = (pg_temp.pl(v_a, w)).seat));
    v_r := pg_temp.call_as(w, format('select public.get_game_summary(%L)', v_c))->'resp';
    perform pg_temp.chk('T1.06.' || w, w || ': get_game_summary: finished free game, 5 rounds, answers, no penalty, same points',
      v_r->'game'->>'mode' = 'free' and (v_r->'game'->>'total_score')::int = v_total and jsonb_array_length(v_r->'rounds') = 5
      and (select sum((e->'score'->>'round_score')::int) = v_total and sum((e->'score'->>'hint_penalty')::int) = 0
             and bool_and(e->'answer'->>'result_title_tr' like 'A133SECRET%') and bool_and(e->'story'->>'story_tr' like 'A133STORY%')
           from jsonb_array_elements(v_r->'rounds') e)
      and (select count(*) from jsonb_array_elements(v_r->'rounds') e where (e->>'timed_out')::boolean) = case when w = 'M3' then 1 else 0 end, v_r::text);
    v_o := pg_temp.call_as(w, 'select public.get_profile_overview()')->'resp';
    perform pg_temp.chk('T1.07.' || w, w || ': profile: 1 game, average = best = total, no daily streak, 5 rounds in the era',
      v_o->'stats' = jsonb_build_object('games_played', 1, 'average_score', v_total, 'best_score', v_total, 'daily_streak', 0)
      and (select (e->>'rounds')::int = 5 and (e->>'average_round_score')::int = round(v_total / 5.0)
           from jsonb_array_elements(v_o->'eras') e where e->>'era_id' = 'a133_a'), v_o::text);
    perform pg_temp.chk('T1.08.' || w, w || ': profile: the recent game says is_room and carries the filters of the room',
      jsonb_array_length(v_o->'recent') = 1 and v_o->'recent'->0->>'game_id' = v_c::text and (v_o->'recent'->0->'is_room') = 'true'
      and v_o->'recent'->0->'filters' = '{"era_ids": ["a133_a"], "region_id": "a133_region", "kind": null}', v_o->>'recent');
    perform pg_temp.eq('T1.09.' || w, w || ': resume_game: completed', pg_temp.call_as(w, format('select public.resume_game(%L)', v_c))->'resp'->>'state', 'completed');
    perform pg_temp.eq('T1.10.' || w, w || ': start_round: finished', pg_temp.s(pg_temp.call_as(w, format('select public.start_round(%L)', v_c))), '55000:game_finished');
  end loop;
  perform pg_temp.chk('T1.11', 'the three totals are different (the comparison means something)',
    (select count(distinct total_score) = 3 from public.games where is_room and user_id in (select pg_temp.uid(x) from unnest(v_who) x)));
  perform pg_temp.eq('T1.12', 'somebody else''s copy: not found', pg_temp.s(pg_temp.call_as('M2', format('select public.get_game_summary(%L)', (pg_temp.copies('M1'))[1]))), 'P0002:game_not_found');
  v_r := pg_temp.call_as('M1', 'select jsonb_agg(jsonb_build_object(''id'', id, ''is_room'', is_room) order by is_room) from public.games')->'resp';
  perform pg_temp.eq('T1.13', 'REST: a player reads is_room of the own games only', v_r::text,
    jsonb_build_array(jsonb_build_object('id', v_free, 'is_room', false), jsonb_build_object('id', (pg_temp.copies('M1'))[1], 'is_room', true))::text);
  v_r := pg_temp.call_as('M1', 'select public.export_my_data()')->'resp';
  perform pg_temp.chk('T1.14', 'export: is_room on every game, answers only for the finished copy',
    (select count(*) = 2 and bool_and(case when (e->>'is_room')::boolean then e->'rounds'->0->'answer'->>'year_min' = '-7391'
                                      else e->'rounds'->0->>'answer' is null end) from jsonb_array_elements(v_r->'games') e), left(v_r->>'games', 400));
  perform pg_temp.eq('T1.15', 'the open Free Play game of M1 is still open',
    (select status::text from public.games where id = v_free)
    || ' ' || coalesce((pg_temp.call_as('M1', format('select public.resume_game(%L)', v_free))->'resp'->>'state'), '?'), 'in_progress open');
  select g.id into v_c from private.room_games g where g.room_id = v_a;
  v_n := private.room_copy_results(v_c);
  perform pg_temp.state('M1', v_a);
  perform pg_temp.clean(v_a);
  perform pg_temp.eq('T1.16', 'writing again, asking again and cleaning up add nothing', v_n || ' ' || pg_temp.ncopies(v_who), '0 M1:1 M2:1 M3:1');
  v_r := pg_temp.call_as('M1', 'select public.create_free_game()');
  perform pg_temp.eq('T1.17', 'a new Free Play game does not touch the copy', pg_temp.s(v_r) || ' ' || (select status::text from public.games where id = (pg_temp.copies('M1'))[1])
    || ' ' || (select status::text from public.games where id = v_free), 'in_progress completed abandoned');
end;
$do$;

-- ===========================================================================
-- T2. The second game, other settings, a late copy
-- ===========================================================================
do $do$
declare
  v_a uuid;
  v_who text[] := array['M1', 'M2'];
  v_c uuid[];
  v_r jsonb;
  v_lim integer;
begin
  delete from public.games where is_room;
  perform pg_temp.reset();
  v_a := pg_temp.mk(v_who, 'a133_a', 'a133_region');
  perform pg_temp.go(v_a, v_who);
  perform pg_temp.play(v_a, v_who);
  perform pg_temp.reopen('M1', v_a);
  perform pg_temp.call_as('M1', format('select public.update_room_settings(%L, array[''a133_b'', ''a133_d''], null, ''real'', 30)', v_a));
  perform pg_temp.go(v_a, v_who);
  perform pg_temp.play(v_a, v_who);
  v_c := pg_temp.copies('M1');
  perform pg_temp.eq('T2.01', 'two games in one room: two copies each', pg_temp.ncopies(v_who), 'M1:2 M2:2');
  perform pg_temp.eq('T2.02', 'the first copy: rounds and settings of game 1', pg_temp.diff(v_c[1], v_a, 'M1', 1), '');
  perform pg_temp.eq('T2.03', 'the second copy: rounds and settings of game 2', pg_temp.diff(v_c[2], v_a, 'M1', 2), '');
  perform pg_temp.eq('T2.04', 'the settings really differ',
    (select string_agg(concat_ws(',', g.filter_region_id, g.filter_kind, g.round_time_limit_seconds,
       (select string_agg(f.era_id, '+' order by f.era_id) from public.game_era_filters f where f.game_id = g.id)), ' | ' order by g.finished_at)
     from public.games g where g.id = any (v_c)), 'a133_region,60,a133_a | real,30,a133_b+a133_d');
  v_r := pg_temp.call_as('M1', 'select public.get_profile_overview()')->'resp';
  perform pg_temp.eq('T2.05', 'profile counts both', v_r->'stats'->>'games_played', '2');

  -- One copy fails when the game finishes (a broken guess row), is written
  -- after "play again" with other settings.
  delete from public.games where is_room;
  perform pg_temp.reset();
  v_a := pg_temp.mk(array['M1', 'M2', 'M3'], 'a133_a', 'a133_region');
  perform pg_temp.go(v_a, array['M1', 'M2', 'M3']);
  perform pg_temp.play(v_a, array['M1', 'M2', 'M3'], 1, 4);
  for i in 1..3 loop perform pg_temp.guess('M' || i, v_a, 5, -7389, 12.3, 98.7); end loop;
  update private.room_guesses gu set distance_km = null
  where gu.round_id = (pg_temp.rd(v_a, 5)).id and gu.player_id = (pg_temp.pl(v_a, 'M2')).id and gu.location_score > 0;
  perform pg_temp.nxt(v_a, array['M1', 'M2', 'M3']);
  perform pg_temp.eq('T2.06', 'a failing copy costs only this copy: the room is finished, the others have theirs',
    pg_temp.phase(v_a) || ' ' || pg_temp.ncopies(array['M1', 'M2', 'M3']), 'finished M1:1 M2:0 M3:1');
  perform pg_temp.chk('T2.07', '... and nothing half-written stays',
    not exists (select 1 from public.games g where g.user_id = pg_temp.uid('M2') and g.is_room)
    and not exists (select 1 from public.rounds ro where not exists (select 1 from public.guesses gs where gs.round_id = ro.id)
                    and ro.game_id in (select id from public.games where is_room)));
  perform pg_temp.reopen('M1', v_a);
  perform pg_temp.call_as('M1', format('select public.update_room_settings(%L, array[''a133_b''], null, ''real'', 120)', v_a));
  v_r := pg_temp.clean(v_a);
  perform pg_temp.eq('T2.08', 'while it is broken the clean-up cannot write it either', pg_temp.n(v_r, 'copied,error') || ' ' || pg_temp.ncopies(array['M2']), 'copied=0 error=0 M2:0');
  update private.room_guesses gu set distance_km = 1
  where gu.round_id = (pg_temp.rd(v_a, 5)).id and gu.player_id = (pg_temp.pl(v_a, 'M2')).id;
  v_r := pg_temp.clean(v_a);
  perform pg_temp.eq('T2.09', 'afterwards the clean-up writes it, once', pg_temp.n(v_r, 'copied') || ' ' || pg_temp.n(pg_temp.clean(v_a), 'copied') || ' '
    || pg_temp.ncopies(array['M1', 'M2', 'M3']), 'copied=1 copied=0 M1:1 M2:1 M3:1');
  perform pg_temp.eq('T2.10', '... with the settings of the game, not the new ones of the room', pg_temp.diff((pg_temp.copies('M2'))[1], v_a, 'M2', 1), '');
end;
$do$;

-- ===========================================================================
-- T3. Who gets a copy
-- ===========================================================================
do $do$
declare
  v_a uuid;
  v_all text[] := array['M1', 'M2', 'M3', 'G1'];
  v_c uuid;
  v_r jsonb;
  v_img uuid;
  v_ends timestamptz;
begin
  -- M2 leaves in round 2, G1 never guesses, M3 leaves after the last round closed
  delete from public.games where is_room;
  perform pg_temp.reset();
  v_a := pg_temp.mk(v_all);
  perform pg_temp.go(v_a, v_all);
  for i in 1..3 loop perform pg_temp.guess('M' || i, v_a, 1); end loop;
  perform pg_temp.nxt(v_a, v_all);
  perform pg_temp.nxt(v_a, v_all);
  perform pg_temp.guess('M2', v_a, 2);
  perform pg_temp.leave('M2', v_a);
  for i in 2..5 loop
    perform pg_temp.guess('M1', v_a, i);
    perform pg_temp.guess('M3', v_a, i);
    perform pg_temp.nxt(v_a, array['M1', 'M3', 'G1']);
    exit when i = 5;
    perform pg_temp.nxt(v_a, array['M1', 'M3', 'G1']);
  end loop;
  perform pg_temp.eq('T3.01', 'G1 is present and waited for in every round', pg_temp.phase(v_a), 'result 5');
  perform pg_temp.leave('M3', v_a);
  perform pg_temp.nxt(v_a, array['M1', 'G1']);
  perform pg_temp.eq('T3.02', 'left during the game: none; never guessed: none; left on the last result: yes', pg_temp.phase(v_a) || ' ' || pg_temp.ncopies(v_all),
    'finished M1:1 M2:0 M3:1 G1:0');
  perform pg_temp.eq('T3.03', 'the copy of the one who left at the end is complete', pg_temp.diff((pg_temp.copies('M3'))[1], v_a, 'M3'), '');

  -- one guess is enough
  delete from public.games where is_room;
  perform pg_temp.reset();
  v_a := pg_temp.mk(array['M1', 'G1']);
  perform pg_temp.go(v_a, array['M1', 'G1']);
  perform pg_temp.guess('G1', v_a, 1);
  perform pg_temp.play(v_a, array['M1'], 1, 1);
  for i in 2..5 loop
    perform pg_temp.guess('M1', v_a, i);
    perform pg_temp.nxt(v_a, array['M1', 'G1']);
    perform pg_temp.nxt(v_a, array['M1', 'G1']);
  end loop;
  perform pg_temp.eq('T3.04', 'one real guess, four empty rounds: a copy', pg_temp.phase(v_a) || ' ' || pg_temp.ncopies(array['M1', 'G1'])
    || ' ' || pg_temp.diff((pg_temp.copies('G1'))[1], v_a, 'G1'), 'finished M1:1 G1:1 ');

  -- the 5th guess is sent, then the player leaves while the round is open
  delete from public.games where is_room;
  perform pg_temp.reset();
  v_a := pg_temp.mk(array['M1', 'M2', 'M3']);
  perform pg_temp.go(v_a, array['M1', 'M2', 'M3']);
  perform pg_temp.play(v_a, array['M1', 'M2', 'M3'], 1, 4);
  perform pg_temp.guess('M2', v_a, 5);
  perform pg_temp.leave('M2', v_a);
  perform pg_temp.guess('M1', v_a, 5);
  perform pg_temp.leave('M3', v_a); -- closes the round
  perform pg_temp.eq('T3.05', 'leaving closed the last round: gone at that very moment',
    pg_temp.phase(v_a) || ' ' || ((pg_temp.rd(v_a, 5)).closed_at = (pg_temp.pl(v_a, 'M3')).left_at)::text, 'result 5 true');
  perform pg_temp.nxt(v_a, array['M1']);
  perform pg_temp.eq('T3.06', 'left before the last round closed, even with 5 guesses: no copy', pg_temp.phase(v_a) || ' ' || pg_temp.ncopies(array['M1', 'M2', 'M3']),
    'finished M1:1 M2:0 M3:0');

  -- everybody leaves on the last result screen
  delete from public.games where is_room;
  perform pg_temp.reset();
  v_a := pg_temp.mk(array['M1', 'M2']);
  perform pg_temp.go(v_a, array['M1', 'M2']);
  perform pg_temp.play(v_a, array['M1', 'M2'], 1, 4);
  for i in 1..2 loop perform pg_temp.guess('M' || i, v_a, 5); end loop;
  perform pg_temp.leave('M1', v_a);
  perform pg_temp.eq('T3.07', 'the first one goes: nothing yet', pg_temp.phase(v_a) || ' ' || pg_temp.ncopies(array['M1', 'M2']), 'result 5 M1:0 M2:0');
  perform pg_temp.leave('M2', v_a);
  perform pg_temp.eq('T3.08', 'the last one goes: the game counts as finished, both have their copy', pg_temp.phase(v_a) || ' '
    || pg_temp.ncopies(array['M1', 'M2']) || ' ' || pg_temp.diff((pg_temp.copies('M1'))[1], v_a, 'M1') || pg_temp.diff((pg_temp.copies('M2'))[1], v_a, 'M2'),
    'closed M1:1 M2:1 ');

  -- everybody leaves one round earlier
  delete from public.games where is_room;
  perform pg_temp.reset();
  v_a := pg_temp.mk(array['M1', 'M2']);
  perform pg_temp.go(v_a, array['M1', 'M2']);
  perform pg_temp.play(v_a, array['M1', 'M2'], 1, 4);
  for i in 1..2 loop perform pg_temp.leave('M' || i, v_a); end loop;
  perform pg_temp.eq('T3.09', 'everybody leaves in round 5: not finished, no copy', pg_temp.phase(v_a) || ' ' || pg_temp.ncopies(array['M1', 'M2'])
    || ' ' || (select count(*) from private.room_games where finished_at is not null), 'closed M1:0 M2:0 0');

  -- everybody just closes the page in the middle: the rest runs by itself
  delete from public.games where is_room;
  perform pg_temp.reset();
  v_a := pg_temp.mk(array['M1', 'M2']);
  perform pg_temp.go(v_a, array['M1', 'M2']);
  perform pg_temp.play(v_a, array['M1', 'M2'], 1, 2);
  v_ends := (select started_at from private.room_rounds where id = (pg_temp.rd(v_a, 3)).id);
  perform pg_temp.pass(v_a, 1200);
  v_ends := v_ends - interval '1200 seconds';
  v_r := pg_temp.clean(v_a);
  perform pg_temp.eq('T3.10', 'pages closed in round 3: the clean-up plays the game out, copies it and closes the room',
    pg_temp.n(v_r, 'advanced,closed,copied,error') || ' ' || pg_temp.phase(v_a) || ' ' || pg_temp.ncopies(array['M1', 'M2'])
    || ' ' || pg_temp.diff((pg_temp.copies('M1'))[1], v_a, 'M1'), 'advanced=1 closed=1 copied=0 error=0 closed M1:1 M2:1 ');
  perform pg_temp.eq('T3.11', '... with the written times: 3 rounds of 63 + 2 + 10 s, closed 15 min later',
    (select extract(epoch from g.finished_at - v_ends)::int || ' ' || extract(epoch from r.closed_at - g.finished_at)::int
     from public.games g, private.rooms r where g.id = (pg_temp.copies('M1'))[1] and r.id = v_a), '225 900');

  -- the answer of a photo disappeared (manual SQL): the guess has no distance
  delete from public.games where is_room;
  perform pg_temp.reset();
  v_a := pg_temp.mk(array['M1', 'M2']);
  perform pg_temp.go(v_a, array['M1', 'M2']);
  v_img := (pg_temp.rd(v_a, 1)).image_id;
  create temp table t_answer on commit drop as select * from public.image_answers where image_id = v_img;
  delete from public.image_answers where image_id = v_img;
  perform pg_temp.play(v_a, array['M1', 'M2']);
  insert into public.image_answers select * from t_answer;
  v_c := (pg_temp.copies('M1'))[1];
  perform pg_temp.eq('T3.12', 'a guess without a distance becomes an empty one worth 0; the copy is written',
    pg_temp.ncopies(array['M1', 'M2']) || ' ' || (select concat_ws(',', gs.timed_out, gs.guessed_year is null, gs.guessed_lat is null, gs.round_score)
      from public.rounds ro join public.guesses gs on gs.round_id = ro.id where ro.game_id = v_c and ro.round_number = 1)
    || ' ' || (select count(*) from public.rounds ro join public.guesses gs on gs.round_id = ro.id where ro.game_id = v_c and not gs.timed_out),
    'M1:1 M2:1 t,t,t,0 4');
end;
$do$;

-- ===========================================================================
-- T4. Guest transfer (A7.2) takes the copies along
-- ===========================================================================
do $do$
declare
  v_a uuid;
  v_t text;
  v_c uuid;
  v_r jsonb;
begin
  delete from public.games;
  perform pg_temp.reset();
  v_a := pg_temp.mk(array['G2', 'M4', 'M1']);
  perform pg_temp.go(v_a, array['G2', 'M4', 'M1']);
  perform pg_temp.play(v_a, array['G2', 'M4', 'M1']);
  v_c := (pg_temp.copies('G2'))[1];
  perform set_config('request.jwt.claims', pg_temp.claims('G2'), true);
  v_t := public.create_merge_ticket();
  v_r := pg_temp.call_as('M4', format('select public.claim_merge_ticket(%L)', v_t));
  perform pg_temp.eq('T4.01', 'one person, twice in the same room (guest and member): both copies move together', pg_temp.s(v_r) || ' ' || (v_r->'resp'->>'moved_games')
    || ' ' || pg_temp.ncopies(array['G2', 'M4', 'M1']), 'no status 1 G2:0 M4:2 M1:1');
  perform pg_temp.chk('T4.02', 'the moved copy is unchanged: is_room, points, still a finished game',
    (select g.is_room and g.status = 'completed' and g.user_id = pg_temp.uid('M4')
       and g.total_score = (select sum(gu.round_score) from private.room_guesses gu where gu.player_id = (pg_temp.pl(v_a, 'G2')).id)
     from public.games g where g.id = v_c));
  perform pg_temp.eq('T4.03', 'the emptied guest gets no new copy', pg_temp.n(pg_temp.clean(v_a), 'copied') || ' ' || pg_temp.ncopies(array['G2']), 'copied=0 G2:0');
end;
$do$;

-- ===========================================================================
-- T5. Deleting an account
-- ===========================================================================
do $do$
declare
  v_a uuid;
  v_g uuid;
  v_seat integer;
  v_v integer;
  v_r jsonb;
  v_p uuid;
  c_del constant text := 'with d as (select public.delete_my_account(''DELETE'')) select ''{"status": "gone"}''::jsonb from d';
begin
  -- the owner, in an open round, everybody else has guessed
  perform pg_temp.reset();
  v_a := pg_temp.mk(array['M5', 'M1', 'M2']);
  perform pg_temp.go(v_a, array['M5', 'M1', 'M2']);
  perform pg_temp.guess('M1', v_a, 1);
  perform pg_temp.guess('M2', v_a, 1);
  v_g := pg_temp.game(v_a);
  v_v := pg_temp.ver(v_a);
  v_seat := (pg_temp.pl(v_a, 'M5')).seat;
  update auth.users set last_sign_in_at = now() - interval '1 hour' where id = pg_temp.uid('M5');
  perform pg_temp.eq('T5.01', 'a refused deletion (old sign-in) leaves the player where they are', pg_temp.s(pg_temp.call_as('M5', c_del)) || ' '
    || pg_temp.active(v_a) || ' ' || (pg_temp.ver(v_a) = v_v)::text, '55000:reauth_required 3 true');
  perform pg_temp.eq('T5.02', 'the wrong kind of account: false, nobody leaves the room', private.delete_account_cascade(pg_temp.uid('M5'), true)::text || ' '
    || pg_temp.active(v_a) || ' ' || (pg_temp.ver(v_a) = v_v)::text || ' ' || (pg_temp.room(v_a)).owner_seat, 'false 3 true ' || v_seat);
  update auth.users set last_sign_in_at = now() where id = pg_temp.uid('M5');
  perform pg_temp.eq('T5.03', 'delete_my_account in an open round', pg_temp.s(pg_temp.call_as('M5', c_del)), 'gone');
  perform pg_temp.chk('T5.04', '... the account and its place are gone, the others see it at once: new version, new owner, round closed',
    not exists (select 1 from auth.users where id = pg_temp.uid('M5')) and pg_temp.active(v_a) = 2 and pg_temp.ver(v_a) > v_v
    and (pg_temp.room(v_a)).owner_seat = (pg_temp.pl(v_a, 'M1')).seat and pg_temp.phase(v_a) = 'result 1',
    concat_ws(' ', pg_temp.active(v_a), pg_temp.ver(v_a) - v_v, (pg_temp.room(v_a)).owner_seat, pg_temp.phase(v_a)));
  perform pg_temp.chk('T5.05', '... a nameless row that already left stays, so nothing more is due',
    (select count(*) = 1 from private.room_game_players gp where gp.game_id = v_g and gp.player_id is null and gp.left_at is not null)
    and not private.room_has_orphan(v_a));
  perform pg_temp.nxt(v_a, array['M1', 'M2']);
  perform pg_temp.play(v_a, array['M1', 'M2'], 2, 5);
  perform pg_temp.eq('T5.06', '... and the two others finish and get their copies', pg_temp.phase(v_a), 'finished');

  -- countdown, lobby (alone), final screen
  perform pg_temp.reset();
  v_a := pg_temp.mk(array['M1', 'G3', 'G4']);
  perform pg_temp.start('M1', v_a);
  perform private.delete_account_cascade(pg_temp.uid('G3'), true);
  perform pg_temp.eq('T5.07', 'during the countdown: never took part', pg_temp.phase(v_a) || ' ' || (select count(*) from private.room_game_players gp
    where gp.game_id = pg_temp.game(v_a)), 'countdown 2');
  perform pg_temp.reset();
  v_a := pg_temp.rid(pg_temp.mkroom('G4'));
  perform private.delete_account_cascade(pg_temp.uid('G4'), true);
  perform pg_temp.eq('T5.08', 'alone in a room: the room closes', pg_temp.phase(v_a) || ' ' || (select count(*) from private.room_players where room_id = v_a), 'closed 0');
  perform pg_temp.reset();
  delete from public.games;
  v_a := pg_temp.mk(array['M1', 'G5', 'G6']);
  perform pg_temp.go(v_a, array['M1', 'G5', 'G6']);
  perform pg_temp.play(v_a, array['M1', 'G5', 'G6'], 1, 4);
  for i in 1..1 loop perform pg_temp.guess('M1', v_a, 5); perform pg_temp.guess('G5', v_a, 5); perform pg_temp.guess('G6', v_a, 5); end loop;
  perform pg_temp.leave('G6', v_a);
  perform private.delete_account_cascade(pg_temp.uid('G6'), true);
  perform pg_temp.nxt(v_a, array['M1', 'G5']);
  perform pg_temp.eq('T5.09', 'left on the last result, then deleted: the others are copied, nobody else', pg_temp.phase(v_a) || ' '
    || pg_temp.ncopies(array['M1', 'G5']) || ' ' || (select count(*) from public.games), 'finished M1:1 G5:1 2');
  v_p := (pg_temp.pl(v_a, 'G5')).id;
  perform private.delete_account_cascade(pg_temp.uid('G5'), true);
  v_r := pg_temp.g(pg_temp.state('M1', v_a));
  perform pg_temp.chk('T5.10', 'on the final screen: the copy goes with the account, the screen of the others works without it',
    pg_temp.ncopies(array['M1']) = 'M1:1' and (select count(*) = 1 from public.games) and jsonb_array_length(v_r->'standings') = 1
    and not exists (select 1 from private.room_players where id = v_p), v_r->>'standings');

  -- an expired room is brought up to date first
  perform pg_temp.reset();
  v_a := pg_temp.mk(array['G7', 'M1']);
  perform pg_temp.pass(v_a, 1900);
  perform private.delete_account_cascade(pg_temp.uid('G7'), true);
  perform pg_temp.eq('T5.11', 'a lobby that ended meanwhile closes at its own time', (select r.phase || ' ' || (extract(epoch from clock_timestamp() - r.closed_at)::int between 95 and 130)::text
    from private.rooms r where r.id = v_a), 'closed true');
end;
$do$;

-- ===========================================================================
-- T6. Activity of a guest (A10.6)
-- ===========================================================================
do $do$
declare
  v_a uuid;
  v_old constant timestamptz := now() - interval '40 days';
  v_r jsonb;
begin
  perform pg_temp.reset();
  delete from public.games;
  v_a := pg_temp.mk(array['G8', 'G9', 'M1']);
  update auth.users set created_at = v_old, last_sign_in_at = v_old where id in (pg_temp.uid('G8'), pg_temp.uid('G9'));
  alter table public.profiles disable trigger profiles_set_updated_at;
  update public.profiles set updated_at = v_old where user_id in (pg_temp.uid('G8'), pg_temp.uid('G9'));
  alter table public.profiles enable trigger profiles_set_updated_at;
  update private.room_players set last_seen_at = now() - interval '3 days' where user_id = pg_temp.uid('G8');
  update private.room_players set last_seen_at = v_old where user_id = pg_temp.uid('G9');
  perform pg_temp.chk('T6.01', 'last activity = last seen in a room', private.guest_last_activity(pg_temp.uid('G8')) = now() - interval '3 days'
    and private.guest_last_activity(pg_temp.uid('G9')) = v_old);
  v_r := private.cleanup_guest_accounts_run(false, 10, array[pg_temp.uid('G8'), pg_temp.uid('G9')], null);
  perform pg_temp.eq('T6.02', 'the guest clean-up keeps the one who was in a room 3 days ago and deletes the other', pg_temp.n(v_r, 'eligible,deleted') || ' '
    || (select string_agg(right(id::text, 2), ',' order by id) from auth.users where id in (pg_temp.uid('G8'), pg_temp.uid('G9'))), 'eligible=1 deleted=1 08');
  perform pg_temp.chk('T6.03', '... and answers as before', pg_temp.paths(v_r) = array['batch_size', 'cutoff', 'deleted', 'dry_run', 'duration_ms', 'eligible',
    'more_remaining', 'retention_days', 'scoped', 'skipped', 'skipped.busy', 'skipped.changed', 'skipped.error', 'skipped.merge_ticket', 'skipped.not_pure_guest',
    'skipped.role', 'would_delete_this_run'], array_to_string(pg_temp.paths(v_r), ','));

  -- the room goes, the trace stays
  update private.rooms set phase = 'closed', closed_at = clock_timestamp() - interval '13 hours', phase_ends_at = null where id = v_a;
  update private.room_players set left_at = clock_timestamp() - interval '13 hours', left_reason = 'closed' where room_id = v_a;
  v_r := pg_temp.clean(v_a);
  perform pg_temp.chk('T6.04', 'a deleted room leaves the trace of a guest on the profile', pg_temp.n(v_r, 'deleted') = 'deleted=1'
    and private.guest_last_activity(pg_temp.uid('G8')) >= now() - interval '3 days', v_r::text || private.guest_last_activity(pg_temp.uid('G8')));
end;
$do$;

-- ===========================================================================
-- T7. A photo of an open room is in use (A8.3)
-- ===========================================================================
do $do$
declare
  v_a uuid;
  v_i uuid;
  v_n integer;
  v_rev integer;
begin
  perform pg_temp.reset();
  delete from public.games;
  insert into public.user_roles (user_id, role) values (pg_temp.uid('M6'), 'admin');
  v_a := pg_temp.mk(array['M1', 'M2'], 'a133_d');
  perform pg_temp.eq('T7.01', 'lobby: nothing in use', (select count(*)::text from generate_series(1, 40) n where private.image_in_use(pg_temp.img(n))), '0');
  perform pg_temp.start('M1', v_a);
  perform pg_temp.eq('T7.02', 'countdown: exactly the 5 chosen photos, shown or not', (select count(*) || ' ' || bool_and(exists (select 1 from private.room_rounds rr
    where rr.image_id = pg_temp.img(n)))::text from generate_series(1, 40) n where private.image_in_use(pg_temp.img(n))), '5 true');
  v_i := (pg_temp.rd(v_a, 5)).image_id;
  select revision into v_rev from public.images where id = v_i;
  perform pg_temp.eq('T7.03', 'the admin may take such a photo out of the pool ...', pg_temp.s(pg_temp.call_as('ADM', format(
    'select public.admin_set_image_status(%L, %s, ''draft'')', v_i, v_rev))), 'draft');
  select revision into v_rev from public.images where id = v_i;
  perform pg_temp.eq('T7.04', '... but not change its answer while the room is open', pg_temp.s(pg_temp.call_as('ADM', format(
    'select public.admin_update_image(%L, %s, ''{"lat": 13.5}'')', v_i, v_rev))), '55000:image_locked');
  perform pg_temp.leave('M1', v_a);
  perform pg_temp.leave('M2', v_a);
  perform pg_temp.eq('T7.05', 'the room is closed without a result: free again', private.image_in_use(v_i)::text || ' ' || pg_temp.s(pg_temp.call_as('ADM', format(
    'select public.admin_update_image(%L, %s, ''{"lat": 13.5}'')', v_i, v_rev))), 'false draft');
  update public.images set status = 'published' where id = v_i;
  update public.image_answers set lat = 12.345678 where image_id = v_i;

  -- final screen and the lobby after it read the answer live
  v_a := pg_temp.mk(array['M1', 'M2'], 'a133_d');
  perform pg_temp.go(v_a, array['M1', 'M2']);
  perform pg_temp.play(v_a, array['M1', 'M2']);
  delete from public.games;
  select count(*) into v_n from generate_series(1, 40) n where private.image_in_use(pg_temp.img(n));
  perform pg_temp.eq('T7.06', 'final screen: in use through the room alone', pg_temp.phase(v_a) || ' ' || v_n, 'finished 5');
  perform pg_temp.reopen('M1', v_a);
  select count(*) into v_n from generate_series(1, 40) n where private.image_in_use(pg_temp.img(n));
  perform pg_temp.eq('T7.07', 'lobby after a game: still in use', pg_temp.phase(v_a) || ' ' || v_n, 'lobby 5');
end;
$do$;

-- ===========================================================================
-- T8. The clean-up
-- ===========================================================================
do $do$
declare
  v_a uuid;
  v_b uuid;
  v_c uuid;
  v_r jsonb;
  v_v integer;
  v_audit integer;
  v_bad text;
begin
  perform pg_temp.reset();
  delete from public.games;
  v_r := pg_temp.clean();
  perform pg_temp.eq('T8.01', 'nothing to do', pg_temp.n(v_r, 'advanced,closed,copied,deleted,forced,copies_lost,busy,error,attempts_deleted'),
    'advanced=0 closed=0 copied=0 deleted=0 forced=0 copies_lost=0 busy=0 error=0 attempts_deleted=0');
  perform pg_temp.eq('T8.02', 'the answer is counts only', array_to_string(pg_temp.paths(v_r), ','),
    'advanced,attempts_deleted,batch_size,busy,closed,copied,copies_lost,deleted,duration_ms,error,forced,history_deleted,scoped');
  v_bad := '';
  foreach v_v in array array[0, -1, 1001, null] loop
    begin
      perform private.cleanup_rooms(v_v);
      v_bad := v_bad || ' accepted ' || coalesce(v_v::text, 'null');
    exception when others then
      if sqlstate || sqlerrm <> '22023invalid_batch_size' then v_bad := v_bad || sqlerrm; end if;
    end;
  end loop;
  perform pg_temp.eq('T8.03', 'batch size 1 to 1000', v_bad, '');

  -- a step that is due for 10 s belongs to the players
  v_a := pg_temp.mk(array['M1', 'M2']);
  perform pg_temp.start('M1', v_a);
  perform pg_temp.shift(v_a, interval '13 seconds');
  v_v := pg_temp.ver(v_a);
  v_r := pg_temp.clean(v_a);
  perform pg_temp.eq('T8.04', 'a live room is not touched', pg_temp.n(v_r, 'advanced') || ' ' || (pg_temp.ver(v_a) = v_v)::text || ' ' || pg_temp.phase(v_a), 'advanced=0 true countdown');
  -- game over 40 s ago, room fine; half an hour later the room is history
  perform pg_temp.shift(v_a, interval '2 hours');
  v_r := pg_temp.clean(v_a);
  perform pg_temp.eq('T8.05', 'an abandoned game is played out and the room closed; nobody guessed, no copy', pg_temp.n(v_r, 'advanced,closed,deleted') || ' ' || pg_temp.phase(v_a)
    || ' ' || (select count(*) from public.games), 'advanced=1 closed=1 deleted=0 closed 0');
  v_a := pg_temp.mk(array['M3']);
  perform pg_temp.pass(v_a, 1900);
  v_r := pg_temp.clean(v_a);
  perform pg_temp.eq('T8.06', 'a forgotten lobby is closed', pg_temp.n(v_r, 'closed') || ' ' || pg_temp.phase(v_a) || ' ' || (pg_temp.pl(v_a, 'M3')).left_reason, 'closed=1 closed closed');

  -- 12 hours
  perform pg_temp.reset();
  v_a := pg_temp.mk(array['M1', 'M2']);
  perform pg_temp.go(v_a, array['M1', 'M2']);
  perform pg_temp.play(v_a, array['M1', 'M2']);
  perform pg_temp.leave('M1', v_a);
  perform pg_temp.leave('M2', v_a);
  update private.rooms set closed_at = clock_timestamp() - interval '11 hours 59 minutes' where id = v_a;
  perform pg_temp.eq('T8.07', 'closed for 11:59 h: kept', pg_temp.n(pg_temp.clean(v_a), 'deleted'), 'deleted=0');
  update private.rooms set closed_at = clock_timestamp() - interval '12 hours 1 minute' where id = v_a;
  v_audit := pg_temp.audits();
  v_r := pg_temp.clean(v_a);
  perform pg_temp.chk('T8.08', 'closed for 12:01 h: gone with everything in it', pg_temp.n(v_r, 'deleted,copies_lost') = 'deleted=1 copies_lost=0'
    and not exists (select 1 from private.rooms) and not exists (select 1 from private.room_players) and not exists (select 1 from private.room_games)
    and not exists (select 1 from private.room_rounds) and not exists (select 1 from private.room_guesses) and not exists (select 1 from private.room_game_players), v_r::text);
  perform pg_temp.eq('T8.09', '... the copies stay and open as before', pg_temp.ncopies(array['M1', 'M2']) || ' ' || jsonb_array_length(
    pg_temp.call_as('M1', format('select public.get_game_summary(%L)', (pg_temp.copies('M1'))[1]))->'resp'->'rounds'), 'M1:1 M2:1 5');
  perform pg_temp.eq('T8.10', 'a normal run writes no audit row', (pg_temp.audits() - v_audit)::text, '0');

  -- scope and batch
  for i in 1..3 loop
    v_c := pg_temp.mk(array['G' || (9 + i)]);
    if i = 1 then v_a := v_c; end if;
    perform pg_temp.leave('G' || (9 + i), v_c);
  end loop;
  update private.rooms set closed_at = clock_timestamp() - interval '13 hours';
  v_bad := pg_temp.n(pg_temp.clean(v_c), 'deleted');
  v_bad := v_bad || ' ' || (select count(*) || '/' || count(*) filter (where id = v_c) from private.rooms);
  v_bad := v_bad || ', ' || pg_temp.n(pg_temp.clean(null, 1), 'deleted');
  v_bad := v_bad || ' ' || (select count(*) from private.rooms) || ', ' || pg_temp.n(pg_temp.clean(), 'deleted');
  perform pg_temp.eq('T8.11', 'scope deletes only the named room, a batch of 1 one room, the next call the rest', v_bad, 'deleted=1 2/0, deleted=1 1, deleted=1');

  -- a copy that never worked is reported when it is lost
  perform pg_temp.reset();
  delete from public.games;
  v_a := pg_temp.mk(array['M1', 'M2']);
  perform pg_temp.go(v_a, array['M1', 'M2']);
  perform pg_temp.play(v_a, array['M1', 'M2'], 1, 4);
  for i in 1..2 loop perform pg_temp.guess('M' || i, v_a, 5, -7389, 12.3, 98.7); end loop;
  update private.room_guesses gu set distance_km = null
  where gu.round_id = (pg_temp.rd(v_a, 5)).id and gu.player_id = (pg_temp.pl(v_a, 'M2')).id;
  perform pg_temp.nxt(v_a, array['M1', 'M2']);
  perform pg_temp.leave('M1', v_a);
  perform pg_temp.leave('M2', v_a);
  update private.rooms set closed_at = clock_timestamp() - interval '13 hours' where id = v_a;
  v_audit := pg_temp.audits();
  v_r := pg_temp.clean(v_a);
  perform pg_temp.eq('T8.12', 'a lost copy is counted and written down', pg_temp.n(v_r, 'deleted,copies_lost') || ' ' || (pg_temp.audits() - v_audit), 'deleted=1 copies_lost=1 1');
  perform pg_temp.chk('T8.13', '... as numbers without any id', not exists (select 1 from private.admin_audit a where a.action = 'room_cleanup.problem'
    and (a.actor_user_id is not null or a.target_id is not null or a.detail::text ~ '[0-9a-f]{8}-[0-9a-f]{4}')));

  -- a room that cannot be advanced (version at its limit) next to a good one
  perform pg_temp.reset();
  delete from private.admin_audit where action = 'room_cleanup.problem';
  v_a := pg_temp.mk(array['M1', 'M2']);
  v_b := pg_temp.mk(array['M3']);
  perform pg_temp.pass(v_a, 3000);
  perform pg_temp.pass(v_b, 2000);
  update private.rooms set version = 2147483647 where id = v_a;
  v_r := pg_temp.clean();
  perform pg_temp.eq('T8.14', 'a broken room costs only itself', pg_temp.n(v_r, 'closed,error,forced') || ' ' || pg_temp.phase(v_a) || ' ' || pg_temp.phase(v_b)
    || ' ' || pg_temp.audits(), 'closed=1 error=1 forced=0 lobby closed 1');
  v_r := pg_temp.clean();
  perform pg_temp.eq('T8.15', '... the same error is written down once an hour', pg_temp.n(v_r, 'error') || ' ' || pg_temp.audits(), 'error=1 1');
  update private.rooms set created_at = created_at - interval '30 hours' where id = v_a;
  v_r := pg_temp.clean();
  perform pg_temp.eq('T8.16', '... after 30 hours it is deleted anyway, and that is always written down', pg_temp.n(v_r, 'error,forced') || ' ' || (select count(*) from private.rooms where id = v_a)
    || ' ' || pg_temp.audits(), 'error=1 forced=1 0 2');
  -- an old but healthy room (the job stood still) is finished, not thrown away
  perform pg_temp.reset();
  delete from public.games;
  v_a := pg_temp.mk(array['M1', 'M2']);
  perform pg_temp.go(v_a, array['M1', 'M2']);
  perform pg_temp.play(v_a, array['M1', 'M2'], 1, 1);
  perform pg_temp.shift(v_a, interval '40 hours');
  v_r := pg_temp.clean(v_a);
  perform pg_temp.eq('T8.17', 'after a long stop: old rooms are finished, copied and deleted in one run', pg_temp.n(v_r, 'closed,deleted,forced,error') || ' ' || pg_temp.ncopies(array['M1', 'M2']),
    'closed=1 deleted=1 forced=0 error=0 M1:1 M2:1');

  -- attempt counters
  insert into private.room_attempts (user_id, kind, window_start, attempts) values
    (pg_temp.uid('M1'), 'code', clock_timestamp() - interval '25 hours', 3), (pg_temp.uid('M2'), 'code', clock_timestamp() - interval '9 minutes', 10)
  on conflict (user_id, kind) do update set window_start = excluded.window_start, attempts = excluded.attempts;
  v_r := pg_temp.clean();
  perform pg_temp.chk('T8.18', 'old attempt counters go, a running lock-out stays', (v_r->>'attempts_deleted')::int = 1
    and exists (select 1 from private.room_attempts where user_id = pg_temp.uid('M2') and kind = 'code')
    and not exists (select 1 from private.room_attempts where user_id = pg_temp.uid('M1') and kind = 'code'), v_r::text);
end;
$do$;

-- ===========================================================================
-- T9. Rules of the column, public surface, leaks
-- ===========================================================================
do $do$
declare
  v_n integer;
  v_bad text := '';
  v_sql text;
  v_role text;
  v_report text;
  v_passed integer;
  v_failed integer;
begin
  foreach v_sql in array array[
    format('insert into public.games (user_id, mode, is_room) values (%L, ''free'', true)', pg_temp.uid('M1')),
    format('insert into public.games (user_id, mode, is_room, status, finished_at) values (%L, ''free'', true, ''abandoned'', now())', pg_temp.uid('M1')),
    format('insert into public.games (user_id, mode, daily_date, is_room, status, finished_at) values (%L, ''daily'', private.daily_date_at(now()), true, ''completed'', now())', pg_temp.uid('M1'))]
  loop
    begin
      execute v_sql;
      v_bad := v_bad || ' accepted: ' || v_sql;
    exception when check_violation then null;
    end;
  end loop;
  perform pg_temp.eq('T9.01', 'is_room only on a finished Free Play game', v_bad, '');
  perform pg_temp.eq('T9.02', 'is_room is false by default', (select column_default from information_schema.columns
    where table_schema = 'public' and table_name = 'games' and column_name = 'is_room'), 'false');
  v_bad := '';
  foreach v_role in array array['M1', 'anon', 'service_role'] loop
    foreach v_sql in array array['select private.cleanup_rooms(1)', 'select to_jsonb(private.room_copy_results(gen_random_uuid()))',
      'select to_jsonb(count(*)) from private.room_copies_due(gen_random_uuid())', 'select to_jsonb(private.room_closed_retention())',
      'with x as (select private.room_purge(gen_random_uuid())) select ''1''::jsonb from x']
    loop
      if pg_temp.s(pg_temp.call_as(v_role, v_sql)) not like '42501:%' then v_bad := v_bad || ' ' || v_role || ': ' || v_sql; end if;
    end loop;
  end loop;
  perform pg_temp.eq('T9.03', 'no client role can call the new functions', v_bad, '');
  perform pg_temp.chk('T9.04', 'a player cannot write games or is_room',
    pg_temp.s(pg_temp.call_as('M1', 'with x as (update public.games set is_room = false returning 1) select to_jsonb(count(*)) from x')) like '42501:%'
    and pg_temp.s(pg_temp.call_as('M1', format('with x as (insert into public.games (user_id, mode) values (%L, ''free'') returning 1) select to_jsonb(count(*)) from x',
                                               pg_temp.uid('M1')))) like '42501:%');
  select count(*) into v_n from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and has_function_privilege('authenticated', p.oid, 'EXECUTE')
    and not exists (select 1 from pg_depend d where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e');
  perform pg_temp.eq('T9.05', 'still exactly 40 public functions', v_n::text, '40');
  perform pg_temp.chk('T9.06', 'no room answer of this run carries an answer before its round closed, an id or an internal title',
    not exists (select 1 from t_log l where l.res->'resp'->'room'->>'phase' in ('lobby', 'countdown', 'playing') and pg_temp.leaks(l.res::text))
    and not exists (select 1 from t_log l where l.call ~ '_room' and l.res::text ~ '13300000-0000-4000|channel_key|A133INTERNAL|copied_at')
    and (select count(*) > 500 from t_log l where l.call ~ '_room'));

  select count(*) filter (where ok), count(*) filter (where not ok),
         coalesce(string_agg(format(E'\nFAIL %s: %s [%s]', id, label, left(info, 600)), '' order by n) filter (where not ok), '')
  into v_passed, v_failed, v_report
  from t_checks;
  raise exception using errcode = 'P0001', message = format(
    'A13.3 room links tests: %s passed, %s failed, 0 skipped. (Intentional error: everything is rolled back.)%s',
    v_passed, v_failed, v_report);
end;
$do$;

rollback;
