-- A13.2 part 2: the 4 game RPCs of a room (EXECUTE for authenticated only).
--   start_room, submit_room_guess, skip_room_result, reopen_room
-- The other phases are read with get_room_state (A13.1, unchanged).
--
-- Every call: lock the room and apply what is due (private.room_lock_member),
-- read the clock, apply again for that exact clock, then its own work. So the
-- phase that is read below is always the phase at v_now.

-- ---------------------------------------------------------------------------
-- 1. public.start_room
-- ---------------------------------------------------------------------------
create function public.start_room(p_room_id uuid)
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
  perform private.room_require_lobby(p_room_id, v_me.seat);
  if (select count(*) from private.room_players p
      where p.room_id = p_room_id and p.left_at is null
        and (p.id = v_me.id or p.last_seen_at > v_now - private.room_connected_window())) < 2 then
    perform private.raise_error('55000', 'not_enough_players');
  end if;
  -- No game is cut off by the 6 hour life of the room.
  if exists (select 1 from private.rooms r
             where r.id = p_room_id
               and r.created_at + private.room_max_age()
                   <= v_now + private.room_longest_game(r.round_time_limit_seconds)) then
    perform private.raise_error('55000', 'room_expiring');
  end if;
  perform private.room_start_game(p_room_id, v_now);
  perform private.room_mark_seen(v_me.id, v_now);
  return private.room_state_view(v_me.id, null, v_now);
end;
$$;

comment on function public.start_room(uuid) is
  'A13.2 RPC: the owner starts a game (at least 2 connected players). Chooses 5 photos and starts the 3 s countdown; no photo is in the answer.';

