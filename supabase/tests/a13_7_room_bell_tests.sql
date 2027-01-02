-- A13.7 tests: the live bell (Supabase Realtime) of the rooms.
--
-- SAFE TO RUN: nothing is kept and nobody hears anything. Everything runs
-- inside one transaction and the script ALWAYS ends with an intentional error,
-- which rolls back all fixture and test rows, the switch and every message.
-- The error message IS the report:
--   "A13.7 room bell tests: N passed, 0 failed, S skipped ..." -> all good
--   any line starting with FAIL                                -> a rule is missing/wrong
-- Run in Supabase Dashboard -> SQL Editor. Dry run (before db push): see
-- supabase/tests/README.md, "A13.7 kuru deneme ve test sırası".
--
-- "needs a channel first": realtime.messages has one partition per day, made by
-- Supabase when a client connects. Without the one of today the script stops
-- at T0; open any channel once (README) and run it again.
--
-- Skipped on Supabase (3): replacing realtime.send by a broken one. They run
-- only against the local stand-in, which carries the comment
-- 'A13.7 local stand-in' on the schema realtime.
--
-- Actors: G1..G13 guests, M1..M6 members. A commit is played by
-- pg_temp.rings(): it makes the deferred trigger run and collects the messages.
-- Waiting and real commits: a13_7_room_bell_race.py (local only).

begin;

create temp table t_checks (n serial, id text, label text, ok boolean, info text) on commit drop;
create temp table t_log (n serial, actor text, call text, res jsonb) on commit drop;

create function pg_temp.uid(p_who text)
returns uuid
language sql
as $f$
  select case
    when p_who ~ '^G[0-9]+$' then ('13700000-0000-4000-8000-0000000001' || lpad(substr(p_who, 2), 2, '0'))::uuid
    when p_who ~ '^M[0-9]+$' then ('13700000-0000-4000-8000-0000000002' || lpad(substr(p_who, 2), 2, '0'))::uuid
    when p_who = 'X' then '13700000-0000-4000-8000-0000000009ff'::uuid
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
  select ('a1370000-0000-4000-8000-0000000001' || lpad(p_n::text, 2, '0'))::uuid
$f$;

-- a room of p_who[1] with the others inside
create function pg_temp.mk(p_who text[], p_era text default 'a137_a', p_region text default null, p_seconds integer default 60)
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
  select p_text ~ 'A137SECRET|A137STORY|A137HINT|A137PROMPT|A137INTERNAL|12\.345678|98\.765432|(-7391|-7387)(?![0-9a-f-])'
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
  select pg_temp.uid('M' || i), 'authenticated', 'authenticated', 'a13-7-m' || i || '@example.invalid', false, now()
  from generate_series(1, 6) i;
  insert into public.eras (id, sort_order, is_active)
  select 'a137_' || e, 9700 + ord, true from unnest(array['a', 'b', 'c', 'd', 'z']) with ordinality x(e, ord);
  insert into public.regions (id, sort_order, is_active, scoring_scale_km) values ('a137_region', 9137, true, 200);

  -- a: 1-12, b: 13-22, c: 23-26 (only 4), d: 27-35, z: 36-40 (the daily set)
  insert into public.images (id, kind, status, era_id, region_id, country_code, storage_key, width, height, internal_title)
  select pg_temp.img(n), 'real', 'published',
         case when n <= 12 then 'a137_a' when n <= 22 then 'a137_b' when n <= 26 then 'a137_c' when n <= 35 then 'a137_d' else 'a137_z' end,
         'a137_region', 'MM', md5('a137-test-img-' || n) || '.webp', 1600, 1000 + n, 'A137INTERNAL ' || n
  from generate_series(1, 40) n;
  insert into public.image_answers
    (image_id, kind, year_min, year_max, lat, lng, acceptance_radius_km, location_label_tr, location_label_en,
     result_title_tr, result_title_en, source_url, author, license, story_tr, story_en, story_source_url, theme_tags)
  select pg_temp.img(n), 'real', -7391, -7387, 12.345678, 98.765432, 7.25, 'A137SECRET yer', 'A137SECRET place',
         'A137SECRET baslik ' || n, 'A137SECRET title ' || n, 'https://example.org/A137SECRET/' || n, 'A137SECRET author', 'CC0',
         'A137STORY tr ' || n, 'A137STORY en ' || n, 'https://example.org/A137STORY/' || n, array['a137tag']
  from generate_series(1, 40) n;
  insert into public.image_hints (image_id, position, title_tr, title_en, body_tr, body_en)
  select pg_temp.img(n), p, 'A137HINT', 'A137HINT', 'A137HINT', 'A137HINT' from generate_series(1, 40) n cross join generate_series(1, 3) p;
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

-- ---- A13.7 helpers ----------------------------------------------------------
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

-- ---- A13.7 helpers ----------------------------------------------------------
create temp table t_bells (n serial, id uuid, topic text, event text, extension text, private boolean, payload jsonb) on commit drop;
create temp table t_before (id uuid primary key) on commit drop;  -- real bells of the last days
create temp sequence t_sends;

create function pg_temp.key(p_room uuid)
returns text
language sql
as $f$
  select channel_key from private.rooms where id = p_room
$f$;

-- "Commit": runs the deferred triggers and returns what was sent since the last
-- call, seen from one room: 'old:last' = one message on the channel p_key
-- (default: the key of now) with the version of now. '' = silence. 'new' = on
-- the key of now although p_key is another one; 'other' = any other channel.
create function pg_temp.rings(p_room uuid, p_key text default null)
returns text
language plpgsql
as $f$
declare
  v_from integer;
