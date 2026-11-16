-- A3.3 part 2: the two Daily Challenge RPCs.
--
--   start_daily_game()   starts today's game of auth.uid() or returns the one
--                        that already exists (one attempt per user per day)
--   get_daily_status()   read-only state for the Daily screen
--
-- The rounds themselves are played with start_round / submit_guess (A3.2);
-- private.pick_image hands out the images of the day's set in order (A3.3
-- part 1). Hints are disabled (reveal_hint -> hints_disabled), the round time
-- is 120 s with the usual 3 s grace, the location scale is the world scale
-- (D = 1500; a daily game has no region filter).
--
-- Both are SECURITY DEFINER, search_path = '', owned by postgres, return
-- jsonb, are not STRICT and executable by authenticated only (guests are
-- authenticated through anonymous sign-in). anon, PUBLIC and service_role are
-- revoked explicitly. The caller is always auth.uid().
--
-- Errors (message = fixed code, no detail/hint):
--   42501 not_authenticated
--   55000 not_enough_images   (start_daily_game: fewer than 5 published images
--                              and no set for the day yet)

-- ---------------------------------------------------------------------------
-- start_daily_game
-- ---------------------------------------------------------------------------
create function public.start_daily_game()
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_uid();
  v_date date;
  v_game public.games%rowtype;
  v_existing boolean;
begin
  -- Serializes concurrent calls of one player (and is the FK target of games).
  perform 1 from public.profiles p where p.user_id = v_uid for no key update;
  if not found then
    perform private.raise_error('42501', 'not_authenticated');
  end if;

  v_date := private.daily_date_at(now());

  select g.* into v_game
  from public.games g
  where g.user_id = v_uid and g.mode = 'daily' and g.daily_date = v_date;
  v_existing := found;

  if not v_existing then
    perform private.ensure_daily_challenge(v_date);

    insert into public.games (user_id, mode, daily_date, round_time_limit_seconds)
    values (v_uid, 'daily', v_date, private.daily_round_time_limit_seconds())
    returning * into v_game;
  end if;

  return jsonb_build_object(
    'game_id', v_game.id,
    'mode', 'daily',
    'status', v_game.status,
    'daily_date', v_game.daily_date,
    'round_count', private.game_round_count(),
    'round_time_limit_seconds', v_game.round_time_limit_seconds,
    'total_score', v_game.total_score,
    'rounds_played', (
      select count(*)
      from public.rounds r
      join public.guesses gs on gs.round_id = r.id
      where r.game_id = v_game.id
    ),
    'existing', v_existing
  );
end;
$$;

comment on function public.start_daily_game() is
  'A3.3 RPC: starts today''s (Istanbul date) Daily Challenge game of auth.uid() or returns the existing one; builds the day''s set on the first request.';

-- ---------------------------------------------------------------------------
-- get_daily_status
-- No image, answer, storage key or game id: only dates, state and the scores
-- of rounds the player has already guessed. Does not build the day's set.
-- ---------------------------------------------------------------------------
create function public.get_daily_status()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_uid();
  v_date date := private.daily_date_at(now());
  v_game public.games%rowtype;
  v_found boolean;
begin
  select g.* into v_game
  from public.games g
  where g.user_id = v_uid and g.mode = 'daily' and g.daily_date = v_date;
  v_found := found;

  return jsonb_build_object(
    'daily_date', v_date,
    'status', case
      when not v_found then 'not_started'
      when v_game.status = 'completed' then 'completed'
      else 'in_progress'
    end,
    'total_score', coalesce(v_game.total_score, 0),
    'round_count', private.game_round_count(),
    'rounds', coalesce((
      select jsonb_agg(
        jsonb_build_object(
          'round_number', r.round_number,
          'year_score', gs.year_score,
          'location_score', gs.location_score,
          'round_score', gs.round_score,
          'timed_out', gs.timed_out
        )
        order by r.round_number
      )
      from public.rounds r
      join public.guesses gs on gs.round_id = r.id
      where r.game_id = v_game.id
    ), '[]'::jsonb),
    'next_daily_starts_at', private.daily_next_start(v_date),
    'server_now', now()
  );
end;
$$;

comment on function public.get_daily_status() is
  'A3.3 RPC: today''s Daily Challenge state of auth.uid() (not_started / in_progress / completed) with the scores of guessed rounds. No image or answer data.';

-- ---------------------------------------------------------------------------
-- Privileges: authenticated only.
-- ---------------------------------------------------------------------------
revoke all on function public.start_daily_game() from public, anon, authenticated, service_role;
revoke all on function public.get_daily_status() from public, anon, authenticated, service_role;
grant execute on function public.start_daily_game() to authenticated;
grant execute on function public.get_daily_status() to authenticated;
