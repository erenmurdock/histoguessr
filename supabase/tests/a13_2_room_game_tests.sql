-- A13.2 tests: the game of a room (start_room, submit_room_guess,
-- skip_room_result, reopen_room, the phase engine and every phase of
-- get_room_state).
--
-- SAFE TO RUN: nothing is kept. Everything runs inside one transaction and the
-- script ALWAYS ends with an intentional error, which rolls back all fixture
-- and test rows. The error message IS the report:
--   "A13.2 room game tests: N passed, 0 failed, 0 skipped ..." -> all good
--   any line starting with FAIL                                -> a rule is missing/wrong
-- Run in Supabase Dashboard -> SQL Editor. Dry run (before db push): see
-- supabase/tests/README.md, "A13.2 kuru deneme ve test sırası".
--
-- Actors: G1..G13 guests, M1..M3 members, X a token whose account is gone,
-- NOSUB / NONE / anon / service_role.
-- Time: pg_temp.pass() moves the stored stamps back in steps of at most 5 s;
-- section T9 calls the engine with chosen clocks. What needs two real
-- connections is in a13_2_room_race.py (local only).

begin;

create temp table t_checks (n serial, id text, label text, ok boolean, info text) on commit drop;
create temp table t_log (n serial, actor text, call text, res jsonb) on commit drop;

create function pg_temp.uid(p_who text)
returns uuid
language sql
as $f$
  select case
    when p_who ~ '^G[0-9]+$' then ('13200000-0000-4000-8000-0000000001' || lpad(substr(p_who, 2), 2, '0'))::uuid
    when p_who ~ '^M[0-9]+$' then ('13200000-0000-4000-8000-0000000002' || lpad(substr(p_who, 2), 2, '0'))::uuid
    when p_who = 'X' then '13200000-0000-4000-8000-0000000009ff'::uuid
  end
$f$;

create function pg_temp.claims(p_actor text)
returns text
language sql
as $f$
  select case
    when pg_temp.uid(p_actor) is not null then jsonb_build_object(
      'sub', pg_temp.uid(p_actor), 'role', 'authenticated', 'is_anonymous', p_actor like 'G%', 'aal', 'aal1')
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

create function pg_temp.shape(p_id text, p_label text, p_resp jsonb, p_expected text[])
returns void
language sql
as $f$
  select pg_temp.chk(
    p_id, p_label,
    pg_temp.paths(p_resp) = (select coalesce(array_agg(distinct x order by x), '{}') from unnest(p_expected) x),
    format('extra %s, missing %s',
           (select array_agg(x) from unnest(pg_temp.paths(p_resp)) x where x <> all (p_expected)),
           (select array_agg(x) from unnest(p_expected) x where x <> all (pg_temp.paths(p_resp)))))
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

create function pg_temp.kick(p_actor text, p_room uuid, p_seat integer, p_join_no integer)
returns jsonb
language sql
as $f$
  select pg_temp.call_as(p_actor, format('select public.kick_room_player(%L, %L, %L)', p_room, p_seat, p_join_no))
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

create function pg_temp.seen(p_room uuid, p_who text, p_ago interval)
returns void
language sql
as $f$
  update private.room_players set last_seen_at = clock_timestamp() - p_ago
  where room_id = p_room and user_id = pg_temp.uid(p_who)
$f$;

-- ---- the game ---------------------------------------------------------------
create function pg_temp.img(p_n integer)
returns uuid
language sql
as $f$
  select ('a1320000-0000-4000-8000-0000000001' || lpad(p_n::text, 2, '0'))::uuid
$f$;

-- a room of p_who[1] with the others inside
create function pg_temp.mk(p_who text[], p_era text default 'a132_a', p_region text default null, p_seconds integer default 60)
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

create function pg_temp.skip(p_actor text, p_room uuid, p_round integer)
returns jsonb
language sql
as $f$
  select pg_temp.call_as(p_actor, format('select public.skip_room_result(%L, %L)', p_room, p_round))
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

-- "seat:total:rank" in ranking order
create function pg_temp.ranks(p_game jsonb)
returns text
language sql
as $f$
  select coalesce(string_agg((e->>'seat') || ':' || (e->>'total_score') || ':' || (e->>'rank'), ' ' order by n), '')
  from jsonb_array_elements(p_game->'standings') with ordinality x(e, n)
$f$;

create function pg_temp.res(p_round jsonb, p_seat integer)
returns jsonb
language sql
as $f$
  select e from jsonb_array_elements(p_round->'results') e where (e->>'seat')::int = p_seat
$f$;

create function pg_temp.keys_of(p_room uuid, p_from integer, p_to integer)
returns text
language sql stable
as $f$
  select '(' || string_agg(left(i.storage_key, 32), '|') || ')'
  from private.room_rounds rr join public.images i on i.id = rr.image_id
  where rr.game_id = pg_temp.game(p_room) and rr.round_number between p_from and p_to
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
  select p_text ~ 'A132SECRET|A132STORY|A132HINT|A132PROMPT|A132INTERNAL|12\.345678|98\.765432|(-7391|-7387)(?![0-9a-f-])'
$f$;

create temp table t_ev (at numeric, seat integer, kind text) on commit drop;

-- One 30 s game of 3 with a fixed list of events at chosen clocks; returns
-- all stored times and scores. p_pattern says how often somebody WITHOUT a
-- place in the room asks in between: it must not matter.
create function pg_temp.sim(p_seed double precision, p_pattern text)
returns text
language plpgsql
as $f$
declare
  t0 constant timestamptz := date_trunc('second', clock_timestamp());
  v_room uuid;
  v_t numeric := 0;
  v_next numeric;
  v_seat integer;
  v_p private.room_players;
  v_round private.room_rounds;
  e record;
  v_x double precision;
begin
  delete from private.rooms;
  delete from private.room_attempts;
  v_room := pg_temp.mk(array['G1', 'G2', 'G3'], 'a132_a', null, 30);
  update private.rooms set created_at = t0, last_activity_at = t0 where id = v_room;
  update private.room_players set joined_at = t0, last_seen_at = t0 where room_id = v_room;
  perform private.room_start_game(v_room, t0);
  perform setseed(p_seed);
  delete from t_ev;
  -- seat 1 stays to the end; 2 and 3 have gaps; guesses at random moments
  insert into t_ev
  select round((s.i * 6 + random() * 3)::numeric, 3), s.seat, case when random() < 0.35 then 'guess' else 'look' end
  from (select i, seat from generate_series(0, 28) i cross join generate_series(1, 3) seat) s;
  delete from t_ev where seat = 2 and at between 40 and 40 + 100 * abs(p_seed);
  delete from t_ev where seat = 3 and at > 90 - 60 * abs(p_seed);
  for e in select * from t_ev order by at, seat loop
    if p_pattern = 'every second' then
      while v_t + 1 < e.at loop
        v_t := v_t + 1;
        perform private.room_advance(v_room, null, t0 + make_interval(secs => v_t::double precision));
      end loop;
    elsif p_pattern = 'random' then
      v_x := v_t + random() * 9;
      while v_x < e.at loop
        perform private.room_advance(v_room, null, t0 + make_interval(secs => v_x));
        v_x := v_x + 0.05 + random() * 9;
      end loop;
    end if;
    v_t := e.at;
    select * into v_p from private.room_players p where p.room_id = v_room and p.seat = e.seat;
    perform private.room_advance(v_room, v_p.id, t0 + make_interval(secs => v_t::double precision));
    if e.kind = 'guess' then
      insert into private.room_guesses (round_id, player_id, guessed_year, guessed_lat, guessed_lng, submitted_at)
      select rr.id, v_p.id, -7000 + (v_t)::int, 13, 99, t0 + make_interval(secs => v_t::double precision)
      from private.room_rounds rr
      where rr.game_id = pg_temp.game(v_room) and rr.started_at is not null and rr.closed_at is null
      on conflict do nothing;
      perform private.room_advance(v_room, v_p.id, t0 + make_interval(secs => v_t::double precision));
    end if;
    perform private.room_mark_seen(v_p.id, t0 + make_interval(secs => v_t::double precision));
  end loop;
  perform private.room_advance(v_room, null, t0 + interval '40 minutes');
  return (select r.phase || ' ' || extract(epoch from r.closed_at - t0) from private.rooms r where r.id = v_room)
    || ' | ' || (select extract(epoch from g.finished_at - t0)::text from private.room_games g where g.room_id = v_room)
    || ' | ' || (select string_agg(concat_ws(' ', rr.round_number, extract(epoch from rr.started_at - t0), extract(epoch from rr.closed_at - t0),
         (select string_agg(concat_ws(':', p.seat, gu.guessed_year, extract(epoch from gu.submitted_at - t0), gu.round_score), ',' order by p.seat)
          from private.room_guesses gu join private.room_players p on p.id = gu.player_id where gu.round_id = rr.id)), ' / ' order by rr.round_number)
       from private.room_rounds rr where rr.game_id = pg_temp.game(v_room));
end;
$f$;

create temp table t_shape (phase text primary key, keys text[]) on commit drop;
insert into t_shape values
  ('base', array['status', 'unchanged', 'version', 'server_now', 'connected', 'connected[]',
    'room', 'room.room_id', 'room.code', 'room.kind', 'room.phase', 'room.max_players', 'room.owner_seat',
    'room.settings', 'room.settings.era_ids', 'room.settings.era_ids[]', 'room.settings.region_id', 'room.settings.kind',
    'room.settings.round_time_limit_seconds', 'me', 'me.seat', 'players', 'players[]', 'players[].seat',
    'players[].join_no', 'players[].display_name', 'players[].avatar_id', 'players[].is_guest', 'players[].ready']),
  ('game', array['game', 'game.game_no', 'game.round_count', 'game.players', 'game.players[]', 'game.players[].seat',
    'game.players[].display_name', 'game.players[].avatar_id', 'game.players[].is_guest', 'game.players[].left']);
insert into t_shape
select 'countdown', b.keys || g.keys || array['game.starts_at'] from t_shape b, t_shape g where b.phase = 'base' and g.phase = 'game';
insert into t_shape
select 'playing', b.keys || g.keys || array['game.round_number', 'game.image', 'game.image.storage_key', 'game.image.kind',
  'game.image.width', 'game.image.height', 'game.started_at', 'game.deadline_at', 'game.submitted_seats', 'game.my_guess', 'game.standings']