begin
  set constraints all immediate;
  set constraints all deferred;
  select coalesce(max(n), 0) into v_from from t_bells;
  insert into t_bells (id, topic, event, extension, private, payload)
  select m.id, m.topic, m.event, m.extension, m.private, m.payload from realtime.messages m
  where m.topic like 'room:%' and not exists (select 1 from t_bells b where b.id = m.id)
    and not exists (select 1 from t_before o where o.id = m.id);
  return (select coalesce(string_agg(
            case when b.topic = 'room:' || coalesce(p_key, r.channel_key) then 'old'
                 when b.topic = 'room:' || r.channel_key then 'new' else 'other' end
            || ':' || case when b.payload->'v' = to_jsonb(r.version) then 'last' else coalesce(b.payload->>'v', 'no v') end, ' ' order by b.topic), '')
          from t_bells b cross join private.rooms r where r.id = p_room and b.n > v_from);
end;
$f$;

create function pg_temp.bell_state(p_actor text, p_room uuid, p_known integer default null, p_bell boolean default true)
returns jsonb
language sql
as $f$
  select pg_temp.call_as(p_actor, format('select public.get_room_state(%L, %L, %L)', p_room, p_known, p_bell))
$f$;

create function pg_temp.ready(p_actor text, p_room uuid, p_ready boolean default true)
returns jsonb
language sql
as $f$
  select pg_temp.call_as(p_actor, format('select public.set_room_ready(%L, %L)', p_room, p_ready))
$f$;

create function pg_temp.kick(p_actor text, p_room uuid, p_who text)
returns jsonb
language sql
as $f$
  select pg_temp.call_as(p_actor, format('select public.kick_room_player(%L, %s, %s)', p_room, p.seat, p.join_no))
  from private.room_players p where p.room_id = p_room and p.user_id = pg_temp.uid(p_who)
$f$;

-- What Supabase asks when somebody joins a channel: may this person see a
-- broadcast row while realtime.topic() is the channel? 'yes', 'no' or the error.
create function pg_temp.hears(p_actor text, p_topic text, p_extension text default 'broadcast')
returns text
language plpgsql
as $f$
declare
  v_role text := case when p_actor = 'anon' then 'anon' else 'authenticated' end;
  v_res text;
begin
  perform set_config('request.jwt.claims', coalesce(pg_temp.claims(p_actor), ''), true);
  perform set_config('realtime.topic', coalesce(p_topic, ''), true);
  begin
    execute format('set local role %I', v_role);
    execute format('select case when exists (select 1 from realtime.messages m where m.extension = %L) then ''yes'' else ''no'' end', p_extension)
    into v_res;
    set local role none;
  exception when others then
    set local role none;
    v_res := sqlstate || ':' || sqlerrm;
  end;
  return v_res;
end;
$f$;

-- "yes no no": hears() for several people
create function pg_temp.ears(p_who text[], p_topic text)
returns text
language sql
as $f$
  select string_agg(pg_temp.hears(w, p_topic), ' ' order by n) from unnest(p_who) with ordinality x(w, n)
$f$;

-- ===========================================================================
-- T0. Can this run here at all?
-- ===========================================================================
do $do$
begin
  perform pg_temp.chk('T0.01', 'after the migration there is one switch row',
    (select count(*) = 1 from private.room_bell_config));
  insert into t_before select distinct m.id from realtime.messages m;
  -- The rows of the tests need a partition; realtime.send would only warn.
  begin
    insert into realtime.messages (topic, event, extension, payload, private)
    values ('a13_7:probe', 'probe', 'broadcast', '{}', true), ('a13_7:probe', 'probe', 'presence', '{}', true);
  exception when check_violation then
    raise exception 'A13.7 needs a channel first: today''s partition of realtime.messages does not exist yet. Open any channel once (README, A13.7) and run this again. Nothing was changed.';
  end;
  perform realtime.send('{"v": 0}'::jsonb, 'probe', 'a13_7:send', true);
  perform pg_temp.eq('T0.02', 'postgres can send with realtime.send and read the message back',
    (select string_agg(concat_ws(' ', m.extension, m.event, m.private, m.payload - 'id'), ';') from realtime.messages m where m.topic = 'a13_7:send'),
    'broadcast probe t {"v": 0}');
  perform pg_temp.chk('T0.03', 'the sender does not put the version anywhere else: only an id may be added',
    (select bool_and((select array_agg(k) from jsonb_object_keys(m.payload) k) <@ array['v', 'id']) from realtime.messages m where m.topic = 'a13_7:send'));
end;
$do$;

-- ===========================================================================
-- T1. Switched off: nothing is sent, nobody listens, the room works
-- ===========================================================================
do $do$
declare
  v_room uuid;
  v_r jsonb;
