-- A13.1 tests: rooms and lobby (create_room, update_room_settings, join_room,
-- set_room_identity, set_room_ready, kick_room_player, leave_room,
-- get_room_state).
--
-- SAFE TO RUN: nothing is kept. Everything runs inside one transaction and the
-- script ALWAYS ends with an intentional error, which rolls back all fixture
-- and test rows. The error message IS the report:
--   "A13.1 room lobby tests: N passed, 0 failed, 0 skipped ..." -> all good
--   any line starting with FAIL                                 -> a rule is missing/wrong
-- Run in Supabase Dashboard -> SQL Editor. Dry run (before db push): see
-- supabase/tests/README.md, "A13.1 kuru deneme ve test sırası".
--
-- Actors: G1..G14 guests, M1..M4 members, X a token whose account is gone,
-- NOSUB / NONE / anon / service_role.
-- Time is simulated by moving the stored stamps back. What needs two real
-- connections (locks, races) is in a13_1_room_race.py (local only).

begin;

create temp table t_checks (n serial, id text, label text, ok boolean, info text) on commit drop;
create temp table t_log (n serial, actor text, call text, res jsonb) on commit drop;

create function pg_temp.uid(p_who text)
returns uuid
language sql
as $f$
  select case
    when p_who ~ '^G[0-9]+$' then ('13100000-0000-4000-8000-0000000001' || lpad(substr(p_who, 2), 2, '0'))::uuid
    when p_who ~ '^M[0-9]+$' then ('13100000-0000-4000-8000-0000000002' || lpad(substr(p_who, 2), 2, '0'))::uuid
    when p_who = 'X' then '13100000-0000-4000-8000-0000000009ff'::uuid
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

create function pg_temp.settings(p_actor text, p_room uuid, p_eras text default null, p_region text default null,
                                 p_kind text default null, p_seconds integer default 60)
returns jsonb
language sql
as $f$
  select pg_temp.call_as(p_actor, format('select public.update_room_settings(%L, %L, %L, %L, %L)',
                                         p_room, p_eras, p_region, p_kind, p_seconds))
$f$;

create function pg_temp.ident(p_actor text, p_room uuid, p_name text default null, p_avatar integer default null)
returns jsonb
language sql
as $f$
  select pg_temp.call_as(p_actor, format('select public.set_room_identity(%L, %L, %L)', p_room, p_name, p_avatar))
$f$;

create function pg_temp.ready(p_actor text, p_room uuid, p_ready boolean default true)
returns jsonb
language sql
as $f$
  select pg_temp.call_as(p_actor, format('select public.set_room_ready(%L, %L)', p_room, p_ready))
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

-- ---- looking at / moving the stored rows (as postgres) ----------------------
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

create function pg_temp.owner(p_room uuid)
returns text
language sql
as $f$
  select coalesce((select owner_seat::text from private.rooms where id = p_room), 'none')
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

-- last seen p_ago before now
create function pg_temp.seen(p_room uuid, p_who text, p_ago interval)
returns void
language sql
as $f$
  update private.room_players set last_seen_at = clock_timestamp() - p_ago
  where room_id = p_room and user_id = pg_temp.uid(p_who)
$f$;

-- the whole room happened p_by earlier
create function pg_temp.shift(p_room uuid, p_by interval)
returns void
language plpgsql
as $f$
begin
  update private.rooms set created_at = created_at - p_by, last_activity_at = last_activity_at - p_by where id = p_room;
  update private.room_players set joined_at = joined_at - p_by, last_seen_at = last_seen_at - p_by where room_id = p_room;
end;
$f$;

create function pg_temp.attempts(p_who text, p_kind text)
returns integer
language sql
as $f$
  select coalesce((select attempts from private.room_attempts where user_id = pg_temp.uid(p_who) and kind = p_kind), 0)
$f$;

-- a well formed code that no room has
create function pg_temp.free_code()
returns text
language plpgsql
as $f$
declare
  v text;
begin
  loop
    v := private.room_new_code();
    exit when not exists (select 1 from private.rooms where code = v);
  end loop;
  return v;
end;
$f$;

create function pg_temp.name_of(p_r jsonb, p_seat integer)
returns text
language sql
as $f$
  select e->>'display_name' from jsonb_array_elements(p_r->'resp'->'players') e where (e->>'seat')::int = p_seat
$f$;

-- everybody goes home: the next section starts clean
create function pg_temp.reset()
returns void
language plpgsql
as $f$
begin
  delete from private.rooms;
  delete from private.room_attempts;
end;
$f$;

do $do$
declare
  c_full constant text[] := array['status', 'unchanged', 'version', 'server_now', 'connected', 'connected[]',
    'room', 'room.room_id', 'room.code', 'room.kind', 'room.phase', 'room.max_players', 'room.owner_seat',
    'room.settings', 'room.settings.era_ids', 'room.settings.region_id', 'room.settings.kind',
    'room.settings.round_time_limit_seconds', 'me', 'me.seat', 'players', 'players[]', 'players[].seat',
    'players[].join_no', 'players[].display_name', 'players[].avatar_id', 'players[].is_guest', 'players[].ready'];
  c_tables constant text[] := array['rooms', 'room_players', 'room_games', 'room_rounds', 'room_guesses',
    'room_reactions', 'room_attempts'];
  v_r jsonb;
  v_r2 jsonb;
  v_a uuid;
  v_b uuid;
  v_c uuid;
  v_code text;
  v_ver integer;
  v_t timestamptz;
  v_t2 timestamptz;
  v_n integer;
  v_text text;
  v_actor text;
  v_call text;
  v_name text;
  v_calls text[];
  v_report text;
  v_passed integer;
  v_failed integer;
  v_p private.room_players;
