-- A13.1 part 2: room and lobby RPCs.
-- Plan: docs/design/a13_plan.md; contracts: CLAUDE.md "Oda modu, sunucu (A13.1)".
--
-- Public RPCs (EXECUTE for authenticated only; guests are authenticated):
--   create_room, update_room_settings, join_room, set_room_identity,
--   set_room_ready, kick_room_player, leave_room, get_room_state
--
-- Rules
--   * Lock order: profile (create_room / join_room only) -> room(s), by id ->
--     player rows. No function takes a profile lock while it holds a room.
--   * After a room lock the clock is clock_timestamp(): now() is the start of
--     the transaction and is stale in a call that waited for the lock.
--   * Every writing call: lock the room, private.room_advance (close an
--     expired room, hand over ownership), then its own work.
--   * get_room_state looks WITHOUT a lock; only when something is due it locks
--     the room and advances it (the due check is repeated after the lock).
--   * "Seen" stamps are written last, at most every 5 s, and never wait
--     (SKIP LOCKED).
--   * A wrong code is an answer ({status: not_found}), not an error: an error
--     would roll the attempt counter back.
--   * user_id, player row ids and channel_key are in no answer. Players are
--     addressed by seat + join_no (a seat is reused, a join_no never is).
--   * Missing, foreign and left rooms all give P0002 room_not_found. Only the
--     removed player sees {status: kicked}, for that room only.

-- ---------------------------------------------------------------------------
-- 1. Constants (the only place of each number)
-- ---------------------------------------------------------------------------
create function private.room_connected_window() returns interval
language sql immutable parallel safe security definer set search_path = ''
as $$ select interval '25 seconds' $$;

create function private.room_seen_interval() returns interval
language sql immutable parallel safe security definer set search_path = ''
as $$ select interval '5 seconds' $$;

create function private.room_lobby_idle() returns interval
language sql immutable parallel safe security definer set search_path = ''
as $$ select interval '30 minutes' $$;

create function private.room_max_age() returns interval
language sql immutable parallel safe security definer set search_path = ''
as $$ select interval '6 hours' $$;

-- How long a silent owner keeps the room: 5 min in the lobby (they may be
-- sending the link in another app), 60 s in a running game.
create function private.room_owner_grace(p_phase text) returns interval
language sql immutable parallel safe security definer set search_path = ''
as $$ select case when p_phase = 'lobby' then interval '5 minutes' else interval '60 seconds' end $$;

create function private.room_attempt_window(p_kind text) returns interval
language sql immutable parallel safe security definer set search_path = ''
as $$ select case p_kind when 'code' then interval '10 minutes' when 'create' then interval '1 hour' end $$;

create function private.room_attempt_limit() returns integer
language sql immutable parallel safe security definer set search_path = ''
as $$ select 10 $$;

-- ---------------------------------------------------------------------------
-- 2. Room codes
-- ---------------------------------------------------------------------------
-- 6 characters of a 30 letter alphabet (no I L O U 0 1). Bytes >= 240 are
-- dropped, so every character is equally likely.
create function private.room_new_code()
returns text
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  c_alphabet constant text := 'ABCDEFGHJKMNPQRSTVWXYZ23456789';
  v_code text := '';
  v_bytes bytea;
  v_byte integer;
begin
  while length(v_code) < 6 loop
    v_bytes := extensions.gen_random_bytes(16);
    for i in 0..15 loop
      v_byte := get_byte(v_bytes, i);
      if v_byte < 240 and length(v_code) < 6 then
        v_code := v_code || substr(c_alphabet, v_byte % 30 + 1, 1);
      end if;
    end loop;
  end loop;
  return v_code;
end;
$$;

-- What a person typed -> code form (upper case, spaces and dashes dropped);
-- null when it cannot be a code. Collation independent.
create function private.room_code_clean(p_code text)
returns text
language sql
immutable
security definer
set search_path = ''
as $$
  select case when c.code ~ '^[ABCDEFGHJKMNPQRSTVWXYZ23456789]{6}$' then c.code end
  from (select translate(left(p_code, 40), 'abcdefghijklmnopqrstuvwxyz -', 'ABCDEFGHIJKLMNOPQRSTUVWXYZ') as code) c
$$;

-- ---------------------------------------------------------------------------
-- 3. Attempt counters (fixed window; the caller holds the profile lock)
-- ---------------------------------------------------------------------------
create function private.room_attempts_blocked_until(p_uid uuid, p_kind text, p_now timestamptz)
returns timestamptz
language sql
stable
security definer
set search_path = ''
as $$
  select a.window_start + private.room_attempt_window(p_kind)
  from private.room_attempts a
  where a.user_id = p_uid and a.kind = p_kind
    and a.attempts >= private.room_attempt_limit()
    and a.window_start + private.room_attempt_window(p_kind) > p_now