begin
  update private.room_bell_config set enabled = false;
  v_room := pg_temp.mk(array['M1', 'G1', 'G2']);
  perform pg_temp.ready('G1', v_room);
  perform pg_temp.leave('G2', v_room);
  perform pg_temp.eq('T1.01', 'off: joining, ready, leaving send nothing', pg_temp.rings(v_room), '');
  perform pg_temp.eq('T1.02', 'off: the version is not marked', (select bell_version::text from private.rooms where id = v_room), '0');
  v_r := pg_temp.bell_state('M1', v_room);
  perform pg_temp.chk('T1.03', 'off: bell is null, the state is complete', v_r->'resp' ? 'bell' and v_r->'resp'->'bell' = 'null'::jsonb
    and v_r->'resp'->'room'->>'phase' = 'lobby', v_r::text);
  perform pg_temp.eq('T1.04', 'off: not even a player of the room may listen', pg_temp.hears('M1', 'room:' || pg_temp.key(v_room)), 'no');
  update private.room_bell_config set enabled = true;
  perform pg_temp.eq('T1.05', 'switched on: no bell for what is over', pg_temp.rings(v_room), '');
  perform pg_temp.eq('T1.06', 'switched on: the same player may listen', pg_temp.hears('M1', 'room:' || pg_temp.key(v_room)), 'yes');
  perform pg_temp.ready('G1', v_room, false);
  perform pg_temp.eq('T1.07', 'switched on: the next change rings', pg_temp.rings(v_room), 'old:last');
  update private.room_bell_config set enabled = false;
  perform pg_temp.ready('G1', v_room);
  perform pg_temp.eq('T1.08', 'switched off again in the middle: silent', pg_temp.rings(v_room), '');
  perform pg_temp.chk('T1.09', '... and the page is told so', pg_temp.bell_state('G1', v_room)->'resp'->'bell' = 'null'::jsonb);
  delete from private.room_bell_config;
  perform pg_temp.ready('G1', v_room, false);
  perform pg_temp.eq('T1.10', 'no switch row counts as off', pg_temp.rings(v_room) || pg_temp.hears('M1', 'room:' || pg_temp.key(v_room)), 'no');
  insert into private.room_bell_config (enabled) values (true);
  perform pg_temp.reset();
end;
$do$;

-- ===========================================================================
-- T2. The name of the channel: who gets it, in which answer
-- ===========================================================================
do $do$
declare
  v_room uuid;
  v_other uuid;
  v_two jsonb;
  v_three jsonb;
  v_r jsonb;
  v_key text;
begin
  v_room := pg_temp.mk(array['M1', 'G1', 'G2']);
  v_other := pg_temp.mk(array['G5', 'G6']);
  v_key := pg_temp.key(v_room);
  v_two := pg_temp.state('G1', v_room)->'resp';
  v_three := pg_temp.bell_state('G1', v_room)->'resp';
  perform pg_temp.eq('T2.01', 'a player gets the channel', v_three->>'bell', 'room:' || v_key);
  perform pg_temp.chk('T2.02', 'the rest is the answer of the old call, which has no bell',
    not v_two ? 'bell' and (v_three - 'bell' - 'server_now') = (v_two - 'server_now'), v_two::text);
  v_r := pg_temp.bell_state('G1', v_room, pg_temp.ver(v_room))->'resp';
  perform pg_temp.chk('T2.03', 'also in the small answer', v_r->>'unchanged' = 'true' and v_r->>'bell' = 'room:' || v_key and not v_r ? 'room', v_r::text);
  perform pg_temp.chk('T2.04', 'not asked for (false, null): no key at all',
    not pg_temp.bell_state('G1', v_room, null, false)->'resp' ? 'bell' and not pg_temp.bell_state('G1', v_room, null, null)->'resp' ? 'bell');
  perform pg_temp.chk('T2.05', 'named arguments of the old client reach the old function',
    not pg_temp.call_as('G1', format('select public.get_room_state(p_room_id => %L, p_known_version => null)', v_room))->'resp' ? 'bell'
    and not pg_temp.call_as('G1', format('select public.get_room_state(p_room_id => %L)', v_room))->'resp' ? 'bell');
  perform pg_temp.eq('T2.06', 'a stranger gets the error of an unknown room', pg_temp.s(pg_temp.bell_state('G5', v_room)), 'P0002:room_not_found');
  perform pg_temp.eq('T2.07', 'an unknown room', pg_temp.s(pg_temp.bell_state('G1', pg_temp.uid('X'))), 'P0002:room_not_found');
  perform pg_temp.chk('T2.08', 'anon and service_role can not ask', pg_temp.s(pg_temp.bell_state('anon', v_room)) like '42501:%'
    and pg_temp.s(pg_temp.bell_state('service_role', v_room)) like '42501:%');
  perform pg_temp.kick('M1', v_room, 'G1');
  v_r := pg_temp.bell_state('G1', v_room);
  perform pg_temp.eq('T2.09', 'kicked: told so, no channel', v_r->>'resp', '{"status": "kicked"}');
  perform pg_temp.leave('G2', v_room);
  perform pg_temp.eq('T2.10', 'left: no channel', pg_temp.s(pg_temp.bell_state('G2', v_room)), 'P0002:room_not_found');
  perform pg_temp.leave('M1', v_room);
  perform pg_temp.chk('T2.11', 'room closed: no channel in any answer', position('room:' in pg_temp.bell_state('M1', v_room)::text) = 0);
  perform pg_temp.chk('T2.12', 'the channel name is 32 random hex digits, different for every room',
    v_key ~ '^[0-9a-f]{32}$' and v_key <> pg_temp.key(v_other));
  -- the two helpers themselves, without the RPC in front of them
  perform pg_temp.enter('G7', pg_temp.code(v_other));
  perform pg_temp.leave('G7', v_other);
  perform pg_temp.chk('T2.13', 'the helper names the channel only to somebody who is in the room',
    private.room_bell_topic(v_other, pg_temp.uid('G5')) = 'room:' || pg_temp.key(v_other)
    and private.room_bell_topic(v_other, pg_temp.uid('G7')) is null and private.room_bell_topic(v_other, pg_temp.uid('M1')) is null
    and private.room_bell_topic(v_other, null) is null and private.room_bell_topic(null, pg_temp.uid('G5')) is null);
  update private.rooms set closed_at = clock_timestamp(), phase = 'closed', phase_ends_at = null where id = v_other;
  perform pg_temp.chk('T2.14', 'a closed room counts as closed even if somebody is still written down in it',
    pg_temp.active(v_other) = 2 and private.room_bell_topic(v_other, pg_temp.uid('G5')) is null
    and pg_temp.hears('G5', 'room:' || pg_temp.key(v_other)) = 'no');
  perform pg_temp.reset();