from t_shape b, t_shape g where b.phase = 'base' and g.phase = 'game';
insert into t_shape
select 'result', b.keys || g.keys || array['game.round_number', 'game.image', 'game.image.storage_key', 'game.image.kind',
  'game.image.width', 'game.image.height', 'game.skip_from', 'game.ends_at', 'game.closest_seats', 'game.closest_seats[]',
  'game.standings', 'game.standings[]', 'game.standings[].seat', 'game.standings[].total_score', 'game.standings[].rank',
  'game.standings[].previous_rank', 'game.answer', 'game.results', 'game.results[]']
  || (select array_agg('game.answer.' || k) from unnest(array['year_min', 'year_max', 'lat', 'lng', 'acceptance_radius_km',
      'location_label_tr', 'location_label_en', 'result_title_tr', 'result_title_en', 'source_url', 'author', 'license',
      'ai_model', 'ai_generated_on']) k)
  || (select array_agg('game.results[].' || k) from unnest(array['seat', 'guess', 'guess.year', 'guess.lat', 'guess.lng', 'timed_out',
      'year_score', 'location_score', 'round_score', 'year_error', 'distance_km']) k)
from t_shape b, t_shape g where b.phase = 'base' and g.phase = 'game';
insert into t_shape
select 'finished', b.keys || g.keys || array['game.ends_at', 'game.rounds', 'game.rounds[]', 'game.rounds[].round_number',
  'game.standings', 'game.standings[]', 'game.standings[].seat', 'game.standings[].total_score', 'game.standings[].rank',
  'game.standings[].time_ms', 'game.rounds[].results[].time_ms', 'game.rounds[].story', 'game.rounds[].story.story_tr',
  'game.rounds[].story.story_en', 'game.rounds[].story.story_source_url']
  || (select array_agg('game.rounds[].' || substr(k, 6)) from unnest(r.keys) k
      where k ~ '^game\.(image|answer|results|closest_seats)')
from t_shape b, t_shape g, t_shape r where b.phase = 'base' and g.phase = 'game' and r.phase = 'result';

create function pg_temp.shape_of(p_phase text)
returns text[]
language sql
as $f$
  select keys from t_shape where phase = p_phase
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
  select pg_temp.uid('M' || i), 'authenticated', 'authenticated', 'a13-2-m' || i || '@example.invalid', false, now()
  from generate_series(1, 3) i;
  insert into public.eras (id, sort_order, is_active)
  select 'a132_' || e, 9200 + ord, true from unnest(array['a', 'b', 'c', 'd', 'z']) with ordinality x(e, ord);
  insert into public.regions (id, sort_order, is_active, scoring_scale_km) values ('a132_region', 9132, true, 200);

  -- a: 1-12, b: 13-22, c: 23-26 (only 4), d: 27-35, z: 36-40 (the daily set)
  insert into public.images (id, kind, status, era_id, region_id, country_code, storage_key, width, height, internal_title)
  select pg_temp.img(n), 'real', 'published',
         case when n <= 12 then 'a132_a' when n <= 22 then 'a132_b' when n <= 26 then 'a132_c' when n <= 35 then 'a132_d' else 'a132_z' end,
         'a132_region', 'MM', md5('a132-test-img-' || n) || '.webp', 1600, 1000 + n, 'A132INTERNAL ' || n
  from generate_series(1, 40) n;
  insert into public.image_answers
    (image_id, kind, year_min, year_max, lat, lng, acceptance_radius_km, location_label_tr, location_label_en,
     result_title_tr, result_title_en, source_url, author, license, story_tr, story_en, story_source_url, theme_tags)
  select pg_temp.img(n), 'real', -7391, -7387, 12.345678, 98.765432, 7.25, 'A132SECRET yer', 'A132SECRET place',
         'A132SECRET baslik ' || n, 'A132SECRET title ' || n, 'https://example.org/A132SECRET/' || n, 'A132SECRET author', 'CC0',
         'A132STORY tr ' || n, 'A132STORY en ' || n, 'https://example.org/A132STORY/' || n, array['a132tag']
  from generate_series(1, 40) n;
  insert into public.image_hints (image_id, position, title_tr, title_en, body_tr, body_en)
  select pg_temp.img(n), p, 'A132HINT', 'A132HINT', 'A132HINT', 'A132HINT' from generate_series(1, 40) n cross join generate_series(1, 3) p;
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

-- ===========================================================================
-- T1. Who may call
-- ===========================================================================
do $do$
declare
  v_a uuid;
  v_r jsonb;
  v_p private.room_players;
  v_call text;
  v_name text;
  v_actor text;
  v_want text;
  v_ver integer;
begin
  v_a := pg_temp.mk(array['G1', 'G2', 'G3', 'G4', 'M1']);
  perform pg_temp.leave('G3', v_a);
  v_p := pg_temp.pl(v_a, 'G4');
  perform pg_temp.kick('G1', v_a, v_p.seat, v_p.join_no);
  v_ver := pg_temp.ver(v_a);
  foreach v_call in array array[
    format('select public.start_room(%L)', v_a),
    format('select public.submit_room_guess(%L, 1, 1900, 1, 1)', v_a),
    format('select public.skip_room_result(%L, 1)', v_a),
    format('select public.reopen_room(%L)', v_a)]
  loop
    v_name := substring(v_call from 'public\.([a-z_]+)');
    foreach v_actor in array array['NONE', 'NOSUB', 'anon', 'service_role', 'X', 'G5', 'G3', 'G4']
    loop
      v_want := case when v_actor in ('anon', 'service_role') then '42501:permission denied for function ' || v_name
                     when v_actor in ('NONE', 'NOSUB') then '42501:not_authenticated' else 'P0002:room_not_found' end;
      perform pg_temp.eq('T1.' || v_name || '.' || v_actor, v_name || ' refused for ' || v_actor
        || case v_actor when 'X' then ' (deleted account)' when 'G5' then ' (stranger)' when 'G3' then ' (left)' when 'G4' then ' (removed)' else '' end,
        pg_temp.s(pg_temp.call_as(v_actor, v_call)), v_want);
    end loop;
    perform pg_temp.eq('T1.' || v_name || '.missing', v_name || ': a missing room gives the same answer',
      pg_temp.s(pg_temp.call_as('G2', replace(v_call, v_a::text, gen_random_uuid()::text))), 'P0002:room_not_found');
    perform pg_temp.eq('T1.' || v_name || '.null', v_name || ': null room',
      pg_temp.s(pg_temp.call_as('G2', replace(v_call, quote_literal(v_a), 'null'))), 'P0002:room_not_found');
    foreach v_actor in array array['G2', 'M1']
    loop
      perform pg_temp.eq('T1.' || v_name || '.other.' || v_actor, v_name || ' in the lobby by a player who is not the owner',
        pg_temp.s(pg_temp.call_as(v_actor, v_call)),
        case v_name when 'submit_room_guess' then '55000:round_closed' else '55000:not_room_owner' end);
    end loop;
  end loop;
  v_r := pg_temp.skip('G1', v_a, 1);
  perform pg_temp.chk('T1.owner.skip', 'the owner skips in the lobby: nothing happens, the state comes back',
    pg_temp.s(v_r) = 'ok' and v_r->'resp'->'room'->>'phase' = 'lobby', v_r::text);
  v_r := pg_temp.reopen('G1', v_a);
  perform pg_temp.chk('T1.owner.reopen', 'the owner reopens a room that is in the lobby: nothing happens',
    pg_temp.s(v_r) = 'ok' and v_r->'resp'->'room'->>'phase' = 'lobby', v_r::text);
  perform pg_temp.eq('T1.unchanged', 'none of these calls changed the room', pg_temp.ver(v_a)::text, v_ver::text);
  foreach v_actor in array array['authenticated', 'anon', 'service_role']
  loop
    perform pg_temp.chk('T1.table.' || v_actor, 'private.room_game_players closed to ' || v_actor,
      not has_table_privilege(v_actor, 'private.room_game_players', 'SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER')
      and pg_temp.call_as(case v_actor when 'authenticated' then 'G1' else v_actor end,
            'select to_jsonb(count(*)) from private.room_game_players')->>'state' = '42501');
  end loop;
  perform pg_temp.chk('T1.rls', 'RLS on, no policy: private.room_game_players',
    (select relrowsecurity from pg_class where oid = 'private.room_game_players'::regclass)
    and not exists (select 1 from pg_policies where schemaname = 'private'));
end;
$do$;

-- ===========================================================================
-- T2. start_room and the countdown
-- ===========================================================================
do $do$
declare
  v_a uuid;
  v_r jsonb;
  v_ver integer;
  v_g jsonb;