$$;

create function private.room_attempt_add(p_uid uuid, p_kind text, p_now timestamptz)
returns void
language sql
volatile
security definer
set search_path = ''
as $$
  insert into private.room_attempts as a (user_id, kind, window_start, attempts)
  values (p_uid, p_kind, p_now, 1)
  on conflict (user_id, kind) do update
    set window_start = case when a.window_start + private.room_attempt_window(p_kind) <= p_now
                            then p_now else a.window_start end,
        attempts = case when a.window_start + private.room_attempt_window(p_kind) <= p_now
                        then 1 else a.attempts + 1 end
$$;

-- ---------------------------------------------------------------------------
-- 4. What is due, and applying it
-- ---------------------------------------------------------------------------
-- When the room ends by itself. An open page counts as activity (last_seen_at).
create function private.room_expires_at(p_room_id uuid)
returns timestamptz
language sql
stable
security definer
set search_path = ''
as $$
  -- least() / greatest() ignore nulls.
  select least(
    r.created_at + private.room_max_age(),
    case when r.phase = 'lobby' then
      greatest(r.last_activity_at,
               (select max(p.last_seen_at) from private.room_players p
                where p.room_id = r.id and p.left_at is null)) + private.room_lobby_idle()
    end)
  from private.rooms r
  where r.id = p_room_id and r.closed_at is null
$$;

-- Longest present CONNECTED player other than p_except (null = nobody).
-- p_caller is the player whose request is running: always connected.
create function private.room_heir(p_room_id uuid, p_except uuid, p_caller uuid, p_now timestamptz)
returns smallint
language sql
stable
security definer
set search_path = ''
as $$
  select p.seat
  from private.room_players p
  where p.room_id = p_room_id
    and p.left_at is null
    and p.id is distinct from p_except
    and (p.id = p_caller or p.last_seen_at > p_now - private.room_connected_window())
  order by p.join_no
  limit 1
$$;

-- The seat that must become owner now; null = nothing to change.
create function private.room_new_owner(p_room_id uuid, p_caller uuid, p_now timestamptz)
returns smallint
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_room private.rooms%rowtype;
  v_owner private.room_players%rowtype;
begin
  select * into v_room from private.rooms r where r.id = p_room_id;
  if not found or v_room.closed_at is not null or v_room.kind <> 'party' then
    return null;
  end if;
  select * into v_owner from private.room_players p
  where p.room_id = p_room_id and p.seat = v_room.owner_seat and p.left_at is null;
  if found and (v_owner.id = p_caller
                or v_owner.last_seen_at > p_now - private.room_owner_grace(v_room.phase)) then
    return null;
  end if;
  return private.room_heir(p_room_id, v_owner.id, p_caller, p_now);
end;
$$;

create function private.room_is_due(p_room_id uuid, p_caller uuid, p_now timestamptz)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(private.room_expires_at(p_room_id) <= p_now, false)
      or private.room_new_owner(p_room_id, p_caller, p_now) is not null
$$;

-- Caller holds the room lock.
create function private.room_close(p_room_id uuid, p_at timestamptz)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
begin
  update private.rooms r
  set phase = 'closed', closed_at = greatest(p_at, r.created_at), phase_ends_at = null, version = r.version + 1
  where r.id = p_room_id and r.closed_at is null;
  update private.room_players p
  set left_at = p_at, left_reason = 'closed', ready = false
  where p.room_id = p_room_id and p.left_at is null;
end;
$$;

-- Applies everything that is due. Caller holds the room lock and read p_now
-- after it. The end of life is checked first and with the stored stamps, so a
-- returning player never revives an expired room; it closes at the time it
-- expired, not at the time somebody noticed.
create function private.room_advance(p_room_id uuid, p_caller uuid, p_now timestamptz)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_expires timestamptz := private.room_expires_at(p_room_id);
  v_owner smallint;
begin
  if v_expires <= p_now then
    perform private.room_close(p_room_id, v_expires);
    return;
  end if;
  v_owner := private.room_new_owner(p_room_id, p_caller, p_now);
  if v_owner is not null then
    update private.rooms r set owner_seat = v_owner, version = r.version + 1 where r.id = p_room_id;
  end if;
end;
$$;

-- ---------------------------------------------------------------------------
-- 5. Presence and the answer
-- ---------------------------------------------------------------------------
-- Never waits: a busy row is simply not stamped this time.
create function private.room_mark_seen(p_player_id uuid, p_now timestamptz)
returns void
language sql
volatile
security definer
set search_path = ''
as $$
  update private.room_players p
  set last_seen_at = p_now
  where p.id in (
    select q.id from private.room_players q
    where q.id = p_player_id and q.left_at is null
      and q.last_seen_at <= p_now - private.room_seen_interval()
    for no key update skip locked)