end;
$do$;

-- ===========================================================================
-- T3. What rings: one bell per change, in a whole game
-- ===========================================================================
do $do$
declare
  v_room uuid;
  v_all text[] := array['M1', 'G1', 'G2'];
  v_from integer;
  v_r jsonb;
begin
  v_room := pg_temp.rid(pg_temp.call_as('M1', 'select public.create_room(array[''a137_a''], null, null, 60, true)'));
  perform pg_temp.eq('T3.01', 'opening a room: one bell nobody hears yet', pg_temp.rings(v_room), 'old:last');
  perform pg_temp.enter('G1', pg_temp.code(v_room));
  perform pg_temp.eq('T3.02', 'somebody joins', pg_temp.rings(v_room), 'old:last');
  perform pg_temp.enter('G2', pg_temp.code(v_room));
  perform pg_temp.eq('T3.03', 'somebody else joins', pg_temp.rings(v_room), 'old:last');
  perform pg_temp.ready('G1', v_room);
  perform pg_temp.eq('T3.04', 'ready', pg_temp.rings(v_room), 'old:last');
  perform pg_temp.call_as('G2', format('select public.set_room_identity(%L, ''Zilci Kişi'', 4)', v_room));
  perform pg_temp.eq('T3.05', 'another name', pg_temp.rings(v_room), 'old:last');
  perform pg_temp.call_as('M1', format('select public.update_room_settings(%L, array[''a137_a''], null, null, 60)', v_room));
  perform pg_temp.eq('T3.06', 'settings', pg_temp.rings(v_room), 'old:last');

  perform pg_temp.pass(v_room, 12, v_all);
  perform pg_temp.chk('T3.07', 'being there (seen stamps were written) rings nothing', pg_temp.rings(v_room) = ''
    and (select bool_and(last_seen_at > clock_timestamp() - interval '11 seconds') from private.room_players where room_id = v_room));
  perform pg_temp.bell_state('G1', v_room, pg_temp.ver(v_room));
  v_r := pg_temp.enter('G1', pg_temp.code(v_room));
  perform pg_temp.eq('T3.08', 'reading and coming back with the same code ring nothing', pg_temp.rings(v_room), '');
  v_r := pg_temp.start('G1', v_room);
  perform pg_temp.eq('T3.09', 'a refused action rings nothing', pg_temp.s(v_r) || pg_temp.rings(v_room), '55000:not_room_owner');

  perform pg_temp.start('M1', v_room);
  perform pg_temp.eq('T3.10', 'start', pg_temp.rings(v_room) || ' ' || pg_temp.phase(v_room), 'old:last countdown');
  perform pg_temp.pass(v_room, 3.01);
  perform pg_temp.state('G2', v_room);
  perform pg_temp.eq('T3.11', 'the photo opens', pg_temp.rings(v_room) || ' ' || pg_temp.phase(v_room), 'old:last playing 1');
  perform pg_temp.guess('G1', v_room, 1, -7391, 12.345678, 98.765432);
  perform pg_temp.eq('T3.12', 'somebody guessed', pg_temp.rings(v_room), 'old:last');
  perform pg_temp.guess('G1', v_room, 1);
  perform pg_temp.eq('T3.13', 'a second guess is refused and silent', pg_temp.rings(v_room), '');
  perform pg_temp.guess('G2', v_room, 1);
  perform pg_temp.rings(v_room);
  perform pg_temp.guess('M1', v_room, 1);
  perform pg_temp.eq('T3.14', 'the last guess closes the round: one bell', pg_temp.rings(v_room) || ' ' || pg_temp.phase(v_room), 'old:last result 1');
  perform pg_temp.pass(v_room, 5.01, array['M1']);
  perform pg_temp.rings(v_room);
  perform pg_temp.call_as('M1', format('select public.skip_room_result(%L, 1)', v_room));
  perform pg_temp.eq('T3.15', 'the owner goes on', pg_temp.rings(v_room) || ' ' || pg_temp.phase(v_room), 'old:last playing 2');
  select coalesce(max(n), 0) into v_from from t_bells;
  for i in 2..5 loop
    for j in 1..3 loop
      perform pg_temp.guess(v_all[j], v_room, i, -7389 + i * j, 12.3, 98.7);
      perform pg_temp.rings(v_room);
    end loop;
    perform pg_temp.nxt(v_room, '{}');
    perform pg_temp.state('G1', v_room);
    perform pg_temp.rings(v_room);
  end loop;
  perform pg_temp.eq('T3.16', 'rounds 2-5: 3 guesses and 1 step each, 16 bells', (select count(*)::text from t_bells where n > v_from) || ' ' || pg_temp.phase(v_room),
    '16 finished');
  perform pg_temp.call_as('M1', format('select public.reopen_room(%L)', v_room));
  perform pg_temp.eq('T3.17', 'back to the lobby', pg_temp.rings(v_room) || ' ' || pg_temp.phase(v_room), 'old:last lobby');

  -- nobody asks for a long time: one request applies 12 steps
  perform pg_temp.start('M1', v_room);
  perform pg_temp.rings(v_room);
  perform pg_temp.chk('T3.18', 'no key change in a whole game without anybody leaving',
    (select count(distinct topic) = 1 from t_bells where n > v_from));
  v_from := pg_temp.ver(v_room);
  perform pg_temp.pass(v_room, 400);
  perform pg_temp.state('G1', v_room);
  perform pg_temp.chk('T3.19', 'many steps in one request: one bell with the last version',
    pg_temp.rings(v_room) = 'old:last' and pg_temp.ver(v_room) - v_from >= 11, (pg_temp.ver(v_room) - v_from)::text || pg_temp.phase(v_room));

  -- the clean-up moves rooms nobody asks for
  perform pg_temp.reset();
  v_room := pg_temp.mk(array['M1', 'G1']);
  perform pg_temp.start('M1', v_room);
  perform pg_temp.rings(v_room);
  perform pg_temp.pass(v_room, 75);
  perform private.cleanup_rooms(100, array[v_room]);
  perform pg_temp.chk('T3.20', 'the clean-up job rings too', pg_temp.rings(v_room) = 'old:last' and pg_temp.phase(v_room) <> 'countdown', pg_temp.phase(v_room));
  perform pg_temp.pass(v_room, 7 * 3600);
  perform private.cleanup_rooms(100, array[v_room]);
  perform pg_temp.chk('T3.21', 'a room that closes by itself rings once more, then nobody may listen',
    pg_temp.rings(v_room) = 'old:last' and (pg_temp.room(v_room)).closed_at is not null
    and pg_temp.hears('M1', 'room:' || pg_temp.key(v_room)) = 'no');
  update private.rooms set closed_at = closed_at - interval '13 hours' where id = v_room;
  perform private.cleanup_rooms(100, array[v_room]);
  perform pg_temp.rings(v_room);
  perform pg_temp.chk('T3.22', 'a deleted room is no problem', pg_temp.ver(v_room) is null);
  perform pg_temp.reset();