begin
  perform pg_temp.reset();
  v_a := pg_temp.mk(array['G1']);
  perform pg_temp.eq('T2.01', 'alone', pg_temp.s(pg_temp.start('G1', v_a)), '55000:not_enough_players');
  perform pg_temp.enter('G2', pg_temp.code(v_a));
  perform pg_temp.seen(v_a, 'G2', interval '26 seconds');
  perform pg_temp.eq('T2.02', 'the other one is disconnected', pg_temp.s(pg_temp.start('G1', v_a)), '55000:not_enough_players');
  perform pg_temp.enter('G3', pg_temp.code(v_a));
  v_ver := pg_temp.ver(v_a);
  v_r := pg_temp.start('G1', v_a);
  v_g := pg_temp.g(v_r);
  perform pg_temp.shape('T2.03', 'countdown: exact key set (no round, no photo)', v_r->'resp', pg_temp.shape_of('countdown'));
  perform pg_temp.chk('T2.04', 'countdown: 3 s from the start, game 1 of 5 rounds, version grew',
    v_r->'resp'->'room'->>'phase' = 'countdown' and v_g->>'game_no' = '1' and v_g->>'round_count' = '5'
    and (v_g->>'starts_at')::timestamptz = (v_r->'resp'->>'server_now')::timestamptz + interval '3 seconds'
    and pg_temp.ver(v_a) = v_ver + 1, v_r::text);
  perform pg_temp.chk('T2.05', 'a disconnected player takes part too',
    (select array_agg(gp.seat order by gp.seat) = '{1,2,3}' from private.room_game_players gp where gp.game_id = pg_temp.game(v_a))
    and jsonb_array_length(v_g->'players') = 3 and not exists (select 1 from jsonb_array_elements(v_g->'players') e where (e->>'left')::boolean));
  perform pg_temp.chk('T2.06', '5 different photos of the filter chosen, none started',
    (select count(distinct rr.image_id) = 5 and bool_and(i.era_id = 'a132_a') and count(rr.started_at) = 0 and count(rr.closed_at) = 0
     from private.room_rounds rr join public.images i on i.id = rr.image_id where rr.game_id = pg_temp.game(v_a)));
  perform pg_temp.eq('T2.07', 'start twice', pg_temp.s(pg_temp.start('G1', v_a)), '55000:room_not_in_lobby');
  perform pg_temp.eq('T2.08', 'still one game', (select count(*)::text from private.room_games where room_id = v_a), '1');
  perform pg_temp.eq('T2.09', 'a new person cannot enter now', pg_temp.s(pg_temp.enter('G4', pg_temp.code(v_a))), 'in_progress');
  perform pg_temp.eq('T2.10', 'settings are closed', pg_temp.s(pg_temp.call_as('G1',
    format('select public.update_room_settings(%L, null, null, null, 30)', v_a))), '55000:room_not_in_lobby');
  perform pg_temp.eq('T2.11', 'nobody can be removed', pg_temp.s(pg_temp.kick('G1', v_a, 2, 2)), '55000:room_not_in_lobby');
  perform pg_temp.eq('T2.12', 'a guess during the countdown', pg_temp.s(pg_temp.guess('G1', v_a, 1)), '55000:round_closed');
  perform pg_temp.eq('T2.13', 'reopen during the countdown', pg_temp.s(pg_temp.reopen('G1', v_a)), '55000:game_not_finished');
  perform pg_temp.pass(v_a, 2);
  perform pg_temp.state('G1', v_a);
  perform pg_temp.eq('T2.14', '2 s: still counting', pg_temp.phase(v_a), 'countdown');
  -- leaving now = never took part
  perform pg_temp.leave('G3', v_a);
  v_r := pg_temp.state('G1', v_a);
  perform pg_temp.chk('T2.15', 'who leaves during the countdown is not in the game at all',
    jsonb_array_length(pg_temp.g(v_r)->'players') = 2
    and not exists (select 1 from private.room_game_players gp where gp.game_id = pg_temp.game(v_a) and gp.seat = 3), v_r::text);

  -- not enough photos: nothing is written
  perform pg_temp.reset();
  v_a := pg_temp.mk(array['G1', 'G2'], 'a132_c');
  v_ver := pg_temp.ver(v_a);
  perform pg_temp.eq('T2.16', '4 photos in the filter', pg_temp.s(pg_temp.start('G1', v_a)), '55000:not_enough_images');
  perform pg_temp.chk('T2.17', '... the room stays in the lobby, no game row',
    pg_temp.phase(v_a) = 'lobby' and pg_temp.ver(v_a) = v_ver and pg_temp.game(v_a) is null);

  -- the 6 hour life must hold the longest game: 3 + 5 * (3 + 60 + 2 + 10) = 378 s
  perform pg_temp.eq('T2.18', 'longest game with 60 s and 120 s rounds',
    private.room_longest_game(60) || ' ' || private.room_longest_game(120), '00:06:18 00:11:18');
  perform pg_temp.reset();
  v_a := pg_temp.mk(array['G1', 'G2']);
  update private.rooms set created_at = clock_timestamp() - interval '6 hours' + interval '377 seconds' where id = v_a;
  perform pg_temp.eq('T2.19', 'too little life left', pg_temp.s(pg_temp.start('G1', v_a)), '55000:room_expiring');
  update private.rooms set created_at = clock_timestamp() - interval '6 hours' + interval '383 seconds' where id = v_a;
  perform pg_temp.eq('T2.20', 'just enough life left', pg_temp.s(pg_temp.start('G1', v_a)), 'ok');
  -- ... and a game nobody touches still finishes inside the 6 hours
  perform private.room_advance(v_a, null, (select created_at from private.rooms where id = v_a) + interval '6 hours' - interval '1 millisecond');
  perform pg_temp.chk('T2.21', 'it finishes before the room ends',
    pg_temp.phase(v_a) = 'finished' and (select finished_at is not null from private.room_games where room_id = v_a), pg_temp.phase(v_a));
end;
$do$;

-- ===========================================================================
-- T3. A round: guesses, secrecy, closing, scores
-- ===========================================================================
do $do$
declare
  v_a uuid;
  v_r jsonb;
  v_g jsonb;
  v_rd private.room_rounds;
  v_t timestamptz;
  v_ver integer;
  v_n integer;
  v_free uuid;
  v_calls text[];
  v_call text;
  v_who text;
  v_from integer;
  v_names text[];
  v_all text[];
  s record;