$$;

-- The ONE room answer, read in one snapshot, from the point of view of one
-- player row. null = this player is not in the room any more.
create function private.room_state_view(p_player_id uuid, p_known_version integer, p_now timestamptz)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when me.left_reason = 'kicked' then jsonb_build_object('status', 'kicked')
    when me.left_reason = 'closed' then jsonb_build_object('status', 'closed')
    when me.left_at is not null then null
    else
      jsonb_build_object(
        'status', 'ok',
        'unchanged', p_known_version is not distinct from r.version,
        'version', r.version,
        'server_now', p_now,
        'connected', (
          select coalesce(jsonb_agg(p.seat order by p.seat), '[]'::jsonb)
          from private.room_players p
          where p.room_id = r.id and p.left_at is null
            and (p.id = me.id or p.last_seen_at > p_now - private.room_connected_window())))
      || case when p_known_version is not distinct from r.version then '{}'::jsonb
         else jsonb_build_object(
           'room', jsonb_build_object(
             'room_id', r.id,
             'code', r.code,
             'kind', r.kind,
             'phase', r.phase,
             'max_players', r.max_players,
             'owner_seat', r.owner_seat,
             'settings', jsonb_build_object(
               'era_ids', coalesce(to_jsonb(r.filter_era_ids), '[]'::jsonb),
               'region_id', r.filter_region_id,
               'kind', r.filter_kind,
               'round_time_limit_seconds', r.round_time_limit_seconds)),
           'me', jsonb_build_object('seat', me.seat),
           'players', (
             select coalesce(jsonb_agg(jsonb_build_object(
                      'seat', p.seat,
                      'join_no', p.join_no,
                      'display_name', p.display_name,
                      'avatar_id', p.avatar_id,
                      'is_guest', p.is_guest,
                      'ready', p.ready) order by p.seat), '[]'::jsonb)
             from private.room_players p
             where p.room_id = r.id and p.left_at is null))
         end
  end
  from private.room_players me
  join private.rooms r on r.id = me.room_id
  where me.id = p_player_id
$$;