end;
$do$;

-- ===========================================================================
-- T4. The key and other changes in one transaction: one bell, on the key from
--     before the transaction, with the last version
-- ===========================================================================
do $do$
declare
  v_room uuid;
  v_to uuid;
  v_key text;
  v_mid text;
  v_ver integer;
  v_r jsonb;
begin
  -- leaving, with the ownership
  v_room := pg_temp.mk(array['M1', 'G1', 'G2']);
  perform pg_temp.rings(v_room);
  v_key := pg_temp.key(v_room);
  perform pg_temp.leave('G2', v_room);
  perform pg_temp.chk('T4.01', 'leaving changes the key', pg_temp.key(v_room) <> v_key);
  perform pg_temp.eq('T4.02', 'leaving: one bell, old key, last version', pg_temp.rings(v_room, v_key), 'old:last');
  v_mid := pg_temp.key(v_room);
  perform pg_temp.ready('G1', v_room);
  perform pg_temp.eq('T4.03', 'the next transaction rings on the new key', pg_temp.rings(v_room, v_mid), 'old:last');
  perform pg_temp.enter('G2', pg_temp.code(v_room));
  perform pg_temp.rings(v_room);
  v_key := pg_temp.key(v_room);
  perform pg_temp.leave('M1', v_room);
  perform pg_temp.eq('T4.04', 'the owner leaves and hands over: one bell, old key, last version',
    pg_temp.rings(v_room, v_key) || ' owner ' || (pg_temp.room(v_room)).owner_seat, 'old:last owner 2');

  -- kicking, then the owner goes, in the same transaction
  perform pg_temp.reset();
  v_room := pg_temp.mk(array['M1', 'G1', 'G2', 'G3']);
  perform pg_temp.rings(v_room);
  v_key := pg_temp.key(v_room);
  v_ver := pg_temp.ver(v_room);
  perform pg_temp.kick('M1', v_room, 'G1');
  v_mid := pg_temp.key(v_room);
  perform pg_temp.leave('M1', v_room);
  perform pg_temp.chk('T4.05', 'kick + handover: the key changed twice, the version too',
    v_mid <> v_key and pg_temp.key(v_room) not in (v_key, v_mid) and pg_temp.ver(v_room) >= v_ver + 2);
  perform pg_temp.eq('T4.06', 'kick + handover: one bell, old key, last version', pg_temp.rings(v_room, v_key) || ' owner ' || (pg_temp.room(v_room)).owner_seat,
    'old:last owner 3');
  perform pg_temp.chk('T4.07', 'nothing on the key in between or the new one',
    not exists (select 1 from t_bells where topic in ('room:' || v_mid, 'room:' || pg_temp.key(v_room))));
  -- kicking, and a handover that was due
  perform pg_temp.reset();
  v_room := pg_temp.mk(array['M1', 'G1', 'G2']);
  perform pg_temp.rings(v_room);
  v_key := pg_temp.key(v_room);
  perform pg_temp.kick('M1', v_room, 'G1');
  update private.room_players set last_seen_at = clock_timestamp() - interval '6 minutes' where room_id = v_room and user_id = pg_temp.uid('M1');
  perform pg_temp.state('G2', v_room);
  perform pg_temp.eq('T4.08', 'kick + handover of a silent owner: one bell, old key, last version',
    pg_temp.rings(v_room, v_key) || ' owner ' || (pg_temp.room(v_room)).owner_seat, 'old:last owner 3');

  -- leaving closes the round
  perform pg_temp.reset();
  v_room := pg_temp.mk(array['M1', 'G1', 'G2']);
  perform pg_temp.go(v_room, array['M1', 'G1', 'G2']);
  perform pg_temp.guess('M1', v_room, 1);
  perform pg_temp.guess('G1', v_room, 1);
  perform pg_temp.rings(v_room);
  v_key := pg_temp.key(v_room);
  v_ver := pg_temp.ver(v_room);
  perform pg_temp.leave('G2', v_room);
  perform pg_temp.chk('T4.09', 'the one who was missing leaves: the round closes, more than one version',
    pg_temp.phase(v_room) = 'result 1' and pg_temp.ver(v_room) >= v_ver + 2, pg_temp.phase(v_room) || ' ' || pg_temp.ver(v_room) - v_ver);
  perform pg_temp.eq('T4.10', 'leaving + round end: one bell, old key, last version', pg_temp.rings(v_room, v_key), 'old:last');

  -- steps that were due, then leaving
  v_key := pg_temp.key(v_room);
  perform pg_temp.pass(v_room, 10.01);
  perform pg_temp.leave('G1', v_room);
  perform pg_temp.eq('T4.11', 'due step first, then leaving: one bell, old key, last version',
    pg_temp.phase(v_room) || ' ' || pg_temp.rings(v_room, v_key), 'playing 2 old:last');

  -- two players go in one transaction
  perform pg_temp.reset();
  v_room := pg_temp.mk(array['M1', 'G1', 'G2', 'G3']);
  perform pg_temp.rings(v_room);
  v_key := pg_temp.key(v_room);
  perform pg_temp.leave('G1', v_room);
  v_mid := pg_temp.key(v_room);
  perform pg_temp.leave('G2', v_room);
  perform pg_temp.chk('T4.12', 'two go at once: the key changed twice', v_mid <> v_key and pg_temp.key(v_room) not in (v_key, v_mid));
  perform pg_temp.eq('T4.13', 'two go at once: one bell, the FIRST old key, last version', pg_temp.rings(v_room, v_key), 'old:last');

  -- a deleted account
  perform pg_temp.reset();
  v_room := pg_temp.mk(array['M1', 'M2', 'G1']);
  perform pg_temp.go(v_room, array['M1', 'M2', 'G1']);
  perform pg_temp.guess('M1', v_room, 1);
  perform pg_temp.guess('G1', v_room, 1);
  perform pg_temp.rings(v_room);
  v_key := pg_temp.key(v_room);
  v_r := pg_temp.call_as('M2', 'with x as (select public.delete_my_account(''DELETE'')) select ''1''::jsonb from x');
  perform pg_temp.chk('T4.14', 'deleting the account changes the key', (v_r->>'ok')::boolean and pg_temp.key(v_room) <> v_key, v_r::text);
  perform pg_temp.eq('T4.15', 'deleted account (closes the round): one bell, old key, last version',
    pg_temp.rings(v_room, v_key) || ' ' || pg_temp.phase(v_room), 'old:last result 1');

  -- something that is rolled back
  perform pg_temp.reset();
  v_room := pg_temp.mk(array['M1', 'G1', 'G2']);
  perform pg_temp.rings(v_room);
  v_key := pg_temp.key(v_room);
  begin
    perform pg_temp.leave('G1', v_room);
    raise exception 'undo';
  exception when raise_exception then null;
  end;
  perform pg_temp.chk('T4.16', 'an undone leave: no bell, the same key', pg_temp.rings(v_room) = '' and pg_temp.key(v_room) = v_key
    and pg_temp.active(v_room) = 3);
  begin
    perform pg_temp.leave('G1', v_room);
    raise exception 'undo';
  exception when raise_exception then null;
  end;
  perform pg_temp.leave('G2', v_room);
  perform pg_temp.eq('T4.17', 'an undone leave, then a real one: one bell, old key', pg_temp.rings(v_room, v_key), 'old:last');

  -- two rooms in one transaction
  v_to := pg_temp.mk(array['G5', 'G6']);
  perform pg_temp.rings(v_to);
  v_key := pg_temp.key(v_room);
  perform pg_temp.enter('G1', pg_temp.code(v_to), true);
  v_mid := pg_temp.rings(v_to);
  perform pg_temp.chk('T4.18', 'changing rooms: one bell in each, both on the channel people are on',
    pg_temp.active(v_to) = 3 and v_mid in ('old:last other:' || pg_temp.ver(v_room), 'other:' || pg_temp.ver(v_room) || ' old:last')
    and (select count(*) = 1 from t_bells where topic = 'room:' || v_key and (payload->>'v')::integer = pg_temp.ver(v_room)));
  -- the last one leaves
  v_key := pg_temp.key(v_room);
  perform pg_temp.leave('M1', v_room);
  perform pg_temp.chk('T4.19', 'the last one leaves: the room closes, at most one bell',
    (pg_temp.room(v_room)).closed_at is not null and pg_temp.rings(v_room, v_key) = 'old:last');
  perform pg_temp.reset();