begin
  perform pg_temp.reset();
  v_a := pg_temp.mk(array['G1', 'G2', 'M1']);
  perform pg_temp.start('G1', v_a);
  select phase_ends_at into v_t from private.rooms where id = v_a;
  perform pg_temp.pass(v_a, 3.4);
  v_t := v_t - interval '3.4 seconds';
  v_r := pg_temp.state('G2', v_a);
  v_g := pg_temp.g(v_r);
  v_rd := pg_temp.rd(v_a, 1);
  perform pg_temp.shape('T3.01', 'playing: exact key set (no answer, no score, no story)', v_r->'resp', pg_temp.shape_of('playing'));
  perform pg_temp.chk('T3.02', 'round 1 opened at the written time, not when somebody asked; deadline = + 3 s + 60 s',
    v_rd.started_at = v_t and v_rd.deadline_at = v_t + interval '63 seconds'
    and (v_g->>'started_at')::timestamptz = v_t and (v_g->>'deadline_at')::timestamptz = v_rd.deadline_at
    and (select phase_ends_at from private.rooms where id = v_a) = v_t + interval '65 seconds', v_g::text);
  perform pg_temp.chk('T3.03', 'the photo of round 1, nobody has sent yet, no ranking yet',
    v_g->'image' = (select jsonb_build_object('storage_key', i.storage_key, 'kind', 'real', 'width', i.width, 'height', i.height)
                    from public.images i where i.id = v_rd.image_id)
    and v_g->>'round_number' = '1' and v_g->'submitted_seats' = '[]' and v_g->'my_guess' = 'null' and v_g->'standings' = '[]', v_g::text);

  -- input
  perform pg_temp.eq('T3.04', 'empty guess before the deadline', pg_temp.s(pg_temp.guess('G1', v_a, 1, null, null, null)), '22023:guess_incomplete');
  perform pg_temp.eq('T3.05', 'year only', pg_temp.s(pg_temp.guess('G1', v_a, 1, 1900, null, null)), '22023:guess_incomplete');
  perform pg_temp.eq('T3.06', 'no year', pg_temp.s(pg_temp.guess('G1', v_a, 1, null, 1, 1)), '22023:guess_incomplete');
  perform pg_temp.eq('T3.07', 'year out of range', pg_temp.s(pg_temp.guess('G1', v_a, 1, 2101, 1, 1)), '22023:invalid_year');
  perform pg_temp.eq('T3.08', 'latitude NaN', pg_temp.s(pg_temp.guess('G1', v_a, 1, 1900, 'NaN', 1)), '22023:invalid_latitude');
  perform pg_temp.eq('T3.09', 'latitude 90.1', pg_temp.s(pg_temp.guess('G1', v_a, 1, 1900, 90.1, 1)), '22023:invalid_latitude');
  perform pg_temp.eq('T3.10', 'longitude infinity', pg_temp.s(pg_temp.guess('G1', v_a, 1, 1900, 1, 'Infinity')), '22023:invalid_longitude');
  foreach v_n in array array[0, 2, 5, 6, null]
  loop
    perform pg_temp.eq('T3.11.' || coalesce(v_n::text, 'null'), 'a round that is not open', pg_temp.s(pg_temp.guess('G1', v_a, v_n)), '55000:round_closed');
  end loop;
  perform pg_temp.eq('T3.12', 'none of these was stored', (select count(*)::text from private.room_guesses), '0');

  -- the first guess
  v_ver := pg_temp.ver(v_a);
  v_r := pg_temp.guess('G1', v_a, 1, -7300, 12.5, 98.9);
  perform pg_temp.eq('T3.13', 'the answer to a guess is only {accepted: true}', (v_r->'resp')::text, '{"accepted": true}');
  perform pg_temp.eq('T3.14', 'a second guess', pg_temp.s(pg_temp.guess('G1', v_a, 1, 1, 1, 1)), '55000:round_already_guessed');
  perform pg_temp.chk('T3.15', 'stored without any score (O1)',
    (select count(*) = 1 and bool_and(year_score is null and location_score is null and round_score is null and distance_km is null
            and guessed_year = -7300 and not timed_out) from private.room_guesses));
  perform pg_temp.eq('T3.16', 'the others notice: version', pg_temp.ver(v_a)::text, (v_ver + 1)::text);
  v_g := pg_temp.g(pg_temp.state('G1', v_a));
  perform pg_temp.chk('T3.17', 'I see my own guess', v_g->'my_guess' = '{"year": -7300, "lat": 12.5, "lng": 98.9}' and v_g->'submitted_seats' = '[1]', v_g::text);
  v_r := pg_temp.state('G2', v_a);
  perform pg_temp.chk('T3.18', 'the others see only THAT I have sent',
    pg_temp.g(v_r)->'my_guess' = 'null' and pg_temp.g(v_r)->'submitted_seats' = '[1]' and v_r::text !~ '-7300(?![0-9a-f-])|98\.9', v_r::text);

  -- O1: the round is open; G1 (has guessed) and G2 (has not) call EVERY RPC.
  select max(n) into v_from from t_log;
  v_r := pg_temp.call_as('G2', 'select public.create_free_game(array[''a132_b''], null, null, null)');
  v_free := (v_r->'resp'->>'game_id')::uuid;
  perform pg_temp.eq('T3.19', 'a Free Play game beside the room (other photos)', pg_temp.s(v_r), 'in_progress');
  v_calls := array[
    'select public.count_free_game_images(array[''a132_a''], null, null)',
    'select public.create_free_game(array[''a132_b''], null, null, null)',
    format('select public.start_round(%L)', v_free),
    format('select public.reveal_hint(%L)', v_rd.id),
    format('select public.submit_guess(%L, 1900, 1, 1)', v_rd.id),
    'select public.start_daily_game()',
    'select public.get_daily_status()',
    format('select public.get_game_summary(%L)', pg_temp.game(v_a)),
    'select to_jsonb(public.create_merge_ticket())',
    'select public.claim_merge_ticket(''x'')',
    'select public.get_profile_overview()',
    'select public.export_my_data()',
    'select to_jsonb(1) from public.delete_my_account(''DELETE'')',
    'select public.get_admin_status()',
    'select public.admin_list_images()',
    'select public.admin_pool_stats()',
    format('select public.admin_get_image(%L)', v_rd.image_id),
    'select public.admin_reserve_upload()',
    format('select public.admin_complete_upload(%L, 1600, 1000, 1, 1, ''x'')', v_rd.id),
    format('select public.admin_create_image(%L, ''{}'')', v_rd.id),
    format('select public.admin_update_image(%L, 1, ''{}'')', v_rd.image_id),
    format('select public.admin_set_image_status(%L, 1, ''draft'')', v_rd.image_id),
    format('select public.resume_game(%L)', pg_temp.game(v_a)),
    'select public.set_profile()',
    'select public.check_nickname(''Pusula'')',
    format('select public.admin_delete_draft_images(array[%L]::uuid[])', v_rd.image_id),
    'select public.admin_list_file_removals()',
    'select public.admin_finish_file_removals(array[''x''])',
    'select public.create_room()',
    format('select public.update_room_settings(%L, null, null, null, 60)', v_a),
    format('select public.join_room(%L)', pg_temp.code(v_a)),
    format('select public.set_room_identity(%L, ''Pusula'')', v_a),
    format('select public.set_room_ready(%L, true)', v_a),
    format('select public.kick_room_player(%L, 2, 2)', v_a),
    format('select public.get_room_state(%L)', v_a),
    format('select public.start_room(%L)', v_a),
    format('select public.submit_room_guess(%L, 1, null, null, null)', v_a),
    format('select public.skip_room_result(%L, 1)', v_a),
    format('select public.reopen_room(%L)', v_a)];
  foreach v_who in array array['G1', 'G2']
  loop
    foreach v_call in array v_calls loop
      perform pg_temp.call_as(v_who, v_call);
    end loop;
  end loop;
  perform pg_temp.leave('M1', v_a); -- the 40th; the round stays open for G2
  perform pg_temp.eq('T3.20', 'the round is still open after all these calls', pg_temp.phase(v_a), 'playing 1');
  select array_agg(distinct substring(l.call from 'public\.([a-z_]+)') order by substring(l.call from 'public\.([a-z_]+)')) into v_names
  from t_log l where l.n > v_from;
  select array_agg(p.proname::text order by p.proname::text) into v_all
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and has_function_privilege('authenticated', p.oid, 'EXECUTE')
    and not exists (select 1 from pg_depend d where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e');
  perform pg_temp.chk('T3.21', 'all 40 RPCs were called', v_names = v_all and cardinality(v_all) = 40,
    format('not called %s, unknown %s, %s in all', (select array_agg(x) from unnest(v_all) x where x <> all (v_names)),
           (select array_agg(x) from unnest(v_names) x where x <> all (v_all)), cardinality(v_all)));
  perform pg_temp.chk('T3.22', 'O1: open round, all 40 RPCs, two players: no trace of an answer',
    not exists (select 1 from t_log l where l.n > v_from and pg_temp.leaks(l.res::text)),
    (select left(string_agg(l.actor || ' ' || l.call, ' ; '), 500) from t_log l where l.n > v_from and pg_temp.leaks(l.res::text)));
  perform pg_temp.chk('T3.23', 'O1: no score key in any room answer of the open round',
    not exists (select 1 from t_log l where l.n > v_from and l.call ~ '_room' and l.res::text ~ '(year_score|location_score|round_score|distance_km|year_error|total_score)'));
  perform pg_temp.chk('T3.24', 'O5: the next 4 photos are in no answer so far',
    not exists (select 1 from t_log l where l.res::text ~ (select pg_temp.keys_of(v_a, 2, 5))));
  perform pg_temp.chk('T3.25', 'the scan does find a mark (self check)',
    pg_temp.leaks('{"lat": 12.345678}') and pg_temp.leaks('{"year_min": -7391}') and not pg_temp.leaks('0000-7391-4000')
    and exists (select 1 from t_log l where l.res::text ~ (select pg_temp.keys_of(v_a, 1, 1))));
  perform pg_temp.eq('T3.26', 'still no score in the table', (select count(*)::text from private.room_guesses where round_score is not null), '0');

  -- the last guess closes the round
  perform pg_temp.pass(v_a, 1);
  v_r := pg_temp.guess('G2', v_a, 1, -7389, 12.345678, 98.765432);
  perform pg_temp.eq('T3.27', 'the last guess: also only {accepted: true}', (v_r->'resp')::text, '{"accepted": true}');
  v_rd := pg_temp.rd(v_a, 1);
  perform pg_temp.chk('T3.28', 'closed at the moment of the last guess; result for 10 s',
    pg_temp.phase(v_a) = 'result 1' and v_rd.closed_at = (select max(submitted_at) from private.room_guesses where round_id = v_rd.id)
    and (select phase_ends_at from private.rooms where id = v_a) = v_rd.closed_at + interval '10 seconds', v_rd::text);
  v_r := pg_temp.state('G1', v_a);
  v_g := pg_temp.g(v_r);
  perform pg_temp.shape('T3.29', 'result: exact key set (answer and scores, no story)', v_r->'resp', pg_temp.shape_of('result'));
  select * into s from private.score_round_with_scale(-7391, -7387, 12.345678, 98.765432, 7.25, -7300, 12.5, 98.9, 0, 1500);
  perform pg_temp.chk('T3.30', 'my line: the scores of the shared formula with the world scale',
    pg_temp.res(v_g, 1) = jsonb_build_object('seat', 1, 'guess', '{"year": -7300, "lat": 12.5, "lng": 98.9}'::jsonb, 'timed_out', false,
      'year_score', s.year_score, 'location_score', s.location_score, 'round_score', s.total_score, 'year_error', 87, 'distance_km', s.distance_km)
    and s.total_score between 1 and 9999, pg_temp.res(v_g, 1)::text);
  perform pg_temp.chk('T3.31', 'a perfect guess: 10000, closest', (pg_temp.res(v_g, 2)->>'round_score') = '10000' and v_g->'closest_seats' = '[2]', v_g::text);
  perform pg_temp.chk('T3.32', 'who left without a guess has no line, but is still in the game ("left")',
    jsonb_array_length(v_g->'results') = 2 and pg_temp.res(v_g, 3) is null
    and exists (select 1 from jsonb_array_elements(v_g->'players') e where e->>'seat' = '3' and (e->>'left')::boolean), v_g::text);
  perform pg_temp.eq('T3.33', 'ranking: points first; no previous rank after round 1',
    pg_temp.ranks(v_g) || ' ' || (v_g->'standings'->0->'previous_rank')::text, '2:10000:1 1:' || s.total_score || ':2 3:0:3 null');
  perform pg_temp.chk('T3.34', 'answer = the shared answer view; skip from + 5 s, ends + 10 s',
    v_g->'answer' = private.answer_view(v_rd.image_id) and (v_g->>'skip_from')::timestamptz = v_rd.closed_at + interval '5 seconds'
    and (v_g->>'ends_at')::timestamptz = v_rd.closed_at + interval '10 seconds', v_g::text);
  perform pg_temp.chk('T3.35', 'O5: the next photo is not in the result', v_r::text !~ pg_temp.keys_of(v_a, 2, 5));
  perform pg_temp.chk('T3.36', 'no story before the end', v_r::text !~ 'A132STORY|story|A132HINT');
  perform pg_temp.eq('T3.37', 'a guess during the result', pg_temp.s(pg_temp.guess('G2', v_a, 1)), '55000:round_closed');
  perform pg_temp.eq('T3.38', 'reopen during the result', pg_temp.s(pg_temp.reopen('G1', v_a)), '55000:game_not_finished');
  -- the small answer
  v_r := pg_temp.state('G1', v_a, pg_temp.ver(v_a));
  perform pg_temp.shape('T3.39', 'same version: the small answer, without the game',
    v_r->'resp', array['status', 'unchanged', 'version', 'server_now', 'connected', 'connected[]']);
end;
$do$;

-- ===========================================================================
-- T4. The deadline, on the server clock only (O8)
-- ===========================================================================
do $do$
declare
  v_a uuid;
  v_rd private.room_rounds;
  v_end timestamptz;
  v_r jsonb;
  v_game uuid;
begin
  perform pg_temp.reset();
  v_a := pg_temp.mk(array['G1', 'G2', 'G3'], 'a132_a', null, 30);
  perform pg_temp.go(v_a, array['G1', 'G2', 'G3']);
  v_rd := pg_temp.rd(v_a, 1);
  perform pg_temp.shift(v_a, v_rd.deadline_at - clock_timestamp() - interval '1 second');
  perform pg_temp.eq('T4.01', '1 s before the deadline: "time is up" is refused', pg_temp.s(pg_temp.guess('G1', v_a, 1, null, null, null)), '22023:guess_incomplete');
  perform pg_temp.shift(v_a, interval '1 second');
  perform pg_temp.eq('T4.02', 'just after the deadline: "time is up" is taken', (pg_temp.guess('G1', v_a, 1, null, null, null)->'resp')::text, '{"accepted": true}');
  v_rd := pg_temp.rd(v_a, 1);
  perform pg_temp.shift(v_a, v_rd.deadline_at + interval '1.4 seconds' - clock_timestamp());
  perform pg_temp.eq('T4.03', '1.4 s after the deadline: a real guess still counts', (pg_temp.guess('G2', v_a, 1)->'resp')::text, '{"accepted": true}');
  perform pg_temp.eq('T4.04', '... and the round waits for the third', pg_temp.phase(v_a), 'playing 1');
  v_rd := pg_temp.rd(v_a, 1);
  perform pg_temp.shift(v_a, v_rd.deadline_at + interval '2.01 seconds' - clock_timestamp());
  v_rd := pg_temp.rd(v_a, 1);
  perform pg_temp.eq('T4.05', '2.01 s after the deadline: too late', pg_temp.s(pg_temp.guess('G3', v_a, 1)), '55000:round_closed');
  perform pg_temp.state('G3', v_a);
  perform pg_temp.chk('T4.06', 'closed exactly at the deadline + 2 s, whoever asked and when',
    (pg_temp.rd(v_a, 1)).closed_at = v_rd.deadline_at + interval '2 seconds', (pg_temp.rd(v_a, 1))::text);
  v_r := pg_temp.g(pg_temp.state('G3', v_a));
  perform pg_temp.chk('T4.07', 'the late one and the empty one: 0 points, no guess, no distance; the one in the tolerance scored',
    pg_temp.res(v_r, 3) = '{"seat": 3, "guess": null, "timed_out": true, "year_score": 0, "location_score": 0, "round_score": 0, "year_error": null, "distance_km": null}'
    and pg_temp.res(v_r, 1)->'timed_out' = 'true' and (pg_temp.res(v_r, 2)->>'round_score')::int > 0, (v_r->'results')::text);

  -- the exact boundary, with chosen clocks
  perform private.room_advance(v_a, null, (pg_temp.room(v_a)).phase_ends_at - interval '1 microsecond');
  perform pg_temp.eq('T4.08', '1 microsecond before the end of the result', pg_temp.phase(v_a), 'result 1');
  v_end := (pg_temp.room(v_a)).phase_ends_at;
  perform private.room_advance(v_a, null, v_end);
  perform pg_temp.chk('T4.09', 'exactly at the end: round 2 opens then',
    pg_temp.phase(v_a) = 'playing 2' and (pg_temp.rd(v_a, 2)).started_at = v_end);
  v_end := (pg_temp.rd(v_a, 2)).deadline_at + interval '2 seconds';
  perform private.room_advance(v_a, null, v_end - interval '1 microsecond');
  perform pg_temp.eq('T4.10', 'round 2, 1 microsecond before deadline + 2 s', pg_temp.phase(v_a), 'playing 2');

  -- one request much later applies all steps with the written times
  perform private.room_advance(v_a, null, v_end + interval '3 minutes');
  v_game := pg_temp.game(v_a);
  perform pg_temp.chk('T4.11', 'one late request: 3 rounds and the end, each at its written time (35 s + 10 s)',
    pg_temp.phase(v_a) = 'finished'
    and (select array_agg(extract(epoch from rr.closed_at - v_end)::int order by rr.round_number) = '{0,45,90,135}'
         from private.room_rounds rr where rr.game_id = v_game and rr.round_number >= 2)
    and (select array_agg(extract(epoch from rr.started_at - v_end)::int order by rr.round_number) = '{-35,10,55,100}'
         from private.room_rounds rr where rr.game_id = v_game and rr.round_number >= 2)
    and (select finished_at from private.room_games where id = v_game) = v_end + interval '145 seconds'
    and (pg_temp.room(v_a)).phase_ends_at = v_end + interval '145 seconds' + interval '15 minutes', (pg_temp.room(v_a))::text);
  perform private.room_advance(v_a, null, v_end + interval '145 seconds' + interval '15 minutes');
  perform pg_temp.chk('T4.12', 'the final screen ends after 15 min: the room closes then',
    (pg_temp.room(v_a)).closed_at = v_end + interval '145 seconds' + interval '15 minutes');
end;
$do$;

-- ===========================================================================
-- T5. "Next now" (O14)
-- ===========================================================================
do $do$
declare
  v_a uuid;
  v_r jsonb;
  v_ver integer;
  v_t timestamptz;
begin
  perform pg_temp.reset();
  v_a := pg_temp.mk(array['G1', 'G2']);
  perform pg_temp.go(v_a, array['G1', 'G2']);
  perform pg_temp.eq('T5.01', 'skip while the round is open: nothing happens',
    pg_temp.s(pg_temp.skip('G1', v_a, 1)) || ' ' || pg_temp.phase(v_a), 'ok playing 1');
  perform pg_temp.guess('G1', v_a, 1);
  perform pg_temp.guess('G2', v_a, 1);
  perform pg_temp.shift(v_a, (pg_temp.rd(v_a, 1)).closed_at + interval '4.2 seconds' - clock_timestamp());
  v_ver := pg_temp.ver(v_a);
  perform pg_temp.eq('T5.02', '4.2 s after the result opened', pg_temp.s(pg_temp.skip('G1', v_a, 1)), '55000:too_early');
  perform pg_temp.eq('T5.03', '... the round did not change', pg_temp.phase(v_a) || ' ' || pg_temp.ver(v_a), 'result 1 ' || v_ver);
  perform pg_temp.shift(v_a, interval '0.8 seconds');
  perform pg_temp.eq('T5.04', 'not the owner', pg_temp.s(pg_temp.skip('G2', v_a, 1)), '55000:not_room_owner');
  perform pg_temp.eq('T5.05', 'another round number, or none',
    pg_temp.s(pg_temp.skip('G1', v_a, 2)) || pg_temp.s(pg_temp.skip('G1', v_a, 0)) || pg_temp.s(pg_temp.skip('G1', v_a, null)) || ' ' || pg_temp.phase(v_a),
    'okokok result 1');
  v_r := pg_temp.skip('G1', v_a, 1);
  perform pg_temp.chk('T5.06', 'after 5 s: round 2 opens at the click',
    pg_temp.phase(v_a) = 'playing 2' and (pg_temp.rd(v_a, 2)).started_at = (v_r->'resp'->>'server_now')::timestamptz
    and pg_temp.g(v_r)->>'round_number' = '2', v_r::text);
  perform pg_temp.guess('G1', v_a, 2);
  perform pg_temp.guess('G2', v_a, 2);
  perform pg_temp.pass(v_a, 6);
  v_t := (pg_temp.room(v_a)).phase_ends_at;
  v_r := pg_temp.skip('G1', v_a, 1);
  perform pg_temp.chk('T5.07', 'a late click with the old number does not skip the next result',
    pg_temp.s(v_r) = 'ok' and pg_temp.phase(v_a) = 'result 2' and (pg_temp.room(v_a)).phase_ends_at = v_t);
  for i in 2..4 loop
    perform pg_temp.skip('G1', v_a, i);
    perform pg_temp.guess('G1', v_a, i + 1);
    perform pg_temp.guess('G2', v_a, i + 1);
    perform pg_temp.pass(v_a, 6);
  end loop;
  v_r := pg_temp.skip('G1', v_a, 5);
  perform pg_temp.chk('T5.08', 'after the last round the skip leads to the final screen', pg_temp.phase(v_a) = 'finished'
    and (select finished_at from private.room_games where room_id = v_a) = (v_r->'resp'->>'server_now')::timestamptz, pg_temp.phase(v_a));
  perform pg_temp.eq('T5.09', 'skip on the final screen: nothing happens', pg_temp.s(pg_temp.skip('G1', v_a, 5)) || ' ' || pg_temp.phase(v_a), 'ok finished');
end;
$do$;

-- ===========================================================================
-- T6. The final screen, play again, photo choice
-- ===========================================================================
do $do$
declare
  v_a uuid;
  v_b uuid;
  v_r jsonb;
  v_g jsonb;
  v_game uuid;
  v_first uuid[];
  v_second uuid[];
  v_third uuid[];
  v_ver integer;
  v_n integer;
  v_day date;
  s record;
begin
  perform pg_temp.reset();
  v_a := pg_temp.mk(array['G1', 'G2'], 'a132_a', 'a132_region');
  perform pg_temp.go(v_a, array['G1', 'G2']);
  for i in 1..5 loop
    perform pg_temp.pass(v_a, 4, array['G1', 'G2']);
    perform pg_temp.guess('G1', v_a, i, -7389, 13, 99);
    perform pg_temp.pass(v_a, 6, array['G1', 'G2']);
    if i <> 3 then
      perform pg_temp.guess('G2', v_a, i, -7389, 12.4, 98.7);
    else
      perform pg_temp.pass(v_a, 60, array['G1', 'G2']); -- round 3: G2 looks but sends nothing
    end if;
    if i = 1 then
      select gu.* into s from private.room_guesses gu join private.room_players p on p.id = gu.player_id
      where p.seat = 1 and gu.round_id = (pg_temp.rd(v_a, 1)).id;
      perform pg_temp.eq('T6.01', 'region room: location scored with the scale of the region (200 km)', s.location_score::text,
        (select x.location_score::text from private.score_round_with_scale(-7391, -7387, 12.345678, 98.765432, 7.25, -7389, 13, 99, 0, 200) x));
    end if;
    if i < 5 then
      perform pg_temp.pass(v_a, 10.01, array['G1', 'G2']);
      perform pg_temp.eq('T6.02.' || i, 'round ' || (i + 1) || ' opens by itself', pg_temp.phase(v_a), 'playing ' || (i + 1));
      v_g := pg_temp.g(pg_temp.state('G2', v_a));
      perform pg_temp.chk('T6.03.' || i, 'open round: the ranking as it was after round ' || i,
        pg_temp.ranks(v_g) = (select string_agg(x.seat || ':' || x.total_score || ':' || x.place, ' ' order by x.place, x.seat)
                              from private.room_standings(pg_temp.game(v_a), i) x) and jsonb_array_length(v_g->'standings') = 2);
    end if;
  end loop;
  perform pg_temp.pass(v_a, 10.01, array['G1', 'G2']);
  v_game := pg_temp.game(v_a);
  v_r := pg_temp.state('G1', v_a);
  v_g := pg_temp.g(v_r);
  perform pg_temp.shape('T6.04', 'finished: exact key set', v_r->'resp', pg_temp.shape_of('finished'));
  perform pg_temp.chk('T6.05', 'all 5 rounds with photo, answer and story',
    (select count(*) = 5 and bool_and(e->'story'->>'story_tr' like 'A132STORY tr%' and e->'answer'->>'year_min' = '-7391'
            and e->'image'->>'storage_key' = (select i.storage_key from public.images i where i.id = rr.image_id))
     from jsonb_array_elements(v_g->'rounds') e join private.room_rounds rr on rr.game_id = v_game and rr.round_number = (e->>'round_number')::int));
  perform pg_temp.chk('T6.06', 'totals = the sum of the round scores',
    (select bool_and((e->>'total_score')::int = (select sum((x->>'round_score')::int) from jsonb_array_elements(v_g->'rounds') q
        cross join jsonb_array_elements(q->'results') x where x->>'seat' = e->>'seat')) from jsonb_array_elements(v_g->'standings') e));
  perform pg_temp.chk('T6.07', 'times: photo to guess; an empty round counts in full (3 + 60 s)',
    (pg_temp.res(v_g->'rounds'->2, 2)->>'time_ms') = '63000'
    and (select bool_and((x->>'time_ms')::bigint = floor(extract(epoch from gu.submitted_at - rr.started_at) * 1000)
                         and (x->>'time_ms')::bigint >= case x->>'seat' when '1' then 4000 else 10000 end)
         from jsonb_array_elements(v_g->'rounds') q cross join jsonb_array_elements(q->'results') x
         join private.room_rounds rr on rr.game_id = v_game and rr.round_number = (q->>'round_number')::int
         join private.room_players p on p.room_id = v_a and p.seat = (x->>'seat')::int
         join private.room_guesses gu on gu.round_id = rr.id and gu.player_id = p.id
         where x->'timed_out' = 'false')
    and (select bool_and(abs((e->>'time_ms')::bigint - (select sum((x->>'time_ms')::bigint) from jsonb_array_elements(v_g->'rounds') q
        cross join jsonb_array_elements(q->'results') x where x->>'seat' = e->>'seat')) < 5) from jsonb_array_elements(v_g->'standings') e),
    (v_g->'standings')::text);
  perform pg_temp.eq('T6.08', 'the final screen: 15 min', ((v_g->>'ends_at')::timestamptz - (select finished_at from private.room_games where id = v_game))::text, '00:15:00');
  perform pg_temp.eq('T6.09', 'nobody new on the final screen', pg_temp.s(pg_temp.enter('G5', pg_temp.code(v_a))), 'in_progress');
  perform pg_temp.eq('T6.10', 'a guess after the end', pg_temp.s(pg_temp.guess('G1', v_a, 5)), '55000:round_closed');

  -- play again
  perform pg_temp.eq('T6.11', 'play again: only the owner', pg_temp.s(pg_temp.reopen('G2', v_a)), '55000:not_room_owner');
  update private.room_players set ready = true where room_id = v_a;
  v_r := pg_temp.reopen('G1', v_a);
  perform pg_temp.chk('T6.12', 'back in the lobby: no game key, nobody ready, same people and settings',
    v_r->'resp'->'room'->>'phase' = 'lobby' and not (v_r->'resp') ? 'game' and v_r::text !~ '"ready": true'
    and jsonb_array_length(v_r->'resp'->'players') = 2 and v_r->'resp'->'room'->'settings'->>'region_id' = 'a132_region'
    and (pg_temp.room(v_a)).phase_ends_at is null, v_r::text);
  v_ver := pg_temp.ver(v_a);
  perform pg_temp.eq('T6.13', 'a second click changes nothing', pg_temp.s(pg_temp.reopen('G1', v_a)) || pg_temp.ver(v_a), 'ok' || v_ver);
  perform pg_temp.eq('T6.14', 'now a new person may enter', pg_temp.s(pg_temp.enter('G5', pg_temp.code(v_a))), 'ok');
  select array_agg(image_id) into v_first from private.room_rounds where game_id = v_game;
  perform pg_temp.go(v_a, array['G1', 'G2', 'G5']);
  select array_agg(image_id) into v_second from private.room_rounds where game_id = pg_temp.game(v_a);
  perform pg_temp.chk('T6.15', 'second game: number 2, 5 other photos, points from zero',
    (pg_temp.room(v_a)).game_no = 2 and not v_first && v_second and cardinality(v_second) = 5
    and pg_temp.g(pg_temp.state('G1', v_a))->'standings' = '[]');
  perform private.room_advance(v_a, null, clock_timestamp() + interval '7 minutes');
  update private.rooms set phase = 'lobby', phase_ends_at = null where id = v_a;
  perform private.room_start_game(v_a, clock_timestamp());
  select array_agg(image_id) into v_third from private.room_rounds where game_id = pg_temp.game(v_a);
  perform pg_temp.chk('T6.16', 'third game: the 2 photos left of 12, then repeats',
    cardinality(v_third) = 5 and (select count(*) = 2 from unnest(v_third) x where x <> all (v_first || v_second)), v_third::text);

  -- seen photos come last: G1 and G2 played 5 of the 10 photos of era b in another room
  perform pg_temp.reset();
  v_a := pg_temp.mk(array['G1', 'G2'], 'a132_b');
  perform pg_temp.go(v_a, array['G1', 'G2']);
  perform private.room_advance(v_a, null, clock_timestamp() + interval '7 minutes');
  select array_agg(image_id) into v_first from private.room_rounds where game_id = pg_temp.game(v_a);
  v_b := pg_temp.mk(array['G1', 'G6'], 'a132_b');
  perform pg_temp.start('G1', v_b);
  select array_agg(image_id) into v_second from private.room_rounds where game_id = pg_temp.game(v_b);
  perform pg_temp.chk('T6.17', 'another room: first the photos these people have not seen in a room', not v_first && v_second);
  -- ... or in Free Play
  v_r := pg_temp.call_as('M2', 'select public.create_free_game(array[''a132_b''], null, null, null)');
  v_game := (v_r->'resp'->>'game_id')::uuid;
  for i in 1..5 loop
    v_r := pg_temp.call_as('M2', format('select public.start_round(%L)', v_game));
    perform pg_temp.call_as('M2', format('select public.submit_guess(%L, 1900, 1, 1)', v_r->'resp'->'round'->>'round_id'));
  end loop;
  select array_agg(image_id) into v_first from public.rounds where game_id = v_game;
  v_b := pg_temp.mk(array['M2', 'M3'], 'a132_b');
  perform pg_temp.start('M2', v_b);
  select array_agg(image_id) into v_second from private.room_rounds where game_id = pg_temp.game(v_b);
  perform pg_temp.chk('T6.18', '... nor in Free Play', cardinality(v_first) = 5 and cardinality(v_second) = 5 and not v_first && v_second);
  -- fewest people first: with G1 (saw 5 in rooms) and M2 (saw 5 in Free Play)
  -- the photos seen by both come after those seen by one
  v_b := pg_temp.mk(array['G2', 'M2', 'G7'], 'a132_b');
  select count(*) into v_n from (
    select i.id, (select count(distinct x.u) from (
        select ga.user_id as u from public.games ga join public.rounds ro on ro.game_id = ga.id where ro.image_id = i.id
          and ga.user_id in (pg_temp.uid('G2'), pg_temp.uid('M2'))
        union all select p.user_id from private.room_players p join private.room_game_players gp on gp.player_id = p.id
          join private.room_rounds rr on rr.game_id = gp.game_id where rr.image_id = i.id and rr.started_at is not null
          and p.user_id in (pg_temp.uid('G2'), pg_temp.uid('M2'))) x) as seen
    from public.images i where i.era_id = 'a132_b') q where q.seen < 2;
  perform pg_temp.start('G2', v_b);
  perform pg_temp.chk('T6.19', 'photos seen by fewer of the players come first',
    (select count(*) from private.room_rounds rr where rr.game_id = pg_temp.game(v_b) and (
       select count(distinct x.u) from (
        select ga.user_id as u from public.games ga join public.rounds ro on ro.game_id = ga.id where ro.image_id = rr.image_id
          and ga.user_id in (pg_temp.uid('G2'), pg_temp.uid('M2'))
        union all select p.user_id from private.room_players p join private.room_game_players gp on gp.player_id = p.id
          join private.room_rounds r2 on r2.game_id = gp.game_id where r2.image_id = rr.image_id and r2.started_at is not null
          and p.user_id in (pg_temp.uid('G2'), pg_temp.uid('M2'))) x) < 2) = least(v_n, 5), v_n::text);

  -- "used in this room" on its own: G8 saw 5 of the 10 here with G9 and the
  -- other 5 in Free Play; G9 leaves, G10 comes. Every photo is seen by one.
  perform pg_temp.reset();
  v_a := pg_temp.mk(array['G8', 'G9'], 'a132_b');
  perform pg_temp.go(v_a, array['G8', 'G9']);
  perform private.room_advance(v_a, null, clock_timestamp() + interval '7 minutes');
  select array_agg(image_id) into v_first from private.room_rounds where game_id = pg_temp.game(v_a);
  insert into public.games (user_id, mode, status, finished_at) values (pg_temp.uid('G8'), 'free', 'completed', now()) returning id into v_game;
  insert into public.rounds (game_id, round_number, image_id, started_at)
  select v_game, row_number() over (), i.id, now() from public.images i where i.era_id = 'a132_b' and i.id <> all (v_first);
  update private.rooms set phase = 'lobby', phase_ends_at = null where id = v_a;
  perform pg_temp.leave('G9', v_a);
  perform pg_temp.enter('G10', pg_temp.code(v_a));
  perform pg_temp.chk('T6.22', 'equally seen photos: those already used in this room come last',
    not v_first && private.room_pick_images(v_a, clock_timestamp()));

  -- the daily set of the clock's day (a far day, so it works with real data)
  v_day := private.daily_date_at(clock_timestamp() + interval '500 days');
  insert into public.daily_challenges (challenge_date) values (v_day);
  insert into public.daily_challenge_images (challenge_date, position, image_id) select v_day, n, pg_temp.img(26 + n) from generate_series(1, 5) n;
  perform pg_temp.reset();
  v_a := pg_temp.mk(array['G1', 'G2'], 'a132_d');
  perform pg_temp.chk('T6.20', 'photos of the daily set are not chosen (9 in the filter, 5 in the set: 4 left)',
    (select array_agg(x order by x) = (select array_agg(pg_temp.img(n)) from generate_series(32, 35) n)
     from unnest(private.room_pick_images(v_a, clock_timestamp() + interval '500 days')) x)
    and cardinality(private.room_pick_images(v_a, clock_timestamp())) = 5);
  v_day := v_day + 1;
  update private.rooms set filter_era_ids = null where id = v_a;
  perform private.room_start_game(v_a, clock_timestamp() + interval '501 days');
  perform pg_temp.chk('T6.21', 'a start before anybody played that day''s Daily fixes the set first',
    (select count(*) = 5 from public.daily_challenge_images where challenge_date = v_day)
    and not exists (select 1 from private.room_rounds rr join public.daily_challenge_images d on d.image_id = rr.image_id and d.challenge_date = v_day
                    where rr.game_id = pg_temp.game(v_a)));
end;
$do$;

-- ===========================================================================
-- T7. Leaving, disconnecting, coming back
-- ===========================================================================
do $do$
declare
  v_a uuid;
  v_r jsonb;
  v_g jsonb;
  v_t timestamptz;
  v_ver integer;
  v_seen timestamptz;
begin
  -- leave after a guess
  perform pg_temp.reset();
  v_a := pg_temp.mk(array['G1', 'G2', 'G3']);
  perform pg_temp.go(v_a, array['G1', 'G2', 'G3']);
  perform pg_temp.guess('G3', v_a, 1, -7389, 12.345678, 98.765432);
  perform pg_temp.leave('G3', v_a);
  perform pg_temp.eq('T7.01', 'G3 guessed and left: the other two are still waited for', pg_temp.phase(v_a), 'playing 1');
  perform pg_temp.eq('T7.02', 'no way back into this game', pg_temp.s(pg_temp.enter('G3', pg_temp.code(v_a))), 'in_progress');
  perform pg_temp.eq('T7.03', '... nor a guess', pg_temp.s(pg_temp.guess('G3', v_a, 1)), 'P0002:room_not_found');
  perform pg_temp.guess('G1', v_a, 1);
  perform pg_temp.pass(v_a, 2);
  v_ver := pg_temp.ver(v_a);
  perform pg_temp.leave('G2', v_a);
  perform pg_temp.chk('T7.04', 'the last awaited one leaves: the round closes at that moment',
    pg_temp.phase(v_a) = 'result 1' and (pg_temp.rd(v_a, 1)).closed_at = (pg_temp.pl(v_a, 'G2')).left_at, pg_temp.phase(v_a));
  v_g := pg_temp.g(pg_temp.state('G1', v_a));
  perform pg_temp.chk('T7.05', 'a guess sent before leaving counts; both are "left" in the game',
    (pg_temp.res(v_g, 3)->>'round_score') = '10000' and pg_temp.res(v_g, 2) is null and pg_temp.ranks(v_g) like '3:10000:1 1:%:2 2:0:3'
    and (select array_agg((e->>'left')::boolean order by (e->>'seat')::int) = '{f,t,t}' from jsonb_array_elements(v_g->'players') e), v_g::text);
  perform pg_temp.pass(v_a, 10.01);
  perform pg_temp.state('G1', v_a);
  perform pg_temp.eq('T7.06', 'one person left: the game goes on', pg_temp.phase(v_a), 'playing 2');
  perform pg_temp.guess('G1', v_a, 2);
  perform pg_temp.eq('T7.07', '... and closes with their guess alone', pg_temp.phase(v_a), 'result 2');
  for i in 3..5 loop
    perform pg_temp.pass(v_a, 10.01);
    perform pg_temp.guess('G1', v_a, i);
  end loop;
  perform pg_temp.pass(v_a, 10.01);
  v_g := pg_temp.g(pg_temp.state('G1', v_a));
  perform pg_temp.chk('T7.08', 'final screen: who left stays in the ranking with full time for the rounds not played',
    pg_temp.phase(v_a) = 'finished' and jsonb_array_length(v_g->'standings') = 3
    and (select (e->>'time_ms')::int from jsonb_array_elements(v_g->'standings') e where e->>'seat' = '2') = 5 * 63000, (v_g->'standings')::text);
  perform pg_temp.leave('G1', v_a);
  perform pg_temp.chk('T7.09', 'the last one leaves: closed; leaving the final screen is not "left the game"',
    (pg_temp.room(v_a)).closed_at is not null
    and (select left_at is null from private.room_game_players where game_id = pg_temp.game(v_a) and seat = 1));

  -- leaving by opening / joining another room closes the round as well
  perform pg_temp.reset();
  v_a := pg_temp.mk(array['G1', 'G2']);
  perform pg_temp.go(v_a, array['G1', 'G2']);
  perform pg_temp.guess('G1', v_a, 1);
  perform pg_temp.call_as('G2', 'select public.create_room(p_leave_current => true)');
  perform pg_temp.eq('T7.10', 'moving to another room = leaving', pg_temp.phase(v_a), 'result 1');

  -- disconnected: awaited in the first missed round, not in the next
  perform pg_temp.reset();
  v_a := pg_temp.mk(array['G1', 'G2']);
  perform pg_temp.go(v_a, array['G1', 'G2']);
  perform pg_temp.guess('G1', v_a, 1);
  perform pg_temp.pass(v_a, 50, array['G1']);
  perform pg_temp.eq('T7.11', 'G2 gone for 50 s in round 1: still awaited', pg_temp.phase(v_a), 'playing 1');
  perform pg_temp.pass(v_a, 16, array['G1']);
  perform pg_temp.eq('T7.12', '... to the end of the time', pg_temp.phase(v_a), 'result 1');
  perform pg_temp.pass(v_a, 10, array['G1']);
  perform pg_temp.guess('G1', v_a, 2);
  perform pg_temp.eq('T7.13', 'round 2: missed the last round and not seen for 25 s: not awaited', pg_temp.phase(v_a), 'result 2');
  perform pg_temp.pass(v_a, 10.01, array['G1']);
  -- G2 comes back: awaited again at once
  perform pg_temp.state('G2', v_a);
  perform pg_temp.guess('G1', v_a, 3);
  perform pg_temp.eq('T7.14', 'back again: awaited again', pg_temp.phase(v_a), 'playing 3');
  -- and vanishes: the round closes 25 s after the last sign of life, at that time
  v_seen := (pg_temp.pl(v_a, 'G2')).last_seen_at;
  perform private.room_advance(v_a, null, v_seen + interval '25 seconds' - interval '1 microsecond');
  perform pg_temp.eq('T7.15', '25 s minus 1 microsecond after the last sign of life', pg_temp.phase(v_a), 'playing 3');
  perform private.room_advance(v_a, null, v_seen + interval '29 seconds');
  perform pg_temp.chk('T7.16', 'noticed 4 s late: closed at last sign of life + 25 s',
    pg_temp.phase(v_a) = 'result 3' and (pg_temp.rd(v_a, 3)).closed_at = v_seen + interval '25 seconds');
  -- a silent player who did send the last guess is awaited
  perform pg_temp.reset();
  v_a := pg_temp.mk(array['G1', 'G2']);
  perform pg_temp.go(v_a, array['G1', 'G2']);
  perform pg_temp.guess('G1', v_a, 1);
  perform pg_temp.guess('G2', v_a, 1);
  perform pg_temp.pass(v_a, 40, array['G1']);
  perform pg_temp.guess('G1', v_a, 2);
  perform pg_temp.eq('T7.17', 'sent the last round, silent for 40 s: still awaited', pg_temp.phase(v_a), 'playing 2');
  -- a connected player who never sends is awaited every time
  perform pg_temp.pass(v_a, 40, array['G1', 'G2']);
  perform pg_temp.eq('T7.18', 'round 2 ran to the end', pg_temp.phase(v_a), 'result 2');
  perform pg_temp.pass(v_a, 10.01, array['G1', 'G2']);
  perform pg_temp.guess('G1', v_a, 3);
  perform pg_temp.eq('T7.19', 'missed the last round but is here: awaited', pg_temp.phase(v_a), 'playing 3');

  -- the one who comes back too late does not reopen the round
  perform pg_temp.pass(v_a, 40);
  perform pg_temp.eq('T7.20', 'G2 returns after the round had closed: too late', pg_temp.s(pg_temp.guess('G2', v_a, 3)), '55000:round_closed');
  perform pg_temp.state('G2', v_a);
  perform pg_temp.chk('T7.21', '... it closed 25 s after the last sign of life, although G2 is the first to ask',
    (pg_temp.rd(v_a, 3)).closed_at < clock_timestamp() - interval '12 seconds' and (pg_temp.rd(v_a, 3)).closed_at is not null, (pg_temp.rd(v_a, 3))::text);

  -- nobody there: the clock runs, every round takes its full time
  perform pg_temp.reset();
  v_a := pg_temp.mk(array['G1', 'G2'], 'a132_a', null, 30);
  perform pg_temp.go(v_a, array['G1', 'G2']);
  v_t := (pg_temp.rd(v_a, 1)).started_at;
  perform private.room_advance(v_a, null, v_t + interval '100 seconds');
  perform pg_temp.chk('T7.22', 'everybody gone: rounds do not collapse, each runs 35 s',
    pg_temp.phase(v_a) = 'playing 3' and (pg_temp.rd(v_a, 3)).started_at = v_t + interval '90 seconds', pg_temp.phase(v_a));
  perform pg_temp.shift(v_a, interval '225 seconds');
  v_r := pg_temp.state('G2', v_a);
  perform pg_temp.chk('T7.23', 'the first one back finds the final screen and is the owner',
    v_r->'resp'->'room'->>'phase' = 'finished' and v_r->'resp'->'room'->>'owner_seat' = '2'
    and pg_temp.ranks(pg_temp.g(v_r)) = '1:0:1 2:0:1', v_r::text);
  perform pg_temp.shift(v_a, interval '15 minutes');
  perform pg_temp.eq('T7.24', '15 min later the room is closed', pg_temp.s(pg_temp.state('G1', v_a)), 'closed');

  -- the 6 hours in the middle of a game (cannot happen after start_room's check)
  perform pg_temp.reset();
  v_a := pg_temp.mk(array['G1', 'G2']);
  perform pg_temp.go(v_a, array['G1', 'G2']);
  update private.rooms set created_at = clock_timestamp() - interval '6 hours' + interval '90 seconds' where id = v_a;
  v_t := (pg_temp.room(v_a)).created_at + interval '6 hours';
  perform private.room_advance(v_a, null, clock_timestamp() + interval '10 minutes');
  perform pg_temp.chk('T7.25', 'life ends during the game: steps up to then, closed exactly then, game not finished',
    (pg_temp.room(v_a)).closed_at = v_t and (pg_temp.rd(v_a, 1)).closed_at is not null and (pg_temp.rd(v_a, 2)).started_at is not null
    and (pg_temp.rd(v_a, 2)).closed_at is null and (select finished_at is null from private.room_games where room_id = v_a), (pg_temp.room(v_a))::text);
end;
$do$;

-- ===========================================================================
-- T8. A deleted account; an answer that is gone; ties
-- ===========================================================================
do $do$
declare
  v_a uuid;
  v_r jsonb;
  v_g jsonb;
  v_ver integer;
  v_t timestamptz;
  v_rd private.room_rounds;
begin
  perform pg_temp.reset();
  v_a := pg_temp.mk(array['G12', 'G2', 'G11'], 'a132_d'); -- one of its photos loses its answer below
  perform pg_temp.go(v_a, array['G12', 'G2', 'G11']);
  perform pg_temp.guess('G11', v_a, 1, -7389, 12.345678, 98.765432);
  perform pg_temp.guess('G12', v_a, 1);
  perform pg_temp.guess('G2', v_a, 1);
  perform pg_temp.pass(v_a, 10.01, array['G12', 'G2', 'G11']);
  perform pg_temp.guess('G12', v_a, 2);
  perform pg_temp.guess('G2', v_a, 2);
  v_ver := pg_temp.ver(v_a);
  delete from auth.users where id = pg_temp.uid('G11');
  perform pg_temp.chk('T8.01', 'the place stays, without a name; the guesses are gone',
    (select count(*) = 1 from private.room_game_players where game_id = pg_temp.game(v_a) and seat = 3 and player_id is null)
    and (select count(*) = 4 from private.room_guesses));
  v_r := pg_temp.state('G12', v_a, v_ver);
  v_g := pg_temp.g(v_r);
  perform pg_temp.chk('T8.02', 'the next request notices: the version grows, nobody waits for it, the round closes',
    v_r->'resp'->'unchanged' = 'false' and pg_temp.phase(v_a) = 'result 2' and (pg_temp.rd(v_a, 2)).closed_at = (v_r->'resp'->>'server_now')::timestamptz, v_r::text);
  perform pg_temp.chk('T8.03', 'the deleted player is nowhere in the answer',
    jsonb_array_length(v_g->'players') = 2 and jsonb_array_length(v_g->'standings') = 2 and jsonb_array_length(v_g->'results') = 2, v_g::text);
  v_ver := pg_temp.ver(v_a);
  perform pg_temp.state('G12', v_a);
  perform pg_temp.eq('T8.04', 'noticed once', pg_temp.ver(v_a)::text, v_ver::text);

  -- the owner's account is deleted
  perform pg_temp.pass(v_a, 10.01, array['G12', 'G2']);
  delete from auth.users where id = pg_temp.uid('G12');
  v_r := pg_temp.state('G2', v_a);
  perform pg_temp.chk('T8.05', 'the owner''s account is deleted: the next one owns the room, the round goes on',
    v_r->'resp'->'room'->>'owner_seat' = '2' and pg_temp.phase(v_a) = 'playing 3', v_r::text);

  -- the answer row is gone (manual SQL): 0 points, the game goes on
  v_rd := pg_temp.rd(v_a, 3);
  delete from public.image_answers where image_id = v_rd.image_id;
  perform pg_temp.guess('G2', v_a, 3);
  v_g := pg_temp.g(pg_temp.state('G2', v_a));
  perform pg_temp.chk('T8.06', 'photo without an answer: 0 points for everybody, no error',
    pg_temp.phase(v_a) = 'result 3' and pg_temp.res(v_g, 2)->>'round_score' = '0' and v_g->'answer' = 'null' and v_g->'closest_seats' = '[]', v_g::text);

  -- ranking ties
  perform pg_temp.reset();
  v_a := pg_temp.mk(array['G2', 'G3', 'G4', 'G5']);
  perform pg_temp.go(v_a, array['G2', 'G3', 'G4', 'G5']);
  v_t := (pg_temp.rd(v_a, 1)).started_at;
  -- the same guess: seat 2 is the fastest, 1 and 3 equal, 4 worse
  insert into private.room_guesses (round_id, player_id, guessed_year, guessed_lat, guessed_lng, submitted_at)
  select (pg_temp.rd(v_a, 1)).id, p.id, case p.seat when 4 then -5000 else -7389 end, 13, 99,
         v_t + case p.seat when 2 then interval '4 seconds' when 4 then interval '1 second' else interval '9 seconds' end
  from private.room_players p where p.room_id = v_a;
  perform private.room_advance(v_a, null, v_t + interval '9 seconds');
  v_g := private.room_game_view((pg_temp.pl(v_a, 'G2')).id);
  perform pg_temp.chk('T8.07', 'points, then the shorter time; still equal = same place (1, 2, 2, 4)',
    regexp_replace(pg_temp.ranks(v_g), ':\d+:', ':', 'g') = '2:1 1:2 3:2 4:4', pg_temp.ranks(v_g));
  perform pg_temp.eq('T8.08', 'equally close: all of them', v_g->>'closest_seats', '[1, 2, 3, 4]');
  perform pg_temp.eq('T8.09', 'time: at most to the deadline (a guess in the tolerance)',
    private.room_time_used(v_t, v_t + interval '63 seconds', v_t + interval '64 seconds', false) || ' '
    || private.room_time_used(v_t, v_t + interval '63 seconds', v_t + interval '64 seconds', true) || ' '
    || private.room_time_used(v_t, v_t + interval '63 seconds', null, null), '00:01:03 00:01:03 00:01:03');

  -- round 2: only the last one guesses and overtakes; previous_rank is the ranking after round 1
  perform private.room_advance(v_a, null, v_t + interval '19 seconds');
  insert into private.room_guesses (round_id, player_id, guessed_year, guessed_lat, guessed_lng, submitted_at)
  values ((pg_temp.rd(v_a, 2)).id, (pg_temp.pl(v_a, 'G5')).id, -7389, 13, 99, v_t + interval '20 seconds');
  perform private.room_advance(v_a, null, v_t + interval '85 seconds');
  v_g := private.room_game_view((pg_temp.pl(v_a, 'G2')).id);
  perform pg_temp.eq('T8.10', 'result: previous_rank comes from the round before (seat:rank:previous)',
    (select string_agg(concat_ws(':', e->>'seat', e->>'rank', e->>'previous_rank'), ' ' order by (e->>'rank')::int, (e->>'seat')::int)
     from jsonb_array_elements(v_g->'standings') e), '4:1:4 2:2:1 1:3:2 3:3:2');
end;
$do$;

-- ===========================================================================
-- T9. The same game gives the same result, however often somebody asks (O8)
-- ===========================================================================
do $do$
declare
  v_want text;
  v_got text;
  v_seed double precision;
  v_p text;
begin
  foreach v_seed in array array[0.11, -0.52, 0.83]
  loop
    v_want := pg_temp.sim(v_seed, 'nobody');
    foreach v_p in array array['every second', 'random']
    loop
      v_got := pg_temp.sim(v_seed, v_p);
      perform pg_temp.chk('T9.' || v_seed || '.' || v_p, 'same times, same scores: asked ' || v_p || ' / only at the events',
        v_want = v_got and v_want like 'closed%', format('%s <> %s', v_got, v_want));
    end loop;
  end loop;
end;
$do$;

-- ===========================================================================
-- T10. Whole games with 2, 3 and 10 people, over the RPCs
-- ===========================================================================
do $do$
declare
  v_a uuid;
  v_who text[];
  v_size integer;
  v_g jsonb;
  v_bad text := '';
  v_from integer;
begin
  foreach v_size in array array[2, 3, 10]
  loop
    perform pg_temp.reset();
    select max(n) into v_from from t_log;
    select array_agg('G' || i order by i) into v_who from generate_series(2, v_size) i;
    v_who := array['M1'] || v_who;
    v_a := pg_temp.mk(v_who);
    perform pg_temp.go(v_a, v_who);
    for i in 1..5 loop
      if pg_temp.phase(v_a) <> 'playing ' || i then
        v_bad := v_bad || format(' %s people round %s: %s', v_size, i, pg_temp.phase(v_a));
      end if;
      if exists (select 1 from t_log l where l.n > v_from and l.res::text ~ (select pg_temp.keys_of(v_a, i + 1, 5))) then
        v_bad := v_bad || format(' %s people round %s: a later photo is visible', v_size, i);
      end if;
      for j in 1..v_size loop
        perform pg_temp.guess(v_who[j], v_a, i, -7389 + j * 10, 12 + j, 98);
      end loop;
      perform pg_temp.pass(v_a, 10.01, v_who[1:3]);
    end loop;
    v_g := pg_temp.g(pg_temp.state(v_who[v_size], v_a));
    perform pg_temp.chk('T10.' || v_size, v_size || ' people, 5 rounds: every phase in order, ranking 1..' || v_size || ' by points',
      v_bad = '' and pg_temp.phase(v_a) = 'finished' and jsonb_array_length(v_g->'rounds') = 5
      and (select array_agg((e->>'rank')::int order by n) = (select array_agg(x) from generate_series(1, v_size) x)
           from jsonb_array_elements(v_g->'standings') with ordinality q(e, n))
      and (select count(*) = 5 * v_size and bool_and(round_score is not null) from private.room_guesses), v_bad || pg_temp.ranks(v_g));
  end loop;
end;
$do$;

-- ===========================================================================
-- T11. Nothing leaks, public surface
-- ===========================================================================
do $do$
declare
  v_n integer;
  v_report text;
  v_passed integer;
  v_failed integer;
begin
  perform pg_temp.chk('T11.01', 'every answer of this run: no user id, row id, channel key, prompt or internal title',
    not exists (
      select 1 from t_log l
      where l.res::text ~* '13200000-0000-4000|user_id|channel_key|player_id|name_key|last_seen|join_counter|A132INTERNAL|ai_prompt|a132tag'
         or (l.call ~ '_room' and l.res::text ~ 'A132HINT')
         or exists (select 1 from private.rooms r where position(r.channel_key in l.res::text) > 0)
         or exists (select 1 from private.room_players p where position(p.id::text in l.res::text) > 0)
         or exists (select 1 from private.room_rounds rr where position(rr.id::text in l.res::text) > 0)),
    (select left(string_agg(distinct substring(l.call from 'public\.[a-z_]+'), ' | '), 300) from t_log l
     where l.res::text ~* '13200000-0000-4000|user_id|channel_key|player_id|name_key|last_seen|join_counter|A132INTERNAL|ai_prompt|a132tag'
         or (l.call ~ '_room' and l.res::text ~ 'A132HINT')));
  perform pg_temp.chk('T11.02', 'a guess is always answered with exactly {accepted: true} or an error',
    not exists (select 1 from t_log l where l.call ~ 'submit_room_guess' and (l.res->>'ok')::boolean and l.res->'resp' <> '{"accepted": true}')
    and (select count(*) > 90 from t_log l where l.call ~ 'submit_room_guess' and (l.res->>'ok')::boolean));
  perform pg_temp.chk('T11.03', 'no state of a countdown or an open round carries an answer; stories only when finished',
    not exists (select 1 from t_log l where l.res->'resp'->'room'->>'phase' in ('lobby', 'countdown', 'playing') and pg_temp.leaks(l.res::text))
    and not exists (select 1 from t_log l where l.res->'resp'->'room'->>'phase' = 'result' and l.res::text ~ 'story|A132STORY'));
  perform pg_temp.chk('T11.04', 'no error carries detail or hint (except the database''s own refusal)',
    not exists (select 1 from t_log l where not (l.res->>'ok')::boolean and l.res->>'msg' not like 'permission denied%'
                and (l.res->>'detail' <> '' or l.res->>'hint' <> '')));
  select count(*) into v_n from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and has_function_privilege('authenticated', p.oid, 'EXECUTE')
    and not exists (select 1 from pg_depend d where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e');
  perform pg_temp.eq('T11.05', 'authenticated can execute exactly 40 public functions', v_n::text, '40');
  delete from private.rooms;
  perform pg_temp.chk('T11.06', 'a deleted room takes its games along',
    not exists (select 1 from private.room_games) and not exists (select 1 from private.room_rounds)
    and not exists (select 1 from private.room_guesses) and not exists (select 1 from private.room_game_players));

  select count(*) filter (where ok), count(*) filter (where not ok),
         coalesce(string_agg(format(E'\nFAIL %s: %s [%s]', id, label, left(info, 600)), '' order by n) filter (where not ok), '')
  into v_passed, v_failed, v_report
  from t_checks;
  raise exception using errcode = 'P0001', message = format(
    'A13.2 room game tests: %s passed, %s failed, 0 skipped. (Intentional error: everything is rolled back.)%s',
    v_passed, v_failed, v_report);
end;
$do$;

rollback;