begin
  -- The rooms of real people are hidden from the tests, and come back with the
  -- rollback.
  perform pg_temp.reset();

  insert into auth.users (id, aud, role, email, is_anonymous, last_sign_in_at)
  select pg_temp.uid('G' || i), 'authenticated', 'authenticated', null, true, now() from generate_series(1, 14) i
  union all
  select pg_temp.uid('M' || i), 'authenticated', 'authenticated', 'a13-1-m' || i || '@example.invalid', false, now()
  from generate_series(1, 4) i;
  update public.profiles set display_name = 'Defne', avatar_id = 3 where user_id = pg_temp.uid('M1');
  update public.profiles set display_name = 'DEFNE', avatar_id = 4 where user_id = pg_temp.uid('M2');
  update public.profiles set display_name = 'Yirmi Karakterlik Ad', avatar_id = 5 where user_id = pg_temp.uid('M3');
  update public.profiles set display_name = 'Yirmi Karakterlik Ad', avatar_id = 6 where user_id = pg_temp.uid('M4');
  insert into public.eras (id, sort_order, is_active) values ('a131_e1', 9131, true), ('a131_e2', 9132, true), ('a131_e3', 9133, false);
  insert into public.regions (id, sort_order, is_active, scoring_scale_km) values ('a131_region', 9131, true, 200);

  -- =========================================================================
  -- T1. Who may call
  -- =========================================================================
  v_r := pg_temp.mkroom('G1');
  v_a := pg_temp.rid(v_r);
  v_code := pg_temp.code(v_a);
  perform pg_temp.enter('G2', v_code);
  perform pg_temp.enter('G3', v_code);
  perform pg_temp.enter('G4', v_code);
  perform pg_temp.leave('G3', v_a);
  v_p := pg_temp.pl(v_a, 'G4');
  perform pg_temp.kick('G1', v_a, v_p.seat, v_p.join_no);
  v_calls := array[
    'select public.create_room()',
    format('select public.join_room(%L)', v_code),
    format('select public.get_room_state(%L)', v_a),
    format('select public.update_room_settings(%L, null, null, null, 60)', v_a),
    format('select public.set_room_identity(%L, %L)', v_a, 'Yeni Ad'),
    format('select public.set_room_ready(%L, true)', v_a),
    format('select public.kick_room_player(%L, 2, 2)', v_a),
    format('select public.leave_room(%L)', v_a)];
  foreach v_call in array v_calls
  loop
    v_name := substring(v_call from 'public\.([a-z_]+)');
    foreach v_actor in array array['NONE', 'NOSUB', 'anon', 'service_role', 'X']
    loop
      v_r := pg_temp.call_as(v_actor, v_call);
      v_text := case when v_actor in ('anon', 'service_role') then '42501:permission denied for function ' || v_name
                     when v_actor = 'X' and v_name not in ('create_room', 'join_room') then 'P0002:room_not_found'
                     else '42501:not_authenticated' end;
      perform pg_temp.eq('T1.' || v_name || '.' || v_actor, v_name || ' refused for ' || v_actor, pg_temp.s(v_r), v_text);
    end loop;
    if v_name not in ('create_room', 'join_room') then
      perform pg_temp.eq('T1.' || v_name || '.stranger', v_name || ': a stranger learns nothing',
        pg_temp.s(pg_temp.call_as('G5', v_call)), 'P0002:room_not_found');
      perform pg_temp.eq('T1.' || v_name || '.missing', v_name || ': a missing room gives the same answer',
        pg_temp.s(pg_temp.call_as('G2', replace(v_call, v_a::text, gen_random_uuid()::text))), 'P0002:room_not_found');
      perform pg_temp.eq('T1.' || v_name || '.null', v_name || ': null room',
        pg_temp.s(pg_temp.call_as('G2', replace(v_call, quote_literal(v_a), 'null'))), 'P0002:room_not_found');
      perform pg_temp.eq('T1.' || v_name || '.left', v_name || ': a player who left',
        pg_temp.s(pg_temp.call_as('G3', v_call)), case when v_name = 'leave_room' then 'left' else 'P0002:room_not_found' end);
      perform pg_temp.eq('T1.' || v_name || '.kicked', v_name || ': a removed player',
        pg_temp.s(pg_temp.call_as('G4', v_call)),
        case v_name when 'leave_room' then 'left' when 'get_room_state' then 'kicked' else 'P0002:room_not_found' end);
    end if;
  end loop;
  perform pg_temp.eq('T1.unchanged', 'none of these calls changed the room', pg_temp.active(v_a)::text, '2');
  foreach v_name in array c_tables
  loop
    foreach v_actor in array array['G1', 'anon', 'service_role']
    loop
      perform pg_temp.chk('T1.table.' || v_name || '.' || v_actor, 'private.' || v_name || ' closed to ' || v_actor,
        pg_temp.call_as(v_actor, format('select to_jsonb(count(*)) from private.%I', v_name))->>'state' = '42501'
        and not has_table_privilege(case when v_actor = 'G1' then 'authenticated' else v_actor end,
              'private.' || v_name, 'SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER'));
    end loop;
    perform pg_temp.chk('T1.rls.' || v_name, 'RLS on, no policy: private.' || v_name,
      (select relrowsecurity from pg_class where oid = ('private.' || v_name)::regclass)
      and not exists (select 1 from pg_policies where schemaname = 'private' and tablename = v_name));
  end loop;

  -- =========================================================================
  -- T2. create_room
  -- =========================================================================
  perform pg_temp.reset();
  v_r := pg_temp.mkroom('G1');
  v_a := pg_temp.rid(v_r);
  perform pg_temp.shape('T2.01', 'full answer: exact key set', v_r->'resp', c_full);
  perform pg_temp.chk('T2.02', 'code: 6 characters without I L O U 0 1',
    v_r->'resp'->'room'->>'code' ~ '^[A-HJKMNP-TV-Z2-9]{6}$', v_r->'resp'->'room'->>'code');
  perform pg_temp.chk('T2.03', 'defaults: party, lobby, 10 players, owner seat 1, whole pool, 60 s',
    (v_r->'resp'->'room') - array['room_id', 'code'] = jsonb_build_object('kind', 'party', 'phase', 'lobby', 'max_players', 10,
      'owner_seat', 1, 'settings', jsonb_build_object('era_ids', '[]'::jsonb, 'region_id', null, 'kind', null,
                                                      'round_time_limit_seconds', 60))
    and v_r->'resp'->'me' = '{"seat": 1}' and v_r->'resp'->'connected' = '[1]' and v_r->'resp'->'unchanged' = 'false',
    v_r::text);
  perform pg_temp.chk('T2.04', 'the creator: seat 1, join_no 1, profile name and avatar, guest, not ready',
    (select v_r->'resp'->'players' = jsonb_build_array(jsonb_build_object('seat', 1, 'join_no', 1, 'display_name', p.display_name,
       'avatar_id', p.avatar_id, 'is_guest', true, 'ready', false))
     from public.profiles p where p.user_id = pg_temp.uid('G1')), v_r::text);
  perform pg_temp.chk('T2.05', 'server_now is the clock, not the start of the transaction',
    (v_r->'resp'->>'server_now')::timestamptz > now(), v_r->'resp'->>'server_now');
  v_r := pg_temp.call_as('M1', 'select public.create_room(array[''a131_e2'', ''a131_e1''], ''a131_region'', ''real'', 120)');
  perform pg_temp.chk('T2.06', 'settings are stored and returned',
    v_r->'resp'->'room'->'settings'->>'region_id' = 'a131_region' and v_r->'resp'->'room'->'settings'->>'kind' = 'real'
    and v_r->'resp'->'room'->'settings'->'round_time_limit_seconds' = '120'
    and v_r->'resp'->'room'->'settings'->'era_ids' @> '["a131_e1", "a131_e2"]'
    and jsonb_array_length(v_r->'resp'->'room'->'settings'->'era_ids') = 2, v_r::text);
  perform pg_temp.chk('T2.07', 'a member is not a guest and keeps name and avatar',
    v_r->'resp'->'players'->0->>'display_name' = 'Defne' and v_r->'resp'->'players'->0->'is_guest' = 'false'
    and v_r->'resp'->'players'->0->'avatar_id' = '3', v_r::text);
  for v_call, v_text in
    values ('array[''nope'']', 'invalid_era'), ('array[''a131_e3'']', 'invalid_era'), ('array[''a131_e1'', ''a131_e1'']', 'invalid_era'),
           ('null, ''nope''', 'invalid_region'), ('null, null, ''nope''', 'invalid_kind'),
           ('null, null, null, 45', 'invalid_time_limit'), ('null, null, null, null', 'invalid_time_limit')
  loop
    perform pg_temp.eq('T2.08', 'create_room(' || v_call || ')',
      pg_temp.s(pg_temp.call_as('G2', 'select public.create_room(' || v_call || ')')), '22023:' || v_text);
  end loop;
  perform pg_temp.eq('T2.09', 'a refused creation is not counted', pg_temp.attempts('G2', 'create')::text, '0');
  v_r := pg_temp.mkroom('G1');
  perform pg_temp.chk('T2.10', 'a live old room: in_other_room with its code and phase, nothing else',
    v_r->'resp' = jsonb_build_object('status', 'in_other_room', 'code', pg_temp.code(v_a), 'phase', 'lobby'), v_r::text);
  perform pg_temp.chk('T2.11', '... and nothing changed or counted',
    pg_temp.active(v_a) = 1 and pg_temp.attempts('G1', 'create') = 1);
  v_r := pg_temp.mkroom('G1', true);
  perform pg_temp.chk('T2.12', 'p_leave_current: new room, the empty old one is closed',
    pg_temp.s(v_r) = 'ok' and pg_temp.rid(v_r) <> v_a
    and (select phase = 'closed' and closed_at is not null from private.rooms where id = v_a)
    and (pg_temp.pl(v_a, 'G1')).left_reason = 'moved', v_r::text);
  perform pg_temp.eq('T2.13', 'p_leave_current null counts as false',
    pg_temp.s(pg_temp.call_as('G1', 'select public.create_room(p_leave_current => null)')), 'in_other_room');
  for i in 3..10 loop
    v_r := pg_temp.mkroom('G1', true);
  end loop;
  perform pg_temp.eq('T2.14', 'the 10th room of the hour opens', pg_temp.s(v_r), 'ok');
  v_a := pg_temp.rid(v_r);
  perform pg_temp.eq('T2.15', 'the 11th is refused', pg_temp.s(pg_temp.mkroom('G1', true)), '55000:room_create_limited');
  perform pg_temp.eq('T2.16', '... and the current room is kept', pg_temp.active(v_a)::text, '1');
  update private.room_attempts set window_start = window_start - interval '61 minutes' where user_id = pg_temp.uid('G1');
  perform pg_temp.eq('T2.17', 'an hour later it works again', pg_temp.s(pg_temp.mkroom('G1', true)), 'ok');
  perform pg_temp.eq('T2.18', '... with a new window', pg_temp.attempts('G1', 'create')::text, '1');
  perform pg_temp.chk('T2.19', '500 codes: right alphabet, all 30 characters used, (nearly) no repeats',
    (select bool_and(c ~ '^[A-HJKMNP-TV-Z2-9]{6}$') and count(distinct c) >= 499
       and (select count(distinct ch) from unnest(string_to_array(string_agg(c, ''), null)) ch) = 30
     from (select private.room_new_code() as c from generate_series(1, 500)) x));

  -- =========================================================================
  -- T3. join_room: codes and attempts
  -- =========================================================================
  perform pg_temp.reset();
  v_r := pg_temp.mkroom('G1');
  v_a := pg_temp.rid(v_r);
  v_code := pg_temp.code(v_a);
  v_r := pg_temp.enter('G2', v_code);
  perform pg_temp.shape('T3.01', 'join answer: the full state', v_r->'resp', c_full);
  perform pg_temp.chk('T3.02', 'second player: seat 2, join_no 2, owner unchanged, both connected',
    v_r->'resp'->'me'->>'seat' = '2' and (pg_temp.pl(v_a, 'G2')).join_no = 2
    and pg_temp.owner(v_a) = '1' and v_r->'resp'->'connected' = '[1, 2]', v_r::text);
  v_ver := pg_temp.ver(v_a);
  v_r := pg_temp.enter('G2', v_code);
  perform pg_temp.chk('T3.03', 'already inside: same seat, no new version',
    v_r->'resp'->'me'->>'seat' = '2' and pg_temp.ver(v_a) = v_ver and pg_temp.active(v_a) = 2, v_r::text);
  v_r := pg_temp.enter('G3', ' ' || lower(left(v_code, 3)) || ' - ' || lower(right(v_code, 3)) || ' ');
  perform pg_temp.eq('T3.04', 'lower case, spaces and dash are accepted', pg_temp.s(v_r), 'ok');
  perform pg_temp.eq('T3.05', 'right codes are not counted', pg_temp.attempts('G3', 'code')::text, '0');
  v_n := 0;
  foreach v_text in array array[null, '', 'ABC', 'ABCDEFG', 'ILOU01', '<b>x</b>', repeat('A', 5000), pg_temp.free_code(), pg_temp.free_code()]
  loop
    v_n := v_n + 1;
    v_r := pg_temp.enter('G5', v_text);
    perform pg_temp.chk('T3.06.' || v_n, 'wrong or malformed code: the same single answer',
      v_r->'resp' = '{"status": "not_found"}', v_r::text);
  end loop;
  perform pg_temp.eq('T3.07', 'each of them is counted (the answer does not roll the counter back)',
    pg_temp.attempts('G5', 'code')::text, '9');
  perform pg_temp.eq('T3.08', 'the 10th wrong code is still answered', pg_temp.s(pg_temp.enter('G5', pg_temp.free_code())), 'not_found');
  v_r := pg_temp.enter('G5', pg_temp.free_code());
  perform pg_temp.chk('T3.09', 'the 11th try is blocked, with the waiting time',
    v_r->'resp'->>'status' = 'too_many_attempts' and (v_r->'resp'->>'retry_after_seconds')::int between 590 and 600
    and pg_temp.paths(v_r->'resp') = array['retry_after_seconds', 'status'], v_r::text);
  perform pg_temp.eq('T3.10', 'a RIGHT code gets the same answer while blocked', pg_temp.s(pg_temp.enter('G5', v_code)), 'too_many_attempts');
  perform pg_temp.eq('T3.11', 'blocked tries do not raise the counter', pg_temp.attempts('G5', 'code')::text, '10');
  perform pg_temp.eq('T3.12', 'the block is per person', pg_temp.s(pg_temp.enter('G6', v_code)), 'ok');
  update private.room_attempts set window_start = window_start - interval '10 minutes 1 second' where user_id = pg_temp.uid('G5');
  perform pg_temp.eq('T3.13', 'after 10 minutes the code works', pg_temp.s(pg_temp.enter('G5', v_code)), 'ok');
  insert into private.room_attempts (user_id, kind, window_start, attempts) values (pg_temp.uid('G2'), 'code', clock_timestamp(), 10);
  perform pg_temp.eq('T3.14', 'a blocked player still comes back to the own room', pg_temp.s(pg_temp.enter('G2', v_code)), 'ok');
  update private.rooms set phase = 'playing' where id = v_a;
  v_r := pg_temp.enter('G7', v_code);
  perform pg_temp.chk('T3.15', 'running game: in_progress', v_r->'resp' = '{"status": "in_progress"}', v_r::text);
  perform pg_temp.eq('T3.16', '... not counted as a wrong code', pg_temp.attempts('G7', 'code')::text, '0');
  perform pg_temp.eq('T3.17', '... a player of the room comes back in', pg_temp.s(pg_temp.enter('G3', v_code)), 'ok');
  update private.rooms set phase = 'lobby' where id = v_a;
  perform pg_temp.leave('G3', v_a);
  v_r := pg_temp.enter('G3', v_code);
  perform pg_temp.chk('T3.18', 'left and back: the free seat, a new join_no, one row',
    pg_temp.s(v_r) = 'ok' and (pg_temp.pl(v_a, 'G3')).seat = 3 and (pg_temp.pl(v_a, 'G3')).join_no = 6
    and (select count(*) from private.room_players where room_id = v_a and user_id = pg_temp.uid('G3')) = 1,
    to_jsonb(pg_temp.pl(v_a, 'G3'))::text);
  v_r := pg_temp.mkroom('G8');
  v_b := pg_temp.rid(v_r);
  v_r := pg_temp.enter('G8', v_code);
  perform pg_temp.chk('T3.19', 'from a live room: in_other_room, the old room is kept',
    v_r->'resp' = jsonb_build_object('status', 'in_other_room', 'code', pg_temp.code(v_b), 'phase', 'lobby')
    and pg_temp.active(v_b) = 1, v_r::text);
  v_r := pg_temp.enter('G8', v_code, true);
  perform pg_temp.chk('T3.20', 'p_leave_current moves the player',
    pg_temp.s(v_r) = 'ok' and pg_temp.rid(v_r) = v_a and (pg_temp.pl(v_b, 'G8')).left_reason = 'moved'
    and (select closed_at is not null from private.rooms where id = v_b), v_r::text);

  -- =========================================================================
  -- T4. Capacity
  -- =========================================================================
  perform pg_temp.reset();
  v_a := pg_temp.rid(pg_temp.mkroom('G1'));
  v_code := pg_temp.code(v_a);
  for i in 2..10 loop
    v_r := pg_temp.enter('G' || i, v_code);
  end loop;
  perform pg_temp.chk('T4.01', 'the 10th person gets in: seats 1..10', pg_temp.s(v_r) = 'ok' and pg_temp.active(v_a) = 10
    and (select array_agg(seat order by seat) = array[1,2,3,4,5,6,7,8,9,10]::smallint[] from private.room_players where room_id = v_a), v_r::text);
  v_r := pg_temp.enter('G11', v_code);
  perform pg_temp.chk('T4.02', 'the 11th: full', v_r->'resp' = '{"status": "full"}' and pg_temp.active(v_a) = 10, v_r::text);
  perform pg_temp.eq('T4.03', '... not counted as a wrong code', pg_temp.attempts('G11', 'code')::text, '0');
  v_b := pg_temp.rid(pg_temp.mkroom('G12'));
  perform pg_temp.eq('T4.04', 'full comes before in_other_room', pg_temp.s(pg_temp.enter('G12', v_code, true)), 'full');
  perform pg_temp.eq('T4.05', '... and the old room is not lost', pg_temp.active(v_b)::text, '1');
  perform pg_temp.leave('G4', v_a);
  v_r := pg_temp.enter('G11', v_code);
  perform pg_temp.chk('T4.06', 'a free seat is used again, with a new join_no',
    v_r->'resp'->'me'->>'seat' = '4' and (pg_temp.pl(v_a, 'G11')).join_no = 11, v_r::text);
  v_b := pg_temp.rid(pg_temp.mkroom('M1'));
  update private.rooms set max_players = 2 where id = v_b;
  perform pg_temp.eq('T4.07', 'max_players 2: the second gets in', pg_temp.s(pg_temp.enter('M2', pg_temp.code(v_b))), 'ok');
  perform pg_temp.eq('T4.08', '... the third is refused', pg_temp.s(pg_temp.enter('M3', pg_temp.code(v_b))), 'full');

  -- a duel row (later part): no code, no owner
  perform pg_temp.reset();
  insert into private.rooms (kind, code, max_players, owner_seat, round_time_limit_seconds)
  values ('duel', null, 2, null, 60) returning id into v_c;
  insert into private.room_players (room_id, user_id, seat, join_no, display_name, name_key, avatar_id, is_guest, joined_at, last_seen_at)
  values (v_c, pg_temp.uid('M3'), 1, 1, 'Düello', 'duello', 1, false, now(), now());
  v_r := pg_temp.state('M3', v_c);
  perform pg_temp.chk('T4.09', 'duel without code and owner: readable, nobody becomes owner',
    pg_temp.s(v_r) = 'ok' and v_r->'resp'->'room'->'code' = 'null' and v_r->'resp'->'room'->'owner_seat' = 'null'
    and v_r->'resp'->'room'->>'kind' = 'duel', v_r::text);
  begin
    insert into private.rooms (kind, code, max_players, round_time_limit_seconds) values ('duel', null, 3, 60);
    perform pg_temp.chk('T4.10', 'a duel has exactly 2 places', false);
  exception when check_violation then
    perform pg_temp.chk('T4.10', 'a duel has exactly 2 places', true);
  end;
  begin
    insert into private.rooms (kind, code, max_players, round_time_limit_seconds) values ('party', null, 10, 60);
    perform pg_temp.chk('T4.11', 'a party room has a code', false);
  exception when check_violation then
    perform pg_temp.chk('T4.11', 'a party room has a code', true);
  end;
  insert into private.rooms (kind, code, max_players, owner_seat, round_time_limit_seconds)
  values ('duel', null, 2, null, 60) returning id into v_c;
  begin
    insert into private.room_players (room_id, user_id, seat, join_no, display_name, name_key, avatar_id, is_guest, joined_at, last_seen_at)
    values (v_c, pg_temp.uid('M3'), 1, 1, 'İki oda', 'iki oda', 1, false, now(), now());
    perform pg_temp.chk('T4.12', 'the table itself refuses a second active room', false);
  exception when unique_violation then
    perform pg_temp.chk('T4.12', 'the table itself refuses a second active room', true);
  end;

  -- =========================================================================
  -- T5. Names when entering
  -- =========================================================================
  perform pg_temp.reset();
  update public.profiles set display_name = 'Gezgin' where user_id in (pg_temp.uid('G1'), pg_temp.uid('G2'));
  v_a := pg_temp.rid(pg_temp.mkroom('G1'));
  v_code := pg_temp.code(v_a);
  v_r := pg_temp.enter('G2', v_code);
  perform pg_temp.chk('T5.01', 'guest and guest: the later one gets an automatic name',
    pg_temp.name_of(v_r, 1) = 'Gezgin' and pg_temp.name_of(v_r, 2) ~ '^Kâşif[0-9]{4}$', v_r::text);
  perform pg_temp.ident('G1', v_a, 'dEfne');
  v_r := pg_temp.enter('M1', v_code);
  perform pg_temp.chk('T5.02', 'member against guest (other case): the member keeps the name, the guest is renamed',
    pg_temp.name_of(v_r, 3) = 'Defne' and pg_temp.name_of(v_r, 1) ~ '^Kâşif[0-9]{4}$', v_r::text);
  v_r := pg_temp.enter('M2', v_code);
  perform pg_temp.chk('T5.03', 'member and member: the later one gets " 2"',
    pg_temp.name_of(v_r, 3) = 'Defne' and pg_temp.name_of(v_r, 4) = 'DEFNE 2', v_r::text);
  perform pg_temp.enter('M3', v_code);
  v_r := pg_temp.enter('M4', v_code);
  perform pg_temp.chk('T5.04', 'a long name still fits with its number',
    pg_temp.name_of(v_r, 6) = 'Yirmi Karakterlik Ad 2', v_r::text);
  perform pg_temp.ident('G2', v_a, 'Pusula', 7);
  perform pg_temp.leave('G2', v_a);
  v_r := pg_temp.enter('G2', v_code);
  perform pg_temp.chk('T5.05', 'a returning guest keeps the name and avatar chosen in this room',
    (pg_temp.pl(v_a, 'G2')).display_name = 'Pusula' and (pg_temp.pl(v_a, 'G2')).avatar_id = 7, v_r::text);
  perform pg_temp.chk('T5.06', 'the profiles of the guests are untouched',
    (select count(*) = 2 from public.profiles where user_id in (pg_temp.uid('G1'), pg_temp.uid('G2')) and display_name = 'Gezgin'));

  -- =========================================================================
  -- T6. set_room_identity
  -- =========================================================================
  v_ver := pg_temp.ver(v_a);
  v_r := pg_temp.ident('G1', v_a, '  Uzun   Yol ', 9);
  perform pg_temp.chk('T6.01', 'name (cleaned) and avatar, version + 1',
    pg_temp.name_of(v_r, 1) = 'Uzun Yol' and (pg_temp.pl(v_a, 'G1')).avatar_id = 9 and pg_temp.ver(v_a) = v_ver + 1, v_r::text);
  perform pg_temp.shape('T6.02', 'answer: the full state', v_r->'resp', c_full);
  perform pg_temp.ident('G1', v_a, 'Uzun Yol', 9);
  perform pg_temp.ident('G1', v_a);
  perform pg_temp.eq('T6.03', 'no change: no new version', pg_temp.ver(v_a)::text, (v_ver + 1)::text);
  v_r := pg_temp.ident('G1', v_a, null, 2);
  perform pg_temp.chk('T6.04', 'avatar alone keeps the name', pg_temp.name_of(v_r, 1) = 'Uzun Yol' and (pg_temp.pl(v_a, 'G1')).avatar_id = 2);
  perform pg_temp.eq('T6.05', 'own name in another case is fine', pg_temp.s(pg_temp.ident('G1', v_a, 'UZUN YOL')), 'ok');
  perform pg_temp.eq('T6.06', 'the name of another player', pg_temp.s(pg_temp.ident('G1', v_a, 'PUSULA')), '55000:nickname_taken');
  perform pg_temp.eq('T6.07', 'a name of the room, member included', pg_temp.s(pg_temp.ident('G1', v_a, 'defne')), '55000:nickname_taken');
  foreach v_text in array array['', 'ab', repeat('a', 21), '12345', 'a<b>c', 'ad' || chr(8203) || 'ad']
  loop
    perform pg_temp.eq('T6.08', 'bad name ' || quote_literal(v_text), pg_temp.s(pg_temp.ident('G1', v_a, v_text)), '22023:nickname_invalid');
  end loop;
  foreach v_text in array array['admin', 'Moderator1', 'PastPin', 'H1stoguessr']
  loop
    perform pg_temp.eq('T6.09', 'reserved name ' || v_text, pg_temp.s(pg_temp.ident('G1', v_a, v_text)), '22023:nickname_reserved');
  end loop;
  perform pg_temp.eq('T6.10', 'avatar 0', pg_temp.s(pg_temp.ident('G1', v_a, null, 0)), '22023:avatar_invalid');
  perform pg_temp.eq('T6.11', 'avatar 13', pg_temp.s(pg_temp.ident('G1', v_a, null, 13)), '22023:avatar_invalid');
  perform pg_temp.eq('T6.12', 'a member uses the profile', pg_temp.s(pg_temp.ident('M1', v_a, 'Başka Ad')), '55000:not_guest');
  perform pg_temp.chk('T6.13', 'refusals changed nothing', (pg_temp.pl(v_a, 'G1')).display_name = 'UZUN YOL' and (pg_temp.pl(v_a, 'G1')).avatar_id = 2);
  update private.rooms set phase = 'countdown' where id = v_a;
  perform pg_temp.eq('T6.14', 'only in the lobby', pg_temp.s(pg_temp.ident('G1', v_a, 'Yeni Ad')), '55000:room_not_in_lobby');
  update private.rooms set phase = 'lobby' where id = v_a;

  -- =========================================================================
  -- T7. set_room_ready, update_room_settings
  -- =========================================================================
  v_ver := pg_temp.ver(v_a);
  v_r := pg_temp.ready('G2', v_a);
  perform pg_temp.chk('T7.01', 'ready, version + 1', (pg_temp.pl(v_a, 'G2')).ready and pg_temp.ver(v_a) = v_ver + 1, v_r::text);
  perform pg_temp.shape('T7.02', 'answer: the full state', v_r->'resp', c_full);
  perform pg_temp.ready('G2', v_a);
  perform pg_temp.eq('T7.03', 'again: no new version', pg_temp.ver(v_a)::text, (v_ver + 1)::text);
  perform pg_temp.eq('T7.04', 'null', pg_temp.s(pg_temp.ready('G2', v_a, null)), '22023:invalid_ready');
  v_r := pg_temp.settings('G1', v_a, '{a131_e1}', 'a131_region', 'ai', 30);
  perform pg_temp.chk('T7.05', 'the owner replaces all settings; ready marks stay',
    v_r->'resp'->'room'->'settings' = '{"era_ids": ["a131_e1"], "region_id": "a131_region", "kind": "ai", "round_time_limit_seconds": 30}'
    and (pg_temp.pl(v_a, 'G2')).ready and pg_temp.ver(v_a) = v_ver + 2, v_r::text);
  perform pg_temp.shape('T7.06', 'answer: the full state', v_r->'resp', c_full || array['room.settings.era_ids[]']);
  perform pg_temp.eq('T7.07', 'not the owner', pg_temp.s(pg_temp.settings('G2', v_a)), '55000:not_room_owner');
  perform pg_temp.eq('T7.08', 'bad era', pg_temp.s(pg_temp.settings('G1', v_a, '{nope}')), '22023:invalid_era');
  perform pg_temp.eq('T7.09', 'bad region', pg_temp.s(pg_temp.settings('G1', v_a, null, 'nope')), '22023:invalid_region');
  perform pg_temp.eq('T7.10', 'bad kind', pg_temp.s(pg_temp.settings('G1', v_a, null, null, 'nope')), '22023:invalid_kind');
  perform pg_temp.eq('T7.11', 'bad time', pg_temp.s(pg_temp.settings('G1', v_a, null, null, null, 90)), '22023:invalid_time_limit');
  perform pg_temp.eq('T7.12', 'no time (a room always has a clock)', pg_temp.s(pg_temp.settings('G1', v_a, null, null, null, null)), '22023:invalid_time_limit');
  perform pg_temp.eq('T7.13', 'refusals changed nothing', pg_temp.ver(v_a)::text, (v_ver + 2)::text);
  v_r := pg_temp.settings('G1', v_a);
  perform pg_temp.chk('T7.14', 'back to the whole pool',
    v_r->'resp'->'room'->'settings' = '{"era_ids": [], "region_id": null, "kind": null, "round_time_limit_seconds": 60}', v_r::text);
  update private.rooms set phase = 'playing' where id = v_a;
  perform pg_temp.eq('T7.15', 'settings only in the lobby', pg_temp.s(pg_temp.settings('G1', v_a)), '55000:room_not_in_lobby');
  perform pg_temp.eq('T7.16', 'ready only in the lobby', pg_temp.s(pg_temp.ready('G2', v_a, false)), '55000:room_not_in_lobby');
  v_p := pg_temp.pl(v_a, 'G2');
  perform pg_temp.eq('T7.17', 'kick only in the lobby', pg_temp.s(pg_temp.kick('G1', v_a, v_p.seat, v_p.join_no)), '55000:room_not_in_lobby');

  -- =========================================================================
  -- T8. kick_room_player
  -- =========================================================================
  perform pg_temp.reset();
  v_a := pg_temp.rid(pg_temp.mkroom('G1'));
  v_code := pg_temp.code(v_a);
  perform pg_temp.enter('G2', v_code);
  perform pg_temp.enter('G3', v_code);
  perform pg_temp.eq('T8.01', 'not the owner', pg_temp.s(pg_temp.kick('G2', v_a, 3, 3)), '55000:not_room_owner');
  perform pg_temp.eq('T8.02', 'oneself', pg_temp.s(pg_temp.kick('G1', v_a, 1, 1)), '55000:cannot_kick_self');
  perform pg_temp.eq('T8.03', 'an empty seat', pg_temp.s(pg_temp.kick('G1', v_a, 7, 1)), 'P0002:player_not_found');
  perform pg_temp.eq('T8.04', 'null seat', pg_temp.s(pg_temp.kick('G1', v_a, null, null)), 'P0002:player_not_found');
  perform pg_temp.leave('G3', v_a);
  perform pg_temp.enter('G4', v_code);
  perform pg_temp.eq('T8.05', 'the seat has a new person (old join_no): nobody is removed',
    pg_temp.s(pg_temp.kick('G1', v_a, 3, 3)) || '/' || pg_temp.active(v_a), 'P0002:player_not_found/3');
  v_ver := pg_temp.ver(v_a);
  v_r := pg_temp.kick('G1', v_a, 3, 4);
  perform pg_temp.shape('T8.06', 'answer: the full state', v_r->'resp', c_full);
  perform pg_temp.chk('T8.07', 'removed, version + 1', pg_temp.active(v_a) = 2 and (pg_temp.pl(v_a, 'G4')).left_reason = 'kicked'
    and pg_temp.ver(v_a) = v_ver + 1 and jsonb_array_length(v_r->'resp'->'players') = 2, v_r::text);
  v_r := pg_temp.state('G4', v_a);
  perform pg_temp.chk('T8.08', 'the removed player sees only "kicked"', v_r->'resp' = '{"status": "kicked"}', v_r::text);
  v_r := pg_temp.enter('G4', v_code);
  perform pg_temp.chk('T8.09', 'and cannot come back to THIS room',
    v_r->'resp' = '{"status": "kicked"}' and pg_temp.active(v_a) = 2, v_r::text);
  perform pg_temp.leave('G4', v_a);
  perform pg_temp.eq('T8.10', '... not even after "leaving" it', pg_temp.s(pg_temp.enter('G4', v_code, true)), 'kicked');
  v_b := pg_temp.rid(pg_temp.mkroom('G5'));
  v_r := pg_temp.enter('G4', pg_temp.code(v_b));
  perform pg_temp.chk('T8.11', 'the removed player enters ANOTHER room',
    pg_temp.s(v_r) = 'ok' and pg_temp.rid(v_r) = v_b and pg_temp.active(v_b) = 2, v_r::text);
  perform pg_temp.eq('T8.12', 'from there the first room still says kicked', pg_temp.s(pg_temp.enter('G4', v_code, true)), 'kicked');
  perform pg_temp.eq('T8.13', '... and the other room is kept', (pg_temp.pl(v_b, 'G4')).left_at::text, null);
  perform pg_temp.leave('G4', v_b);
  v_r := pg_temp.mkroom('G4');
  perform pg_temp.chk('T8.14', 'the removed player opens an own room', pg_temp.s(v_r) = 'ok' and pg_temp.owner(pg_temp.rid(v_r)) = '1', v_r::text);
  perform pg_temp.eq('T8.15', 'even the person who removed them can join it', pg_temp.s(pg_temp.enter('G1', pg_temp.code(pg_temp.rid(v_r)), true)), 'ok');

  -- =========================================================================
  -- T9. leave_room and ownership
  -- =========================================================================
  perform pg_temp.reset();
  v_a := pg_temp.rid(pg_temp.mkroom('G1'));
  v_code := pg_temp.code(v_a);
  for i in 2..5 loop
    perform pg_temp.enter('G' || i, v_code);
  end loop;
  perform pg_temp.seen(v_a, 'G2', interval '30 seconds');
  v_r := pg_temp.leave('G1', v_a);
  perform pg_temp.chk('T9.01', 'answer', v_r->'resp' = '{"status": "left"}', v_r::text);
  perform pg_temp.eq('T9.02', 'the owner leaves: the longest present CONNECTED player follows', pg_temp.owner(v_a), '3');
  v_ver := pg_temp.ver(v_a);
  perform pg_temp.leave('G1', v_a);
  perform pg_temp.eq('T9.03', 'a second click: same answer, nothing changes',
    pg_temp.s(pg_temp.leave('G1', v_a)) || pg_temp.ver(v_a), 'left' || v_ver);
  perform pg_temp.enter('G1', v_code);
  perform pg_temp.eq('T9.04', 'the old owner comes back as a normal player', pg_temp.owner(v_a), '3');
  perform pg_temp.leave('G5', v_a);
  perform pg_temp.eq('T9.05', 'a normal player leaves: same owner', pg_temp.owner(v_a), '3');

  perform pg_temp.seen(v_a, 'G3', interval '4 minutes 50 seconds');
  perform pg_temp.state('G4', v_a);
  perform pg_temp.eq('T9.06', 'owner silent for 4:50: still owner', pg_temp.owner(v_a), '3');
  perform pg_temp.seen(v_a, 'G3', interval '5 minutes 5 seconds');
  perform pg_temp.seen(v_a, 'G1', interval '30 seconds');
  v_r := pg_temp.state('G4', v_a);
  perform pg_temp.chk('T9.07', 'owner silent for 5 minutes: a connected player is owner in the same answer',
    v_r->'resp'->'room'->>'owner_seat' = '4' and pg_temp.owner(v_a) = '4', v_r::text);
  v_r := pg_temp.state('G3', v_a);
  perform pg_temp.chk('T9.08', 'the old owner returns to the seat, not to the ownership',
    v_r->'resp'->'me'->>'seat' = '3' and pg_temp.owner(v_a) = '4', v_r::text);
  perform pg_temp.eq('T9.09', '... and has no owner rights', pg_temp.s(pg_temp.settings('G3', v_a)), '55000:not_room_owner');
  perform pg_temp.seen(v_a, 'G1', interval '6 minutes');
  perform pg_temp.seen(v_a, 'G2', interval '6 minutes');
  perform pg_temp.seen(v_a, 'G3', interval '6 minutes');
  perform pg_temp.seen(v_a, 'G4', interval '6 minutes');
  perform pg_temp.state('G4', v_a);
  perform pg_temp.eq('T9.10', 'nobody was connected and the owner is the first to return: keeps it', pg_temp.owner(v_a), '4');
  perform pg_temp.seen(v_a, 'G4', interval '6 minutes');
  perform pg_temp.ready('G3', v_a);
  perform pg_temp.eq('T9.11', 'nobody was connected and somebody else returns first: gets it (action, not only state)', pg_temp.owner(v_a), '3');
  perform pg_temp.seen(v_a, 'G3', interval '5 minutes 5 seconds');
  perform pg_temp.eq('T9.12', 'a silent owner who acts is connected', pg_temp.s(pg_temp.settings('G3', v_a)), 'ok');
  perform pg_temp.seen(v_a, 'G1', interval '1 minute');
  perform pg_temp.seen(v_a, 'G2', interval '1 minute');
  perform pg_temp.seen(v_a, 'G4', interval '1 minute');
  perform pg_temp.leave('G3', v_a);
  perform pg_temp.eq('T9.13', 'the owner leaves and nobody is connected: no owner', pg_temp.owner(v_a), 'none');
  v_r := pg_temp.state('G2', v_a);
  perform pg_temp.chk('T9.14', '... the first to return becomes owner', v_r->'resp'->'room'->>'owner_seat' = '2', v_r::text);
  update private.rooms set owner_seat = null where id = v_a;
  perform pg_temp.seen(v_a, 'G2', interval '1 minute');
  v_r := pg_temp.enter('G6', v_code);
  perform pg_temp.chk('T9.15', '... also when it is a new player', v_r->'resp'->'room'->'owner_seat' = v_r->'resp'->'me'->'seat', v_r::text);
  update private.rooms set phase = 'playing', owner_seat = 2 where id = v_a;
  perform pg_temp.seen(v_a, 'G2', interval '50 seconds');
  perform pg_temp.state('G6', v_a);
  perform pg_temp.eq('T9.16', 'in a game: 50 s of silence is fine', pg_temp.owner(v_a), '2');
  perform pg_temp.seen(v_a, 'G2', interval '65 seconds');
  perform pg_temp.state('G6', v_a);
  perform pg_temp.eq('T9.17', '... 60 s is not', pg_temp.owner(v_a), (pg_temp.pl(v_a, 'G6')).seat::text);
  update private.rooms set phase = 'lobby' where id = v_a;
  delete from auth.users where id = pg_temp.uid('G6');
  v_r := pg_temp.state('G4', v_a);
  perform pg_temp.chk('T9.18', 'the owner deletes the account: the row is gone, ownership moves on',
    pg_temp.owner(v_a) = '4' and not exists (select 1 from private.room_players where user_id = pg_temp.uid('G6')), v_r::text);
  perform pg_temp.leave('G1', v_a);
  perform pg_temp.leave('G2', v_a);
  perform pg_temp.leave('G4', v_a);
  perform pg_temp.chk('T9.19', 'the last player closes the room',
    (select phase = 'closed' and closed_at is not null from private.rooms where id = v_a));
  perform pg_temp.eq('T9.20', 'its code is dead', pg_temp.s(pg_temp.enter('G1', v_code)), 'not_found');
  insert into private.rooms (code, owner_seat, round_time_limit_seconds) values (v_code, 1, 60);
  perform pg_temp.chk('T9.21', '... and may be used by a new room', (select count(*) = 2 from private.rooms where code = v_code));
  begin
    insert into private.rooms (code, owner_seat, round_time_limit_seconds) values (v_code, 1, 60);
    perform pg_temp.chk('T9.22', 'but not by two open rooms', false);
  exception when unique_violation then
    perform pg_temp.chk('T9.22', 'but not by two open rooms', true);
  end;

  -- =========================================================================
  -- T10. End of life
  -- =========================================================================
  perform pg_temp.reset();
  v_a := pg_temp.rid(pg_temp.mkroom('G1'));
  v_code := pg_temp.code(v_a);
  perform pg_temp.enter('G2', v_code);
  perform pg_temp.shift(v_a, interval '29 minutes 50 seconds');
  perform pg_temp.eq('T10.01', 'silent for 29:50: alive', pg_temp.s(pg_temp.state('G2', v_a)), 'ok');
  perform pg_temp.chk('T10.02', '... and the visit prolongs it',
    private.room_expires_at(v_a) > clock_timestamp() + interval '29 minutes');
  perform pg_temp.shift(v_a, interval '30 minutes 10 seconds');
  select max(last_seen_at) into v_t from private.room_players where room_id = v_a;
  v_r := pg_temp.state('G2', v_a);
  perform pg_temp.chk('T10.03', 'silent for 30 minutes: closed, a returning player does not revive it',
    v_r->'resp' = '{"status": "closed"}', v_r::text);
  perform pg_temp.chk('T10.04', 'closed_at is the time it expired, not the time somebody looked',
    (select closed_at = v_t + interval '30 minutes' from private.rooms where id = v_a),
    (select closed_at::text from private.rooms where id = v_a) || ' / ' || v_t);
  perform pg_temp.chk('T10.05', 'every player is out with reason closed',
    (select bool_and(left_reason = 'closed' and left_at is not null) from private.room_players where room_id = v_a));
  perform pg_temp.eq('T10.06', 'state for the others', pg_temp.s(pg_temp.state('G1', v_a)), 'closed');
  perform pg_temp.eq('T10.07', 'ready', pg_temp.s(pg_temp.ready('G1', v_a)), '55000:room_closed');
  perform pg_temp.eq('T10.08', 'settings', pg_temp.s(pg_temp.settings('G1', v_a)), '55000:room_closed');
  perform pg_temp.eq('T10.09', 'identity', pg_temp.s(pg_temp.ident('G1', v_a, 'Yeni Ad')), '55000:room_closed');
  perform pg_temp.eq('T10.10', 'kick', pg_temp.s(pg_temp.kick('G1', v_a, 2, 2)), '55000:room_closed');
  perform pg_temp.eq('T10.11', 'leave', pg_temp.s(pg_temp.leave('G1', v_a)), 'left');
  perform pg_temp.eq('T10.12', 'the code', pg_temp.s(pg_temp.enter('G3', v_code)), 'not_found');

  v_a := pg_temp.rid(pg_temp.mkroom('G1'));
  v_code := pg_temp.code(v_a);
  perform pg_temp.shift(v_a, interval '31 minutes');
  v_n := pg_temp.attempts('G3', 'code');
  v_r := pg_temp.enter('G3', v_code);
  perform pg_temp.chk('T10.13', 'a stranger with the code of an expired room nobody closed yet: not_found, counted, closed now',
    v_r->'resp' = '{"status": "not_found"}' and pg_temp.attempts('G3', 'code') = v_n + 1
    and (select closed_at is not null from private.rooms where id = v_a), v_r::text);

  v_a := pg_temp.rid(pg_temp.mkroom('G1'));
  perform pg_temp.enter('G2', pg_temp.code(v_a));
  perform pg_temp.shift(v_a, interval '2 hours');
  perform pg_temp.seen(v_a, 'G2', interval '10 seconds');
  perform pg_temp.eq('T10.14', 'an open page keeps the lobby alive', pg_temp.s(pg_temp.state('G2', v_a)), 'ok');
  update private.rooms set created_at = clock_timestamp() - interval '5 hours 59 minutes' where id = v_a;
  perform pg_temp.eq('T10.15', '5:59 h old', pg_temp.s(pg_temp.state('G2', v_a)), 'ok');
  update private.rooms set created_at = clock_timestamp() - interval '6 hours 1 minute' where id = v_a returning created_at into v_t;
  perform pg_temp.eq('T10.16', '6 h old: closed although somebody is there', pg_temp.s(pg_temp.state('G2', v_a)), 'closed');
  perform pg_temp.chk('T10.17', '... at 6 h', (select closed_at = v_t + interval '6 hours' from private.rooms where id = v_a));
  v_a := pg_temp.rid(pg_temp.mkroom('G1'));
  update private.rooms set phase = 'playing' where id = v_a;
  perform pg_temp.shift(v_a, interval '40 minutes');
  perform pg_temp.eq('T10.18', 'the 30 minute rule is for the lobby only', pg_temp.s(pg_temp.state('G1', v_a)), 'ok');
  perform pg_temp.shift(v_a, interval '6 hours');
  perform pg_temp.eq('T10.19', 'the 6 hour rule is for every phase', pg_temp.s(pg_temp.state('G1', v_a)), 'closed');

  -- =========================================================================
  -- T11. get_room_state: version and presence
  -- =========================================================================
  perform pg_temp.reset();
  v_a := pg_temp.rid(pg_temp.mkroom('G1'));
  v_code := pg_temp.code(v_a);
  perform pg_temp.enter('G2', v_code);
  perform pg_temp.enter('G3', v_code);
  v_ver := pg_temp.ver(v_a);
  v_r := pg_temp.state('G1', v_a);
  perform pg_temp.shape('T11.01', 'without a known version: the full state', v_r->'resp', c_full);
  v_r := pg_temp.state('G1', v_a, v_ver);
  perform pg_temp.shape('T11.02', 'same version: the small answer', v_r->'resp',
    array['status', 'unchanged', 'version', 'server_now', 'connected', 'connected[]']);
  perform pg_temp.chk('T11.03', '... says unchanged', v_r->'resp'->'unchanged' = 'true' and v_r->'resp'->'version' = to_jsonb(v_ver), v_r::text);
  perform pg_temp.seen(v_a, 'G2', interval '26 seconds');
  perform pg_temp.seen(v_a, 'G3', interval '20 seconds');
  v_r := pg_temp.state('G1', v_a, v_ver);
  perform pg_temp.chk('T11.04', 'a lost connection shows in the SMALL answer, without a new version [Ek 4]',
    v_r->'resp'->'unchanged' = 'true' and v_r->'resp'->'connected' = '[1, 3]', v_r::text);
  perform pg_temp.seen(v_a, 'G2', interval '2 minutes');
  v_r := pg_temp.state('G2', v_a, v_ver);
  perform pg_temp.chk('T11.05', 'the caller is always connected', v_r->'resp'->'connected' @> '[2]', v_r::text);
  v_r := pg_temp.state('G1', v_a, v_ver - 1);
  perform pg_temp.chk('T11.06', 'an old version: the full state', v_r->'resp'->'unchanged' = 'false' and v_r->'resp' ? 'players');
  v_r := pg_temp.state('G1', v_a, v_ver + 50);
  perform pg_temp.chk('T11.07', 'a version from the future: the full state', v_r->'resp'->'unchanged' = 'false' and v_r->'resp' ? 'players');
  perform pg_temp.seen(v_a, 'G1', interval '4 seconds');
  v_t := (pg_temp.pl(v_a, 'G1')).last_seen_at;
  perform pg_temp.state('G1', v_a, v_ver);
  perform pg_temp.chk('T11.08', 'seen 4 s ago: nothing is written', (pg_temp.pl(v_a, 'G1')).last_seen_at = v_t);
  perform pg_temp.seen(v_a, 'G1', interval '6 seconds');
  perform pg_temp.state('G1', v_a, v_ver);
  perform pg_temp.chk('T11.09', 'seen 6 s ago: stamped with the clock', (pg_temp.pl(v_a, 'G1')).last_seen_at > clock_timestamp() - interval '2 seconds');
  perform pg_temp.eq('T11.10', 'reading and presence never change the version', pg_temp.ver(v_a)::text, v_ver::text);
  v_t2 := (select last_activity_at from private.rooms where id = v_a);
  perform pg_temp.leave('G3', v_a);
  perform pg_temp.chk('T11.11', 'a leave does change it', pg_temp.ver(v_a) = v_ver + 1
    and (select last_activity_at > v_t2 from private.rooms where id = v_a));
  perform pg_temp.chk('T11.12', 'connected lists only people in the room', pg_temp.state('G1', v_a)->'resp'->'connected' = '[1, 2]');
  update private.rooms set phase = 'result' where id = v_a;
  v_r := pg_temp.state('G1', v_a);
  perform pg_temp.shape('T11.13', 'outside the lobby: header and players only (A13.2 adds the rest)', v_r->'resp', c_full);

  -- =========================================================================
  -- T12. An expired old room never blocks its player (in_other_room)
  -- =========================================================================
  perform pg_temp.reset();
  v_a := pg_temp.rid(pg_temp.mkroom('G1'));
  perform pg_temp.enter('G2', pg_temp.code(v_a));
  v_b := pg_temp.rid(pg_temp.mkroom('G3'));
  perform pg_temp.shift(v_a, interval '31 minutes');
  v_r := pg_temp.mkroom('G1', false);
  perform pg_temp.chk('T12.01', 'old room silent for 31 min: create_room without p_leave_current opens a new one',
    pg_temp.s(v_r) = 'ok' and pg_temp.rid(v_r) <> v_a, v_r::text);
  perform pg_temp.chk('T12.02', '... the old room is closed, for everybody',
    (select phase = 'closed' from private.rooms where id = v_a) and (pg_temp.pl(v_a, 'G1')).left_reason = 'closed'
    and (pg_temp.pl(v_a, 'G2')).left_reason = 'closed');
  v_a := pg_temp.rid(pg_temp.mkroom('G2'));
  perform pg_temp.shift(v_a, interval '31 minutes');
  v_r := pg_temp.enter('G2', pg_temp.code(v_b), false);
  perform pg_temp.chk('T12.03', 'old room silent for 31 min: join_room without p_leave_current enters the other room',
    pg_temp.s(v_r) = 'ok' and pg_temp.rid(v_r) = v_b, v_r::text);
  perform pg_temp.chk('T12.04', '... the old room is closed at its own time',
    (select phase = 'closed' and closed_at < clock_timestamp() - interval '30 seconds' from private.rooms where id = v_a)
    and (pg_temp.pl(v_a, 'G2')).left_reason = 'closed');
  v_a := pg_temp.rid(pg_temp.mkroom('G4'));
  perform pg_temp.shift(v_a, interval '29 minutes');
  perform pg_temp.eq('T12.05', 'silent for 29 min: still a live room (create)', pg_temp.s(pg_temp.mkroom('G4')), 'in_other_room');
  perform pg_temp.eq('T12.06', 'silent for 29 min: still a live room (join)', pg_temp.s(pg_temp.enter('G4', pg_temp.code(v_b))), 'in_other_room');
  update private.rooms set phase = 'playing' where id = v_a;
  perform pg_temp.chk('T12.07', 'in_other_room tells the phase (a running game is a bigger loss)',
    pg_temp.mkroom('G4')->'resp'->>'phase' = 'playing');

  -- =========================================================================
  -- T13. Deletion chain, nothing leaks, public surface
  -- =========================================================================
  v_a := pg_temp.rid(pg_temp.mkroom('M1'));
  perform pg_temp.enter('M2', pg_temp.code(v_a));
  perform pg_temp.enter('M1', 'ABC');
  perform pg_temp.chk('T13.01', 'every answer of this run: no user id, player row id, channel key or key name',
    not exists (
      select 1 from t_log l
      where l.res::text ~* '13100000-0000-4000|user_id|channel_key|player_id|name_key|last_seen|join_counter'
         or exists (select 1 from private.rooms r where position(r.channel_key in l.res::text) > 0)
         or exists (select 1 from private.room_players p where position(p.id::text in l.res::text) > 0)),
    (select left(string_agg(l.call, ' | '), 300) from t_log l
     where l.res::text ~* '13100000-0000-4000|user_id|channel_key|player_id|name_key|last_seen|join_counter'));
  perform pg_temp.chk('T13.02', 'no error carries detail or hint (except the database''s own refusal)',
    not exists (select 1 from t_log l where not (l.res->>'ok')::boolean and l.res->>'msg' not like 'permission denied%'
                and (l.res->>'detail' <> '' or l.res->>'hint' <> '')));
  delete from auth.users where id = pg_temp.uid('M1');
  perform pg_temp.chk('T13.03', 'a deleted account takes the player row and the counters along',
    not exists (select 1 from private.room_players where user_id = pg_temp.uid('M1'))
    and not exists (select 1 from private.room_attempts where user_id = pg_temp.uid('M1')) and pg_temp.active(v_a) = 1);
  delete from private.rooms where id = v_a;
  perform pg_temp.chk('T13.04', 'a deleted room takes its players along',
    not exists (select 1 from private.room_players where room_id = v_a));
  select count(*) into v_n from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and has_function_privilege('authenticated', p.oid, 'EXECUTE')
    and not exists (select 1 from pg_depend d where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e');
  perform pg_temp.eq('T13.05', 'authenticated can execute exactly 36 public functions', v_n::text, '36');
  perform pg_temp.chk('T13.06', 'the game tables of A13.2 are still empty',
    not exists (select 1 from private.room_games) and not exists (select 1 from private.room_rounds)
    and not exists (select 1 from private.room_guesses) and not exists (select 1 from private.room_reactions));

  -- =========================================================================
  -- Report
  -- =========================================================================
  select count(*) filter (where ok), count(*) filter (where not ok),
         coalesce(string_agg(format(E'\nFAIL %s: %s [%s]', id, label, left(info, 600)), '' order by n) filter (where not ok), '')
  into v_passed, v_failed, v_report
  from t_checks;
  raise exception using errcode = 'P0001', message = format(
    'A13.1 room lobby tests: %s passed, %s failed, 0 skipped. (Intentional error: everything is rolled back.)%s',
    v_passed, v_failed, v_report);
end;
$do$;

rollback;