end;
$do$;

-- ===========================================================================
-- T5. Who may listen; nobody may send
-- ===========================================================================
do $do$
declare
  v_room uuid;
  v_other uuid;
  v_key text;
  v_was text;
  v_all text[] := array['M1', 'G1', 'G2', 'G5', 'M4', 'NOSUB', 'anon'];
  v_bad text;
  v_role text;
  v_sql text;
  v_r jsonb;
begin
  v_room := pg_temp.mk(array['M1', 'G1', 'G2']);
  v_other := pg_temp.mk(array['G5', 'G6']);
  v_key := 'room:' || pg_temp.key(v_room);
  perform pg_temp.eq('T5.01', 'member, guest, guest in the room; guest of another room, member in none, no user, anon', pg_temp.ears(v_all, v_key),
    'yes yes yes no no no no');
  perform pg_temp.eq('T5.02', 'the other room', pg_temp.ears(v_all, 'room:' || pg_temp.key(v_other)), 'no no no yes no no no');
  select string_agg(pg_temp.hears('G1', t), ' ') into v_bad
  from unnest(array['room:' || repeat('0', 32), 'room:', '', null, 'room', substr(v_key, 6), upper(v_key), v_key || ' ', v_key || E'\n',
                    'room:%', v_room::text, 'room:' || v_room, 'a13_7:probe', 'realtime:' || v_key]) t;
  perform pg_temp.eq('T5.03', 'unknown, empty, malformed names: the same plain no', v_bad, 'no no no no no no no no no no no no no no');
  perform pg_temp.eq('T5.04', 'only broadcast, no presence', pg_temp.hears('G1', v_key, 'presence'), 'no');

  -- while a player goes
  v_was := v_key;
  perform pg_temp.kick('M1', v_room, 'G1');
  v_key := 'room:' || pg_temp.key(v_room);
  perform pg_temp.chk('T5.05', 'kicked: the key is another one', v_was <> v_key);
  perform pg_temp.eq('T5.06', 'the old name is closed for everybody', pg_temp.ears(v_all, v_was), 'no no no no no no no');
  perform pg_temp.eq('T5.07', 'the new name: everybody but the kicked one', pg_temp.ears(v_all, v_key), 'yes no yes no no no no');
  v_was := v_key;
  perform pg_temp.leave('G2', v_room);
  v_key := 'room:' || pg_temp.key(v_room);
  perform pg_temp.eq('T5.08', 'left: old and new name closed', pg_temp.ears(array['G2', 'M1'], v_was) || ' / ' || pg_temp.ears(array['G2', 'M1'], v_key),
    'no no / no yes');
  perform pg_temp.enter('G2', pg_temp.code(v_room));
  perform pg_temp.eq('T5.09', 'came back: may listen again, joining does not change the key',
    pg_temp.hears('G2', v_key) || (v_key = 'room:' || pg_temp.key(v_room))::text, 'yestrue');
  perform pg_temp.enter('G2', pg_temp.code(v_other), true);
  perform pg_temp.eq('T5.10', 'moved to another room: only that one',
    pg_temp.hears('G2', 'room:' || pg_temp.key(v_room)) || ' ' || pg_temp.hears('G2', 'room:' || pg_temp.key(v_other)), 'no yes');
  v_key := 'room:' || pg_temp.key(v_room);
  perform pg_temp.leave('M1', v_room);
  perform pg_temp.eq('T5.11', 'closed room: nobody', pg_temp.ears(v_all, v_key) || ' / ' || pg_temp.ears(v_all, 'room:' || pg_temp.key(v_room)),
    'no no no no no no no / no no no no no no no');

  -- sending and calling
  v_key := 'room:' || pg_temp.key(v_other);
  v_bad := '';
  foreach v_role in array array['G5', 'anon'] loop
    perform set_config('realtime.topic', v_key, true);
    v_r := pg_temp.call_as(v_role, format('with x as (insert into realtime.messages (topic, event, extension, payload, private) values (%L, ''room'', ''broadcast'', ''{"v": 99}'', true) returning 1) select to_jsonb(count(*)) from x', v_key));
    if pg_temp.s(v_r) not like '42501:%' then v_bad := v_bad || ' ' || v_role || ' sent: ' || v_r::text; end if;
    perform set_config('realtime.topic', v_key, true);
    v_r := pg_temp.call_as(v_role, 'with x as (delete from realtime.messages returning 1) select to_jsonb(count(*)) from x');
    if pg_temp.s(v_r) not like '42501:%' and v_r->>'resp' <> '0' then v_bad := v_bad || ' ' || v_role || ' deleted'; end if;
    perform set_config('realtime.topic', v_key, true);
    v_r := pg_temp.call_as(v_role, 'with x as (update realtime.messages set payload = ''{}'' returning 1) select to_jsonb(count(*)) from x');
    if pg_temp.s(v_r) not like '42501:%' and v_r->>'resp' <> '0' then v_bad := v_bad || ' ' || v_role || ' updated'; end if;
  end loop;
  perform pg_temp.eq('T5.12', 'no client can send, change or delete a message, not even a player of the room', v_bad, '');
  v_bad := '';
  foreach v_role in array array['G5', 'anon', 'service_role'] loop
    foreach v_sql in array array[format('select to_jsonb(private.room_can_listen(%L))', v_key),
      format('select to_jsonb(private.room_bell_topic(%L, %L))', v_other, pg_temp.uid('G5')),
      'select to_jsonb(enabled) from private.room_bell_config',
      'with x as (update private.room_bell_config set enabled = false returning 1) select to_jsonb(count(*)) from x',
      'select to_jsonb(channel_key) from private.rooms']
    loop
      if pg_temp.s(pg_temp.call_as(v_role, v_sql)) not like '42501:%' then v_bad := v_bad || ' ' || v_role || ': ' || v_sql; end if;
    end loop;
  end loop;
  perform pg_temp.eq('T5.13', 'no client role can call the helpers, read the switch or the keys', v_bad, '');
  perform pg_temp.reset();