-- ---------------------------------------------------------------------------
-- 2. public.submit_room_guess
-- ---------------------------------------------------------------------------
create function public.submit_room_guess(
  p_room_id uuid,
  p_round integer,
  p_year integer,
  p_lat double precision,
  p_lng double precision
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
  v_round private.room_rounds%rowtype;
begin
  v_me := private.room_lock_member(p_room_id);
  v_now := clock_timestamp();
  perform private.room_advance(p_room_id, v_me.id, v_now);

  -- Open at v_now, so v_now is before the deadline + tolerance.
  select rr.* into v_round
  from private.rooms r
  join private.room_games g on g.room_id = r.id and g.game_no = r.game_no
  join private.room_game_players gp on gp.game_id = g.id and gp.player_id = v_me.id and gp.left_at is null
  join private.room_rounds rr on rr.game_id = g.id
  where r.id = p_room_id and r.phase = 'playing'
    and rr.round_number = p_round and rr.started_at is not null and rr.closed_at is null;
  if not found then
    perform private.raise_error('55000', 'round_closed');
  end if;
  if exists (select 1 from private.room_guesses gu where gu.round_id = v_round.id and gu.player_id = v_me.id) then
    perform private.raise_error('55000', 'round_already_guessed');
  end if;

  -- Empty = the client's "time is up", accepted only when it is.
  if p_year is null and p_lat is null and p_lng is null then
    if v_now < v_round.deadline_at then
      perform private.raise_error('22023', 'guess_incomplete');
    end if;
  elsif p_year is null or p_lat is null or p_lng is null then
    perform private.raise_error('22023', 'guess_incomplete');
  else
    if not (p_year between -9999 and 2100) then
      perform private.raise_error('22023', 'invalid_year');
    end if;
    -- NaN and +-Infinity fail these range checks as well.
    if not (p_lat between -90 and 90) then
      perform private.raise_error('22023', 'invalid_latitude');
    end if;
    if not (p_lng between -180 and 180) then
      perform private.raise_error('22023', 'invalid_longitude');
    end if;
  end if;

  insert into private.room_guesses (round_id, player_id, guessed_year, guessed_lat, guessed_lng, submitted_at, timed_out)
  values (v_round.id, v_me.id, p_year, p_lat, p_lng, v_now, p_year is null);
  update private.rooms r set version = r.version + 1, last_activity_at = v_now where r.id = p_room_id;
  -- The last guess closes the round here; the caller learns it from the state.
  perform private.room_advance(p_room_id, v_me.id, v_now);
  perform private.room_mark_seen(v_me.id, v_now);
  return jsonb_build_object('accepted', true);
end;
$$;

comment on function public.submit_room_guess(uuid, integer, integer, double precision, double precision) is
  'A13.2 RPC: one guess per player and round, until 2 s after the deadline. Always answers only {accepted: true}, also for the guess that closes the round.';

-- ---------------------------------------------------------------------------
-- 3. public.skip_room_result
-- ---------------------------------------------------------------------------
create function public.skip_room_result(p_room_id uuid, p_round integer)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_me private.room_players%rowtype;
  v_now timestamptz;
  v_room private.rooms%rowtype;
  v_closed_at timestamptz;
begin
  v_me := private.room_lock_member(p_room_id);
  v_now := clock_timestamp();
  perform private.room_advance(p_room_id, v_me.id, v_now);
  select * into v_room from private.rooms r where r.id = p_room_id;
  if v_room.owner_seat is distinct from v_me.seat then
    perform private.raise_error('55000', 'not_room_owner');
  end if;

  -- p_round names the result the owner looked at: a second click or a late
  -- one changes nothing.
  if v_room.phase = 'result' then
    select rr.closed_at into v_closed_at
    from private.room_games g
    join private.room_rounds rr on rr.game_id = g.id
    where g.room_id = p_room_id and g.game_no = v_room.game_no and rr.round_number = p_round
      and rr.closed_at is not null
      and not exists (select 1 from private.room_rounds nx
                      where nx.game_id = g.id and nx.round_number > rr.round_number and nx.closed_at is not null);
    if v_closed_at is not null then
      if v_now < v_closed_at + private.room_skip_after() then
        perform private.raise_error('55000', 'too_early');
      end if;
      perform private.room_step(p_room_id, v_now);
    end if;
  end if;
  perform private.room_mark_seen(v_me.id, v_now);
  return private.room_state_view(v_me.id, null, v_now);
end;
$$;

comment on function public.skip_room_result(uuid, integer) is
  'A13.2 RPC: the owner ends the result screen of round p_round, 5 s after it opened at the earliest. A stale round number changes nothing.';

-- ---------------------------------------------------------------------------
-- 4. public.reopen_room
-- ---------------------------------------------------------------------------
create function public.reopen_room(p_room_id uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_me private.room_players%rowtype;
  v_now timestamptz;
  v_room private.rooms%rowtype;
begin
  v_me := private.room_lock_member(p_room_id);
  v_now := clock_timestamp();
  perform private.room_advance(p_room_id, v_me.id, v_now);
  select * into v_room from private.rooms r where r.id = p_room_id;
  if v_room.owner_seat is distinct from v_me.seat then
    perform private.raise_error('55000', 'not_room_owner');
  end if;
  if v_room.phase = 'finished' then
    update private.rooms r
    set phase = 'lobby', phase_ends_at = null, version = r.version + 1, last_activity_at = v_now
    where r.id = p_room_id;
    update private.room_players p set ready = false where p.room_id = p_room_id and p.left_at is null and p.ready;
  elsif v_room.phase in ('countdown', 'playing', 'result') then
    perform private.raise_error('55000', 'game_not_finished');
  end if;
  perform private.room_mark_seen(v_me.id, v_now);
  return private.room_state_view(v_me.id, null, v_now);
end;
$$;

comment on function public.reopen_room(uuid) is
  'A13.2 RPC: play again: the owner takes the room from the final screen back to the lobby (same people, same settings). Safe to repeat.';

-- ---------------------------------------------------------------------------
-- 5. Privileges (explicit, service_role included)
-- ---------------------------------------------------------------------------
revoke all on function public.start_room(uuid) from public, anon, authenticated, service_role;
revoke all on function public.submit_room_guess(uuid, integer, integer, double precision, double precision) from public, anon, authenticated, service_role;
revoke all on function public.skip_room_result(uuid, integer) from public, anon, authenticated, service_role;
revoke all on function public.reopen_room(uuid) from public, anon, authenticated, service_role;

grant execute on function public.start_room(uuid) to authenticated;
grant execute on function public.submit_room_guess(uuid, integer, integer, double precision, double precision) to authenticated;
grant execute on function public.skip_room_result(uuid, integer) to authenticated;
grant execute on function public.reopen_room(uuid) to authenticated;