-- ---------------------------------------------------------------------------
-- 6. Entering and leaving (caller holds the room lock)
-- ---------------------------------------------------------------------------
create function private.room_name_free(p_room_id uuid, p_name_key text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select not exists (
    select 1 from private.room_players p
    where p.room_id = p_room_id and p.left_at is null and p.name_key = p_name_key)
$$;

-- Automatic guest name that is free in the room (and is not p_avoid_key).
create function private.room_guest_name(p_room_id uuid, p_avoid_key text)
returns text
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_name text;
begin
  -- At most 10 of 10,000 names are in use: this ends after a try or two.
  loop
    v_name := private.guest_nickname();
    exit when private.nickname_key(v_name) is distinct from p_avoid_key
          and private.room_name_free(p_room_id, private.nickname_key(v_name));
  end loop;
  return v_name;
end;
$$;

-- Seats a person who is not in the room (new or returning). Names are unique
-- in the room: a member keeps the profile name and a guest using it gets an
-- automatic one; of two members the later one gets " 2".
create function private.room_enter(p_room_id uuid, p_uid uuid, p_now timestamptz)
returns uuid
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_old private.room_players%rowtype;
  v_guest boolean;
  v_name text;
  v_base text;
  v_key text;
  v_avatar smallint;
  v_seat smallint;
  v_join_no integer;
  v_id uuid;
  v_n integer := 1;
begin
  select u.is_anonymous is distinct from false into v_guest from auth.users u where u.id = p_uid;
  v_guest := coalesce(v_guest, true);
  select p.display_name, p.avatar_id into v_name, v_avatar from public.profiles p where p.user_id = p_uid;
  select * into v_old from private.room_players p where p.room_id = p_room_id and p.user_id = p_uid;
  if v_guest and v_old.is_guest then
    -- A returning guest keeps what they chose in this room.
    v_name := v_old.display_name;
    v_avatar := v_old.avatar_id;
  end if;

  v_name := coalesce(nullif(btrim(v_name), ''), private.room_guest_name(p_room_id, null));
  v_key := private.nickname_key(v_name);
  if v_guest then
    if not private.room_name_free(p_room_id, v_key) then
      v_name := private.room_guest_name(p_room_id, null);
      v_key := private.nickname_key(v_name);
    end if;
  else
    update private.room_players p
    set (display_name, name_key) = (select g.n, private.nickname_key(g.n)
                                    from (select private.room_guest_name(p_room_id, v_key) as n offset 0) g)
    where p.room_id = p_room_id and p.left_at is null and p.is_guest and p.name_key = v_key;
    v_base := v_name;
    while not private.room_name_free(p_room_id, v_key) loop
      v_n := v_n + 1;
      v_name := rtrim(left(v_base, 26)) || ' ' || v_n;
      v_key := private.nickname_key(v_name);
    end loop;
  end if;

  select s.n::smallint into v_seat
  from generate_series(1, 10) as s(n)
  where not exists (select 1 from private.room_players p
                    where p.room_id = p_room_id and p.left_at is null and p.seat = s.n)
  order by s.n
  limit 1;

  update private.rooms r
  set join_counter = r.join_counter + 1, version = r.version + 1, last_activity_at = p_now
  where r.id = p_room_id
  returning r.join_counter into v_join_no;

  insert into private.room_players as p
    (room_id, user_id, seat, join_no, display_name, name_key, avatar_id, is_guest, joined_at, last_seen_at)
  values (p_room_id, p_uid, v_seat, v_join_no, v_name, v_key, v_avatar, v_guest, p_now, p_now)
  on conflict (room_id, user_id) do update
    set seat = excluded.seat, join_no = excluded.join_no, display_name = excluded.display_name,
        name_key = excluded.name_key, avatar_id = excluded.avatar_id, is_guest = excluded.is_guest,
        ready = false, joined_at = excluded.joined_at, last_seen_at = excluded.last_seen_at,
        left_at = null, left_reason = null
  returning p.id into v_id;
  return v_id;
end;
$$;

-- One player goes. The owner's seat passes to the longest present connected
-- player; with nobody connected it stays empty and the first one to come back
-- gets it (room_advance). The last player closes the room.
create function private.room_remove_player(p_player_id uuid, p_reason text, p_now timestamptz)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_player private.room_players%rowtype;
begin
  update private.room_players p
  set left_at = p_now, left_reason = p_reason, ready = false
  where p.id = p_player_id and p.left_at is null
  returning p.* into v_player;
  if not found then
    return;
  end if;

  if not exists (select 1 from private.room_players p where p.room_id = v_player.room_id and p.left_at is null) then
    perform private.room_close(v_player.room_id, p_now);
    return;
  end if;

  update private.rooms r
  set version = r.version + 1,
      last_activity_at = p_now,
      owner_seat = case when r.owner_seat = v_player.seat
                        then private.room_heir(r.id, v_player.id, null, p_now) else r.owner_seat end
  where r.id = v_player.room_id;
end;
$$;

-- ---------------------------------------------------------------------------
-- 7. Shared start of the RPCs
-- ---------------------------------------------------------------------------
-- The caller, with the profile row locked (serialises one person's room
-- changes). A deleted account's token has no profile.
create function private.room_lock_caller()
returns uuid
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_uid();
begin
  perform 1 from public.profiles p where p.user_id = v_uid for no key update;
  if not found then
    perform private.raise_error('42501', 'not_authenticated');
  end if;
  return v_uid;
end;
$$;

-- Locks the room of an action, applies what is due and returns the caller's
-- ACTIVE player row. Membership is checked before the lock: a stranger can
-- neither hold the lock nor learn that the room exists.
create function private.room_lock_member(p_room_id uuid)
returns private.room_players
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_uid();
  v_me private.room_players%rowtype;
begin
  select * into v_me from private.room_players p where p.room_id = p_room_id and p.user_id = v_uid;
  if not found or v_me.left_reason in ('left', 'kicked', 'moved') then
    perform private.raise_error('P0002', 'room_not_found');
  end if;
  perform 1 from private.rooms r where r.id = p_room_id for update;
  perform private.room_advance(p_room_id, v_me.id, clock_timestamp());

  select * into v_me from private.room_players p where p.room_id = p_room_id and p.user_id = v_uid;
  if v_me.left_reason = 'closed' then
    perform private.raise_error('55000', 'room_closed');
  end if;
  if v_me.id is null or v_me.left_at is not null then
    perform private.raise_error('P0002', 'room_not_found');
  end if;
  return v_me;
end;
$$;

-- For the lobby actions, after room_lock_member.
create function private.room_require_lobby(p_room_id uuid, p_owner_seat smallint)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_room private.rooms%rowtype;
begin
  select * into v_room from private.rooms r where r.id = p_room_id;
  -- p_owner_seat: the caller's seat for owner-only actions, else null.
  if p_owner_seat is not null and v_room.owner_seat is distinct from p_owner_seat then
    perform private.raise_error('55000', 'not_room_owner');
  end if;
  if v_room.phase <> 'lobby' then
    perform private.raise_error('55000', 'room_not_in_lobby');
  end if;
end;
$$;

create function private.room_check_time_limit(p_seconds integer)
returns void
language plpgsql
immutable
security definer
set search_path = ''
as $$
begin
  if p_seconds is null or p_seconds not in (30, 60, 120) then
    perform private.raise_error('22023', 'invalid_time_limit');
  end if;
end;
$$;

-- ---------------------------------------------------------------------------
-- 8. public.create_room
-- ---------------------------------------------------------------------------
create function public.create_room(
  p_era_ids text[] default null,
  p_region_id text default null,
  p_kind text default null,
  p_round_time_limit_seconds integer default 60,
  p_leave_current boolean default false
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.room_lock_caller();
  v_f record;
  v_cur private.room_players%rowtype;
  v_now timestamptz;
  v_room_id uuid;
  v_player uuid;
begin
  select * into v_f from private.validate_free_filters(p_era_ids, p_region_id, p_kind);
  perform private.room_check_time_limit(p_round_time_limit_seconds);

  -- The old room is brought up to date BEFORE it can be reported: an expired
  -- one closes here and never causes in_other_room.
  select * into v_cur from private.room_players p where p.user_id = v_uid and p.left_at is null;
  if found then
    perform 1 from private.rooms r where r.id = v_cur.room_id for update;
    v_now := clock_timestamp();
    perform private.room_advance(v_cur.room_id, v_cur.id, v_now);
    select * into v_cur from private.room_players p where p.user_id = v_uid and p.left_at is null;
    if found and p_leave_current is not true then
      return (select jsonb_build_object('status', 'in_other_room', 'code', r.code, 'phase', r.phase)
              from private.rooms r where r.id = v_cur.room_id);
    end if;
  end if;
  v_now := clock_timestamp();

  if private.room_attempts_blocked_until(v_uid, 'create', v_now) is not null then
    perform private.raise_error('55000', 'room_create_limited');
  end if;
  perform private.room_attempt_add(v_uid, 'create', v_now);

  if v_cur.id is not null then
    perform private.room_remove_player(v_cur.id, 'moved', v_now);
  end if;

  for i in 1..20 loop
    begin
      insert into private.rooms (code, owner_seat, filter_era_ids, filter_region_id, filter_kind,
                                 round_time_limit_seconds, created_at, last_activity_at)
      values (private.room_new_code(), 1, v_f.era_ids, v_f.region_id, v_f.kind,
              p_round_time_limit_seconds, v_now, v_now)
      returning id into v_room_id;
      exit;
    exception when unique_violation then
      null; -- code in use: next one
    end;
  end loop;
  if v_room_id is null then
    perform private.raise_error('55000', 'room_unavailable');
  end if;

  v_player := private.room_enter(v_room_id, v_uid, v_now);
  return private.room_state_view(v_player, null, v_now);
end;
$$;

comment on function public.create_room(text[], text, text, integer, boolean) is
  'A13.1 RPC: opens a room with the caller as owner. In another live room: {status: in_other_room, code, phase} unless p_leave_current. At most 10 rooms per hour.';

-- ---------------------------------------------------------------------------
-- 9. public.join_room
-- ---------------------------------------------------------------------------
create function public.join_room(p_code text, p_leave_current boolean default false)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.room_lock_caller();
  v_code text := private.room_code_clean(p_code);
  v_now timestamptz := clock_timestamp();
  v_cur private.room_players%rowtype;
  v_me private.room_players%rowtype;
  v_room private.rooms%rowtype;
  v_target uuid;
  v_until timestamptz;
  v_player uuid;
begin
  select r.id into v_target from private.rooms r where r.code = v_code and r.closed_at is null;
  select * into v_cur from private.room_players p where p.user_id = v_uid and p.left_at is null;

  -- Blocked callers get the same answer for right and wrong codes. Coming back
  -- to the own room (page reload) is not an attempt.
  if v_cur.room_id is distinct from v_target or v_target is null then
    v_until := private.room_attempts_blocked_until(v_uid, 'code', v_now);
    if v_until is not null then
      return jsonb_build_object('status', 'too_many_attempts',
        'retry_after_seconds', ceil(extract(epoch from v_until - v_now))::integer);
    end if;
  end if;
  if v_target is null then
    perform private.room_attempt_add(v_uid, 'code', v_now);
    return jsonb_build_object('status', 'not_found');
  end if;

  -- Old and new room in id order: two people swapping rooms cannot deadlock.
  perform 1 from private.rooms r where r.id in (v_target, v_cur.room_id) order by r.id for update;
  v_now := clock_timestamp();
  select * into v_me from private.room_players p where p.room_id = v_target and p.user_id = v_uid;
  if v_cur.room_id is distinct from v_target then
    -- Brings the old room up to date first: an expired one closes here and
    -- never causes in_other_room.
    perform private.room_advance(v_cur.room_id, v_cur.id, v_now);
  end if;
  perform private.room_advance(v_target, case when v_me.left_at is null then v_me.id end, v_now);

  select * into v_room from private.rooms r where r.id = v_target;
  select * into v_me from private.room_players p where p.room_id = v_target and p.user_id = v_uid;
  if v_room.closed_at is not null then
    perform private.room_attempt_add(v_uid, 'code', v_now);
    return jsonb_build_object('status', 'not_found');
  end if;
  if v_me.id is not null and v_me.left_at is null then
    perform private.room_mark_seen(v_me.id, v_now);
    return private.room_state_view(v_me.id, null, v_now);
  end if;
  -- Removed from THIS room for good; other rooms are not affected.
  if v_me.left_reason = 'kicked' then
    return jsonb_build_object('status', 'kicked');
  end if;
  if v_room.phase <> 'lobby' then
    return jsonb_build_object('status', 'in_progress');
  end if;
  if (select count(*) from private.room_players p
      where p.room_id = v_target and p.left_at is null) >= v_room.max_players then
    return jsonb_build_object('status', 'full');
  end if;

  -- Last: nobody loses the old room for a room they cannot enter.
  select * into v_cur from private.room_players p where p.user_id = v_uid and p.left_at is null;
  if found then
    if p_leave_current is not true then
      return (select jsonb_build_object('status', 'in_other_room', 'code', r.code, 'phase', r.phase)
              from private.rooms r where r.id = v_cur.room_id);
    end if;
    perform private.room_remove_player(v_cur.id, 'moved', v_now);
  end if;

  v_player := private.room_enter(v_target, v_uid, v_now);
  perform private.room_advance(v_target, v_player, v_now); -- a room without an owner gets one
  return private.room_state_view(v_player, null, v_now);
end;
$$;

comment on function public.join_room(text, boolean) is
  'A13.1 RPC: enters a room by code (or returns the state to a player already in it). Refusals are answers, not errors: not_found, too_many_attempts, kicked, in_progress, full, in_other_room. 10 wrong codes per 10 minutes.';

-- ---------------------------------------------------------------------------
-- 10. public.get_room_state
-- ---------------------------------------------------------------------------
create function public.get_room_state(p_room_id uuid, p_known_version integer default null)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_uid();
  v_player uuid;
  v_now timestamptz := clock_timestamp();
  v_state jsonb;
begin
  select p.id into v_player from private.room_players p where p.room_id = p_room_id and p.user_id = v_uid;
  if not found then
    perform private.raise_error('P0002', 'room_not_found');
  end if;

  -- Fast path: no lock unless something is due. room_advance checks again
  -- after the lock. A player who is out can not move the room.
  if exists (select 1 from private.room_players p where p.id = v_player and p.left_at is null)
     and private.room_is_due(p_room_id, v_player, v_now) then
    perform 1 from private.rooms r where r.id = p_room_id for update;
    v_now := clock_timestamp();
    perform private.room_advance(p_room_id, v_player, v_now);
  end if;

  v_state := private.room_state_view(v_player, p_known_version, v_now);
  if v_state is null then
    perform private.raise_error('P0002', 'room_not_found');
  end if;
  perform private.room_mark_seen(v_player, v_now);
  return v_state;
end;
$$;

comment on function public.get_room_state(uuid, integer) is
  'A13.1 RPC: the only way to read a room. Same version -> small answer that still carries connected seats and server_now. Outside the lobby only the header and the players (A13.2 adds the rest).';

-- ---------------------------------------------------------------------------
-- 11. Lobby actions
-- ---------------------------------------------------------------------------
create function public.update_room_settings(
  p_room_id uuid,
  p_era_ids text[],
  p_region_id text,
  p_kind text,
  p_round_time_limit_seconds integer
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_me private.room_players%rowtype;
  v_now timestamptz;
  v_f record;
begin
  v_me := private.room_lock_member(p_room_id);
  v_now := clock_timestamp();
  perform private.room_require_lobby(p_room_id, v_me.seat);
  select * into v_f from private.validate_free_filters(p_era_ids, p_region_id, p_kind);
  perform private.room_check_time_limit(p_round_time_limit_seconds);

  update private.rooms r
  set filter_era_ids = v_f.era_ids, filter_region_id = v_f.region_id, filter_kind = v_f.kind,
      round_time_limit_seconds = p_round_time_limit_seconds,
      version = r.version + 1, last_activity_at = v_now
  where r.id = p_room_id;
  perform private.room_mark_seen(v_me.id, v_now);
  return private.room_state_view(v_me.id, null, v_now);
end;
$$;

comment on function public.update_room_settings(uuid, text[], text, text, integer) is
  'A13.1 RPC: the owner replaces all four settings, in the lobby. Ready marks stay.';

create function public.set_room_identity(
  p_room_id uuid,
  p_display_name text default null,
  p_avatar_id integer default null
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_me private.room_players%rowtype;
  v_now timestamptz;
  v_name text;
  v_code text;
begin
  v_me := private.room_lock_member(p_room_id);
  v_now := clock_timestamp();
  perform private.room_require_lobby(p_room_id, null);
  -- The table decides, not the token and not the copy in the room.
  if not exists (select 1 from auth.users u where u.id = v_me.user_id and u.is_anonymous) then
    perform private.raise_error('55000', 'not_guest');
  end if;
  if p_avatar_id is not null and (p_avatar_id < 1 or p_avatar_id > 12) then
    perform private.raise_error('22023', 'avatar_invalid');
  end if;
  v_name := v_me.display_name;
  if p_display_name is not null then
    v_name := private.nickname_clean(p_display_name);
    v_code := private.nickname_rule_problem(v_name);
    if v_code is not null then
      perform private.raise_error('22023', v_code);
    end if;
  end if;

  if v_name <> v_me.display_name or coalesce(p_avatar_id, v_me.avatar_id) <> v_me.avatar_id then
    begin
      update private.room_players p
      set display_name = v_name, name_key = private.nickname_key(v_name),
          avatar_id = coalesce(p_avatar_id, v_me.avatar_id)::smallint
      where p.id = v_me.id;
    exception when unique_violation then
      perform private.raise_error('55000', 'nickname_taken');
    end;
    update private.rooms r set version = r.version + 1, last_activity_at = v_now where r.id = p_room_id;
  end if;
  perform private.room_mark_seen(v_me.id, v_now);
  return private.room_state_view(v_me.id, null, v_now);
end;
$$;

comment on function public.set_room_identity(uuid, text, integer) is
  'A13.1 RPC: a guest chooses name and / or avatar for this room only, in the lobby (A11.0a name rules, unique in the room). The profile is not touched.';

create function public.set_room_ready(p_room_id uuid, p_ready boolean)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_me private.room_players%rowtype;
  v_now timestamptz;
begin
  v_me := private.room_lock_member(p_room_id);
  v_now := clock_timestamp();
  perform private.room_require_lobby(p_room_id, null);
  if p_ready is null then
    perform private.raise_error('22023', 'invalid_ready');
  end if;
  if p_ready <> v_me.ready then
    update private.room_players p set ready = p_ready where p.id = v_me.id;
    update private.rooms r set version = r.version + 1, last_activity_at = v_now where r.id = p_room_id;
  end if;
  perform private.room_mark_seen(v_me.id, v_now);
  return private.room_state_view(v_me.id, null, v_now);
end;
$$;

comment on function public.set_room_ready(uuid, boolean) is
  'A13.1 RPC: the caller''s ready mark (information only; starting does not need it).';

create function public.kick_room_player(p_room_id uuid, p_seat integer, p_join_no integer)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_me private.room_players%rowtype;
  v_now timestamptz;
  v_target private.room_players%rowtype;
begin
  v_me := private.room_lock_member(p_room_id);
  v_now := clock_timestamp();
  perform private.room_require_lobby(p_room_id, v_me.seat);
  -- join_no: the seat may have a new person since the owner looked.
  select * into v_target from private.room_players p
  where p.room_id = p_room_id and p.left_at is null and p.seat = p_seat and p.join_no = p_join_no;
  if not found then
    perform private.raise_error('P0002', 'player_not_found');
  end if;
  if v_target.id = v_me.id then
    perform private.raise_error('55000', 'cannot_kick_self');
  end if;
  perform private.room_remove_player(v_target.id, 'kicked', v_now);
  perform private.room_mark_seen(v_me.id, v_now);
  return private.room_state_view(v_me.id, null, v_now);
end;
$$;

comment on function public.kick_room_player(uuid, integer, integer) is
  'A13.1 RPC: the owner removes a player (seat + join_no) in the lobby. That person cannot return to THIS room.';

create function public.leave_room(p_room_id uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_uid();
  v_player uuid;
  v_now timestamptz;
begin
  select p.id into v_player from private.room_players p where p.room_id = p_room_id and p.user_id = v_uid;
  if not found then
    perform private.raise_error('P0002', 'room_not_found');
  end if;
  -- Already out (second click, closed room): the same answer, no lock.
  if exists (select 1 from private.room_players p where p.id = v_player and p.left_at is null) then
    perform 1 from private.rooms r where r.id = p_room_id for update;
    v_now := clock_timestamp();
    perform private.room_advance(p_room_id, v_player, v_now);
    perform private.room_remove_player(v_player, 'left', v_now);
  end if;
  return jsonb_build_object('status', 'left');
end;
$$;

comment on function public.leave_room(uuid) is
  'A13.1 RPC: the caller leaves; ownership passes on, the last player closes the room. Safe to repeat.';

-- ---------------------------------------------------------------------------
-- 12. Privileges (explicit, service_role included)
-- ---------------------------------------------------------------------------
revoke all on function private.room_connected_window() from public, anon, authenticated, service_role;
revoke all on function private.room_seen_interval() from public, anon, authenticated, service_role;
revoke all on function private.room_lobby_idle() from public, anon, authenticated, service_role;
revoke all on function private.room_max_age() from public, anon, authenticated, service_role;
revoke all on function private.room_owner_grace(text) from public, anon, authenticated, service_role;
revoke all on function private.room_attempt_window(text) from public, anon, authenticated, service_role;
revoke all on function private.room_attempt_limit() from public, anon, authenticated, service_role;
revoke all on function private.room_new_code() from public, anon, authenticated, service_role;
revoke all on function private.room_code_clean(text) from public, anon, authenticated, service_role;
revoke all on function private.room_attempts_blocked_until(uuid, text, timestamptz) from public, anon, authenticated, service_role;
revoke all on function private.room_attempt_add(uuid, text, timestamptz) from public, anon, authenticated, service_role;
revoke all on function private.room_expires_at(uuid) from public, anon, authenticated, service_role;
revoke all on function private.room_heir(uuid, uuid, uuid, timestamptz) from public, anon, authenticated, service_role;
revoke all on function private.room_new_owner(uuid, uuid, timestamptz) from public, anon, authenticated, service_role;
revoke all on function private.room_is_due(uuid, uuid, timestamptz) from public, anon, authenticated, service_role;
revoke all on function private.room_close(uuid, timestamptz) from public, anon, authenticated, service_role;
revoke all on function private.room_advance(uuid, uuid, timestamptz) from public, anon, authenticated, service_role;
revoke all on function private.room_mark_seen(uuid, timestamptz) from public, anon, authenticated, service_role;
revoke all on function private.room_state_view(uuid, integer, timestamptz) from public, anon, authenticated, service_role;
revoke all on function private.room_name_free(uuid, text) from public, anon, authenticated, service_role;
revoke all on function private.room_guest_name(uuid, text) from public, anon, authenticated, service_role;
revoke all on function private.room_enter(uuid, uuid, timestamptz) from public, anon, authenticated, service_role;
revoke all on function private.room_remove_player(uuid, text, timestamptz) from public, anon, authenticated, service_role;
revoke all on function private.room_lock_caller() from public, anon, authenticated, service_role;
revoke all on function private.room_lock_member(uuid) from public, anon, authenticated, service_role;
revoke all on function private.room_require_lobby(uuid, smallint) from public, anon, authenticated, service_role;
revoke all on function private.room_check_time_limit(integer) from public, anon, authenticated, service_role;

revoke all on function public.create_room(text[], text, text, integer, boolean) from public, anon, authenticated, service_role;
revoke all on function public.join_room(text, boolean) from public, anon, authenticated, service_role;
revoke all on function public.get_room_state(uuid, integer) from public, anon, authenticated, service_role;
revoke all on function public.update_room_settings(uuid, text[], text, text, integer) from public, anon, authenticated, service_role;
revoke all on function public.set_room_identity(uuid, text, integer) from public, anon, authenticated, service_role;
revoke all on function public.set_room_ready(uuid, boolean) from public, anon, authenticated, service_role;
revoke all on function public.kick_room_player(uuid, integer, integer) from public, anon, authenticated, service_role;
revoke all on function public.leave_room(uuid) from public, anon, authenticated, service_role;

grant execute on function public.create_room(text[], text, text, integer, boolean) to authenticated;
grant execute on function public.join_room(text, boolean) to authenticated;
grant execute on function public.get_room_state(uuid, integer) to authenticated;
grant execute on function public.update_room_settings(uuid, text[], text, text, integer) to authenticated;
grant execute on function public.set_room_identity(uuid, text, integer) to authenticated;
grant execute on function public.set_room_ready(uuid, boolean) to authenticated;
grant execute on function public.kick_room_player(uuid, integer, integer) to authenticated;
grant execute on function public.leave_room(uuid) to authenticated;