end;
$do$;

-- ===========================================================================
-- T6. A bell that fails (only with the local stand-in)
-- ===========================================================================
do $do$
declare
  v_room uuid;
  v_key text;
  v_local boolean := obj_description(to_regnamespace('realtime'), 'pg_namespace') = 'A13.7 local stand-in';
  v_r jsonb;
begin
  v_room := pg_temp.mk(array['M1', 'G1', 'G2', 'G3']);
  perform pg_temp.rings(v_room);
  if v_local is not true then
    insert into t_checks (id, label, ok, info) values ('T6.01', 'skip', null, ''), ('T6.02', 'skip', null, ''), ('T6.03', 'skip', null, '');
  else
    execute $x$create or replace function realtime.send(payload jsonb, event text, topic text, private boolean default true) returns void
      language plpgsql as $y$ begin perform nextval('pg_temp.t_sends'); raise exception 'no realtime today'; end $y$ $x$;
    v_key := pg_temp.key(v_room);
    perform pg_temp.leave('G1', v_room);
    perform pg_temp.leave('M1', v_room);
    perform pg_temp.chk('T6.01', 'sending raises: the players are gone, one try, no second one on the new key',
      pg_temp.rings(v_room, v_key) = '' and pg_temp.active(v_room) = 2 and (select last_value from t_sends) = 1 and (select is_called from t_sends),
      (select last_value::text from t_sends));
    v_r := pg_temp.ready('G2', v_room);
    perform pg_temp.chk('T6.02', 'the next action still works and tries again', pg_temp.rings(v_room) = '' and (v_r->>'ok')::boolean
      and (select last_value from t_sends) = 2);
    execute 'drop function realtime.send(jsonb, text, text, boolean)';
    v_r := pg_temp.ready('G3', v_room);
    perform pg_temp.chk('T6.03', 'realtime.send is gone: the action still works', pg_temp.rings(v_room) = '' and (v_r->>'ok')::boolean
      and (pg_temp.pl(v_room, 'G3')).ready);
  end if;
  perform pg_temp.reset();
end;
$do$;

-- ===========================================================================
-- T7. All messages and answers of this run
-- ===========================================================================
do $do$
declare
  v_n integer;
  v_report text;
  v_passed integer;
  v_failed integer;
  v_skipped integer;
begin
  perform pg_temp.chk('T7.01', 'every message: {v} (and the id Supabase adds), a whole number, event room, private, broadcast',
    (select count(*) > 50 and bool_and((select array_agg(k) from jsonb_object_keys(b.payload) k) <@ array['v', 'id'] and b.payload ? 'v'
       and jsonb_typeof(b.payload->'v') = 'number' and b.payload->>'v' ~ '^[0-9]+$' and b.event = 'room' and b.private and b.extension = 'broadcast'
       and b.topic ~ '^room:[0-9a-f]{32}$') from t_bells b), (select count(*)::text from t_bells));
  perform pg_temp.chk('T7.02', 'no answer, name, code, photo or user in any message',
    not exists (select 1 from t_bells b where pg_temp.leaks(b.payload::text) or b.payload::text ~ 'webp|Zilci|Kâşif|13700000-0000-4000|a1370000'));
  perform pg_temp.chk('T7.03', 'the id Supabase adds is the one of the message, nothing of ours',
    not exists (select 1 from t_bells b where b.payload ? 'id' and b.payload->>'id' <> b.id::text));
  perform pg_temp.chk('T7.04', 'the key is in no answer except the one that asked for the bell',
    not exists (select 1 from t_log l where l.call !~ 'get_room_state\(.*''t''\)$' and l.res::text ~ 'room:[0-9a-f]{32}|channel_key|bell_version|"bell"')
    and not exists (select 1 from t_log l join t_bells b on l.call !~ 'get_room_state\(.*''t''\)$' and position(substr(b.topic, 6) in l.res::text) > 0)
    and (select count(*) > 150 from t_log), (select count(*)::text from t_log));
  perform pg_temp.chk('T7.05', 'with the bell on, no answer before the round closed', not exists (
    select 1 from t_log l where l.res->'resp'->'room'->>'phase' in ('lobby', 'countdown', 'playing') and pg_temp.leaks(l.res::text)));
  select count(*) into v_n from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and has_function_privilege('authenticated', p.oid, 'EXECUTE')
    and not exists (select 1 from pg_depend d where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e');
  perform pg_temp.eq('T7.06', 'exactly 41 public functions', v_n::text, '41');

  select count(*) filter (where ok), count(*) filter (where not ok), count(*) filter (where ok is null),
         coalesce(string_agg(format(E'\nFAIL %s: %s [%s]', id, label, left(info, 600)), '' order by n) filter (where not ok), '')
  into v_passed, v_failed, v_skipped, v_report
  from t_checks;
  raise exception using errcode = 'P0001', message = format(
    'A13.7 room bell tests: %s passed, %s failed, %s skipped. (Intentional error: everything is rolled back.)%s',
    v_passed, v_failed, v_skipped, v_report);
end;
$do$;

rollback;
