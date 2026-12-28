-- A13.2 part 1: the game of a room (tables, phase engine, answers).
-- Plan: docs/design/a13_plan.md; contracts: CLAUDE.md "Oda modu, sunucu (A13.2)".
--
--   lobby -> countdown (3 s) -> playing -> result (10 s) -> ... -> finished -> lobby
--
-- Rules
--   * There is no timer. Every request applies what is due, in order and with
--     the WRITTEN times, not with the time somebody asked. One request may
--     apply many steps.
--   * A caller's own "seen" stamp is written after the steps, so who asks and
--     how often does not change the result.
--   * While a round is open no answer and no score exists in any response or
--     in any column: scores are written when the round closes.
--   * A photo is readable only from a started round, answers and scores only
--     from a closed one, stories only from a finished game. The views check the
--     round itself and do not trust the phase alone.
--   * Lock order: profile -> room(s) -> player rows (by id) -> guesses; the
--     daily set lock is the last one (its other holders never take a room).

do $$
begin
  if to_regprocedure('private.room_advance(uuid, uuid, timestamptz)') is null
     or to_regprocedure('private.try_ensure_daily_challenge(date)') is null then
    raise exception 'A13.2 needs the A3.3 and A13.1 migrations first';
  end if;
end;
$$;

-- ---------------------------------------------------------------------------
-- 1. Who takes part in a game
-- ---------------------------------------------------------------------------
-- room_players belongs to the room (and is reset when somebody returns); this
-- is the list of one game. A deleted account leaves a nameless row
-- (player_id null): the game goes on, the row is never shown.
create table private.room_game_players (
  game_id uuid not null references private.room_games (id) on delete cascade,
  seat smallint not null,
  player_id uuid references private.room_players (id) on delete set null,
  left_at timestamptz,
  constraint room_game_players_pkey primary key (game_id, seat),
  constraint room_game_players_player_key unique (game_id, player_id),
  constraint room_game_players_seat_range check (seat between 1 and 10)
);

create index room_game_players_player_idx on private.room_game_players (player_id);

comment on table private.room_game_players is
  'A13.2: the players of one room game. left_at: left during the game (kept in the ranking). Left during the countdown = no row. player_id null = deleted account.';

alter table private.room_game_players enable row level security;
revoke all on table private.room_game_players from public, anon, authenticated, service_role;

-- A guess of a photo whose answer row is gone (manual SQL only) scores 0
-- without a distance; the room must never get stuck on it.
alter table private.room_guesses
  drop constraint room_guesses_distance_with_score,
  add constraint room_guesses_distance_with_score
    check (distance_km is null or (round_score is not null and guessed_lat is not null));

-- ---------------------------------------------------------------------------
-- 2. Constants (the only place of each number)
-- ---------------------------------------------------------------------------
create function private.room_countdown() returns interval
language sql immutable parallel safe security definer set search_path = ''
as $$ select interval '3 seconds' $$;

-- Extra time for everybody to load the photo; part of the deadline.
create function private.room_load_time() returns interval
language sql immutable parallel safe security definer set search_path = ''
as $$ select interval '3 seconds' $$;

create function private.room_guess_grace() returns interval
language sql immutable parallel safe security definer set search_path = ''
as $$ select interval '2 seconds' $$;

create function private.room_result_time() returns interval
language sql immutable parallel safe security definer set search_path = ''
as $$ select interval '10 seconds' $$;

create function private.room_skip_after() returns interval
language sql immutable parallel safe security definer set search_path = ''
as $$ select interval '5 seconds' $$;

create function private.room_finished_time() returns interval
language sql immutable parallel safe security definer set search_path = ''
as $$ select interval '15 minutes' $$;

-- The longest a game can take: every round runs its full time.
create function private.room_longest_game(p_limit_seconds integer) returns interval
language sql immutable parallel safe security definer set search_path = ''
as $$
  select private.room_countdown()
       + private.game_round_count() * (private.room_load_time() + make_interval(secs => p_limit_seconds)
                                       + private.room_guess_grace() + private.room_result_time())
$$;

-- ---------------------------------------------------------------------------
-- 3. What is due next
-- ---------------------------------------------------------------------------
create or replace function private.room_expires_at(p_room_id uuid)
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
    end,
    -- The final screen has a fixed length; an open page does not extend it.
    case when r.phase = 'finished' then r.phase_ends_at end)
  from private.rooms r
  where r.id = p_room_id and r.closed_at is null
$$;

-- When the open round may close before its time; null = it runs to the end.
-- It closes early when somebody present has guessed and nobody is waited for.
-- Not waited for: a player who left, and one who let the previous round pass
-- AND has not been seen for 25 s. The time is the moment the last of these
-- became true; a player who comes back moves it into the future again.
create function private.room_early_close_at(p_room_id uuid)
returns timestamptz
language sql
stable
security definer
set search_path = ''
as $$
  with cur as (
    select rr.id, rr.game_id, rr.round_number, rr.started_at
    from private.rooms r
    join private.room_games g on g.room_id = r.id and g.game_no = r.game_no
    join private.room_rounds rr on rr.game_id = g.id
    where r.id = p_room_id and r.phase = 'playing'
      and rr.started_at is not null and rr.closed_at is null
  )
  select case
    when count(gu.submitted_at) > 0
         and bool_and(gu.submitted_at is not null or coalesce(prev.timed_out, false))
    then greatest(
      cur.started_at,
      max(gu.submitted_at),
      max(p.last_seen_at + private.room_connected_window()) filter (where gu.submitted_at is null),
      (select max(gone.left_at) from private.room_game_players gone where gone.game_id = cur.game_id))
  end
  from cur
  join private.room_game_players gp on gp.game_id = cur.game_id and gp.left_at is null
  join private.room_players p on p.id = gp.player_id
  left join private.room_guesses gu on gu.round_id = cur.id and gu.player_id = p.id
  left join private.room_rounds pr on pr.game_id = cur.game_id and pr.round_number = cur.round_number - 1
  left join private.room_guesses prev on prev.round_id = pr.id and prev.player_id = p.id
  group by cur.id, cur.game_id, cur.started_at
$$;

-- Written time of the next step of the running game; null = none.
create function private.room_next_step_at(p_room_id uuid)
returns timestamptz
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when r.phase in ('countdown', 'result') then r.phase_ends_at
    when r.phase = 'playing' then least(r.phase_ends_at, private.room_early_close_at(r.id))
  end
  from private.rooms r
  where r.id = p_room_id and r.closed_at is null
$$;

-- A deleted account's place in the current game that nobody has noticed yet.
create function private.room_has_orphan(p_room_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from private.rooms r
    join private.room_games g on g.room_id = r.id and g.game_no = r.game_no
    join private.room_game_players gp on gp.game_id = g.id
    where r.id = p_room_id and r.closed_at is null and r.phase <> 'lobby'
      and gp.player_id is null and gp.left_at is null)
$$;

create or replace function private.room_is_due(p_room_id uuid, p_caller uuid, p_now timestamptz)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(private.room_expires_at(p_room_id) <= p_now, false)
      or coalesce(private.room_next_step_at(p_room_id) <= p_now, false)
      or private.room_has_orphan(p_room_id)
      or private.room_new_owner(p_room_id, p_caller, p_now) is not null
$$;

-- ---------------------------------------------------------------------------
-- 4. The steps (caller holds the room lock; p_at is the written time)
-- ---------------------------------------------------------------------------
create function private.room_open_round(p_room_id uuid, p_game_id uuid, p_number integer, p_at timestamptz)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_deadline timestamptz;
begin
  select p_at + private.room_load_time() + make_interval(secs => r.round_time_limit_seconds) into v_deadline
  from private.rooms r where r.id = p_room_id;
  update private.room_rounds rr
  set started_at = p_at, deadline_at = v_deadline
  where rr.game_id = p_game_id and rr.round_number = p_number;
  update private.rooms r
  set phase = 'playing', phase_ends_at = v_deadline + private.room_guess_grace(), version = r.version + 1
  where r.id = p_room_id;
end;
$$;

-- The ONLY place that scores a room guess.
create function private.room_close_round(p_room_id uuid, p_game_id uuid, p_at timestamptz)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_round private.room_rounds%rowtype;
  v_answer public.image_answers%rowtype;
  v_scale double precision;
  v_guess record;
  v_score record;
begin
  -- Players before guesses: deleting an account goes the same way.
  perform 1 from private.room_players p where p.room_id = p_room_id order by p.id for key share;

  select * into v_round from private.room_rounds rr
  where rr.game_id = p_game_id and rr.started_at is not null and rr.closed_at is null;

  -- Who is still here and sent nothing: an empty guess. A player who left
  -- without a guess gets no row.
  insert into private.room_guesses (round_id, player_id, submitted_at, timed_out)
  select v_round.id, gp.player_id, p_at, true
  from private.room_game_players gp
  where gp.game_id = p_game_id and gp.left_at is null and gp.player_id is not null
  on conflict (round_id, player_id) do nothing;

  select a.* into v_answer from public.image_answers a where a.image_id = v_round.image_id;
  select coalesce(rg.scoring_scale_km, private.world_scoring_scale_km()) into v_scale
  from private.rooms r left join public.regions rg on rg.id = r.filter_region_id
  where r.id = p_room_id;

  update private.room_guesses gu
  set year_score = 0, location_score = 0, round_score = 0
  where gu.round_id = v_round.id;
  if v_answer.image_id is not null then
    for v_guess in
      select gu.* from private.room_guesses gu where gu.round_id = v_round.id and not gu.timed_out
    loop
      select * into v_score from private.score_round_with_scale(
        v_answer.year_min, v_answer.year_max, v_answer.lat, v_answer.lng, v_answer.acceptance_radius_km,
        v_guess.guessed_year, v_guess.guessed_lat, v_guess.guessed_lng, 0, v_scale);
      update private.room_guesses gu
      set year_score = v_score.year_score, location_score = v_score.location_score,
          round_score = v_score.total_score, distance_km = v_score.distance_km
      where gu.round_id = v_round.id and gu.player_id = v_guess.player_id;
    end loop;
  end if;

  update private.room_rounds rr set closed_at = p_at where rr.id = v_round.id;
  update private.rooms r
  set phase = 'result', phase_ends_at = p_at + private.room_result_time(), version = r.version + 1
  where r.id = p_room_id;
end;
$$;

-- One step of the running game, at p_at.
create function private.room_step(p_room_id uuid, p_at timestamptz)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_room private.rooms%rowtype;
  v_game_id uuid;
  v_done integer;
begin
  select * into v_room from private.rooms r where r.id = p_room_id;
  select g.id into v_game_id from private.room_games g where g.room_id = p_room_id and g.game_no = v_room.game_no;

  if v_room.phase = 'playing' then
    perform private.room_close_round(p_room_id, v_game_id, p_at);
    return;
  end if;
  select count(*) into v_done from private.room_rounds rr where rr.game_id = v_game_id and rr.closed_at is not null;
  if v_done < private.game_round_count() then
    perform private.room_open_round(p_room_id, v_game_id, v_done + 1, p_at);
  else
    update private.room_games g set finished_at = p_at where g.id = v_game_id;
    update private.rooms r
    set phase = 'finished', phase_ends_at = p_at + private.room_finished_time(), version = r.version + 1
    where r.id = p_room_id;
  end if;
end;
$$;

-- Applies everything that is due up to p_now (read after the room lock). The
-- end of the room is compared first, with the stored stamps: a returning
-- player never revives an expired room. Ownership comes last, at p_now.
create or replace function private.room_advance(p_room_id uuid, p_caller uuid, p_now timestamptz)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_expires timestamptz;
  v_next timestamptz;
  v_owner smallint;
begin
  if private.room_has_orphan(p_room_id) then
    update private.room_game_players gp
    set left_at = p_now
    from private.rooms r
    join private.room_games g on g.room_id = r.id and g.game_no = r.game_no
    where r.id = p_room_id and gp.game_id = g.id and gp.player_id is null and gp.left_at is null;
    update private.rooms r set version = r.version + 1 where r.id = p_room_id;
  end if;

  -- A whole game is 12 steps; the bound only protects against a broken row.
  for i in 1..20 loop
    v_expires := private.room_expires_at(p_room_id);
    v_next := private.room_next_step_at(p_room_id);
    if v_expires <= p_now and (v_next is null or v_expires <= v_next) then
      perform private.room_close(p_room_id, v_expires);
      return;
    end if;
    exit when v_next is null or v_next > p_now;
    perform private.room_step(p_room_id, v_next);
  end loop;

  v_owner := private.room_new_owner(p_room_id, p_caller, p_now);
  if v_owner is not null then
    update private.rooms r set owner_seat = v_owner, version = r.version + 1 where r.id = p_room_id;
  end if;
end;
$$;

-- As in A13.1, plus the game: leaving during the countdown = never took part;
-- leaving later = stays in the ranking and is not waited for any more, which
-- may close the open round right now.
create or replace function private.room_remove_player(p_player_id uuid, p_reason text, p_now timestamptz)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_player private.room_players%rowtype;
  v_room private.rooms%rowtype;
  v_game_id uuid;
begin
  update private.room_players p
  set left_at = p_now, left_reason = p_reason, ready = false
  where p.id = p_player_id and p.left_at is null
  returning p.* into v_player;
  if not found then
    return;
  end if;

  select * into v_room from private.rooms r where r.id = v_player.room_id;
  select g.id into v_game_id from private.room_games g where g.room_id = v_room.id and g.game_no = v_room.game_no;
  if v_room.phase = 'countdown' then
    delete from private.room_game_players gp where gp.game_id = v_game_id and gp.player_id = v_player.id;
  elsif v_room.phase in ('playing', 'result') then
    update private.room_game_players gp set left_at = p_now
    where gp.game_id = v_game_id and gp.player_id = v_player.id;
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

  if v_room.phase = 'playing' then
    perform private.room_advance(v_player.room_id, null, p_now);
  end if;
end;
$$;

-- ---------------------------------------------------------------------------
-- 5. Starting a game (party now, duel later: no owner or lobby rule here)
-- ---------------------------------------------------------------------------
-- 5 photos for the room's filter, never today's daily set. First those not
-- used in this room yet, then those the fewest of these people have seen.
create function private.room_pick_images(p_room_id uuid, p_now timestamptz)
returns uuid[]
language sql
volatile
security definer
set search_path = ''
as $$
  with people as (
    select p.user_id from private.room_players p where p.room_id = p_room_id and p.left_at is null
  ),
  seen as (
    select s.image_id, count(distinct s.user_id) as n
    from (
      select ro.image_id, ga.user_id
      from public.games ga join public.rounds ro on ro.game_id = ga.id
      where ga.user_id in (select user_id from people)
      union all
      select rr.image_id, p.user_id
      from private.room_players p
      join private.room_game_players gp on gp.player_id = p.id
      join private.room_rounds rr on rr.game_id = gp.game_id
      where p.user_id in (select user_id from people)
        and rr.started_at is not null and (gp.left_at is null or rr.started_at < gp.left_at)
    ) s
    group by s.image_id
  ),
  picked as (
    select f.image_id
    from private.rooms r
    cross join lateral private.free_filter_images(r.filter_era_ids, r.filter_region_id, r.filter_kind) as f(image_id)
    left join seen on seen.image_id = f.image_id
    where r.id = p_room_id
      -- free_filter_images knows the day the transaction began; this is the
      -- day of the clock, for a call that waited over midnight.
      and not exists (select 1 from public.daily_challenge_images d
                      where d.image_id = f.image_id and d.challenge_date = private.daily_date_at(p_now))
    order by exists (select 1 from private.room_games g join private.room_rounds rr on rr.game_id = g.id
                     where g.room_id = r.id and rr.image_id = f.image_id),
             coalesce(seen.n, 0),
             random()
    limit private.game_round_count()
  )
  select array_agg(picked.image_id order by random()) from picked
$$;

create function private.room_start_game(p_room_id uuid, p_now timestamptz)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_images uuid[];
  v_game_id uuid;
begin
  -- Fixes today's set first, so a photo of this game cannot enter it later.
  perform private.try_ensure_daily_challenge(private.daily_date_at(p_now));
  v_images := private.room_pick_images(p_room_id, p_now);
  if coalesce(cardinality(v_images), 0) < private.game_round_count() then
    perform private.raise_error('55000', 'not_enough_images');
  end if;

  update private.rooms r
  set game_no = r.game_no + 1, phase = 'countdown', phase_ends_at = p_now + private.room_countdown(),
      version = r.version + 1, last_activity_at = p_now
  where r.id = p_room_id;
  insert into private.room_games (room_id, game_no, started_at)
  select r.id, r.game_no, p_now from private.rooms r where r.id = p_room_id
  returning id into v_game_id;
  insert into private.room_game_players (game_id, seat, player_id)
  select v_game_id, p.seat, p.id from private.room_players p where p.room_id = p_room_id and p.left_at is null;
  insert into private.room_rounds (game_id, round_number, image_id)
  select v_game_id, u.n, u.image_id from unnest(v_images) with ordinality as u(image_id, n);
end;
$$;

-- ---------------------------------------------------------------------------
-- 6. The game part of the answer
-- ---------------------------------------------------------------------------
-- From the photo to the guess, at most to the deadline; no guess = full time.
create function private.room_time_used(
  p_started timestamptz, p_deadline timestamptz, p_submitted timestamptz, p_timed_out boolean)
returns interval
language sql
immutable
security definer
set search_path = ''
as $$
  select case when p_submitted is null or p_timed_out then p_deadline - p_started
         else least(p_submitted, p_deadline) - p_started end
$$;

-- Gate: the round has started.
create function private.room_round_image(p_round_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object('storage_key', i.storage_key, 'kind', i.kind, 'width', i.width, 'height', i.height)
  from private.room_rounds rr
  join public.images i on i.id = rr.image_id
  where rr.id = p_round_id and rr.started_at is not null
$$;

-- Gate: the round is closed. Answer, everybody's guess and score.
create function private.room_round_result(p_round_id uuid, p_with_time boolean)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with res as (
    select gp.seat, gu.*, a.year_min, a.year_max, rr.started_at, rr.deadline_at
    from private.room_rounds rr
    join private.room_game_players gp on gp.game_id = rr.game_id
    join private.room_guesses gu on gu.round_id = rr.id and gu.player_id = gp.player_id
    left join public.image_answers a on a.image_id = rr.image_id
    where rr.id = p_round_id and rr.closed_at is not null
  )
  select jsonb_build_object(
    'answer', private.answer_view(rr.image_id),
    'results', (
      select coalesce(jsonb_agg(
        jsonb_build_object(
          'seat', res.seat,
          'guess', case when not res.timed_out then
            jsonb_build_object('year', res.guessed_year, 'lat', res.guessed_lat, 'lng', res.guessed_lng) end,
          'timed_out', res.timed_out,
          'year_score', res.year_score,
          'location_score', res.location_score,
          'round_score', res.round_score,
          'year_error', case when not res.timed_out then
            greatest(res.year_min - res.guessed_year, res.guessed_year - res.year_max, 0) end,
          'distance_km', res.distance_km)
        || case when p_with_time then jsonb_build_object('time_ms', floor(extract(epoch from
             private.room_time_used(res.started_at, res.deadline_at, res.submitted_at, res.timed_out)) * 1000)::bigint)
           else '{}'::jsonb end
        order by res.seat), '[]'::jsonb)
      from res),
    'closest_seats', (
      select coalesce(jsonb_agg(res.seat order by res.seat), '[]'::jsonb)
      from res where res.distance_km = (select min(x.distance_km) from res x)))
  from private.room_rounds rr
  where rr.id = p_round_id and rr.closed_at is not null
$$;

-- Ranking after the first p_through rounds (closed ones only): points, then
-- the shorter total time; still equal = same place.
create function private.room_standings(p_game_id uuid, p_through integer)
returns table (seat smallint, total_score integer, time_used interval, place integer)
language sql
stable
security definer
set search_path = ''
as $$
  select t.seat, t.total_score, t.time_used,
         (rank() over (order by t.total_score desc, t.time_used))::integer
  from (
    select gp.seat,
           coalesce(sum(gu.round_score), 0)::integer as total_score,
           sum(private.room_time_used(rr.started_at, rr.deadline_at, gu.submitted_at, gu.timed_out)) as time_used
    from private.room_game_players gp
    join private.room_rounds rr on rr.game_id = gp.game_id
    left join private.room_guesses gu on gu.round_id = rr.id and gu.player_id = gp.player_id
    where gp.game_id = p_game_id and gp.player_id is not null
      and rr.closed_at is not null and rr.round_number <= p_through
    group by gp.seat
  ) t
$$;

-- Gate: the game is finished.
create function private.room_round_story(p_round_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object('story_tr', a.story_tr, 'story_en', a.story_en, 'story_source_url', a.story_source_url)
  from private.room_rounds rr
  join private.room_games g on g.id = rr.game_id
  join public.image_answers a on a.image_id = rr.image_id
  where rr.id = p_round_id and rr.closed_at is not null and g.finished_at is not null
    and a.story_tr is not null
$$;

-- The "game" part for one phase; null = no game to show (lobby).
create function private.room_game_view(p_player_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
      'game_no', g.game_no,
      'round_count', private.game_round_count(),
      'players', (
        select coalesce(jsonb_agg(jsonb_build_object(
                 'seat', gp.seat,
                 'display_name', p.display_name,
                 'avatar_id', p.avatar_id,
                 'is_guest', p.is_guest,
                 'left', gp.left_at is not null) order by gp.seat), '[]'::jsonb)
        from private.room_game_players gp
        join private.room_players p on p.id = gp.player_id
        where gp.game_id = g.id))
    || case r.phase
      when 'countdown' then jsonb_build_object('starts_at', r.phase_ends_at)
      when 'playing' then (
        select jsonb_build_object(
          'round_number', rr.round_number,
          'image', private.room_round_image(rr.id),
          'started_at', rr.started_at,
          'deadline_at', rr.deadline_at,
          'submitted_seats', (
            select coalesce(jsonb_agg(gp.seat order by gp.seat), '[]'::jsonb)
            from private.room_guesses gu
            join private.room_game_players gp on gp.game_id = g.id and gp.player_id = gu.player_id
            where gu.round_id = rr.id),
          'my_guess', (
            select jsonb_build_object('year', gu.guessed_year, 'lat', gu.guessed_lat, 'lng', gu.guessed_lng)
            from private.room_guesses gu where gu.round_id = rr.id and gu.player_id = me.id),
          'standings', (
            select coalesce(jsonb_agg(jsonb_build_object('seat', s.seat, 'total_score', s.total_score, 'rank', s.place)
                                      order by s.place, s.seat), '[]'::jsonb)
            from private.room_standings(g.id, rr.round_number - 1) s))
        from private.room_rounds rr
        where rr.game_id = g.id and rr.started_at is not null and rr.closed_at is null)
      when 'result' then (
        select jsonb_build_object(
          'round_number', rr.round_number,
          'image', private.room_round_image(rr.id),
          'skip_from', rr.closed_at + private.room_skip_after(),
          'ends_at', r.phase_ends_at,
          'standings', (
            select coalesce(jsonb_agg(jsonb_build_object('seat', s.seat, 'total_score', s.total_score, 'rank', s.place,
                                                         'previous_rank', b.place)
                                      order by s.place, s.seat), '[]'::jsonb)
            from private.room_standings(g.id, rr.round_number) s
            left join private.room_standings(g.id, rr.round_number - 1) b on b.seat = s.seat))
          || private.room_round_result(rr.id, false)
        from private.room_rounds rr
        where rr.game_id = g.id and rr.closed_at is not null
        order by rr.round_number desc
        limit 1)
      when 'finished' then jsonb_build_object(
        'ends_at', r.phase_ends_at,
        'rounds', (
          select coalesce(jsonb_agg(
            jsonb_build_object(
              'round_number', rr.round_number,
              'image', private.room_round_image(rr.id),
              'story', private.room_round_story(rr.id))
            || private.room_round_result(rr.id, true)
            order by rr.round_number), '[]'::jsonb)
          from private.room_rounds rr where rr.game_id = g.id and rr.closed_at is not null),
        'standings', (
          select coalesce(jsonb_agg(jsonb_build_object('seat', s.seat, 'total_score', s.total_score, 'rank', s.place,
                                                       'time_ms', floor(extract(epoch from s.time_used) * 1000)::bigint)
                                    order by s.place, s.seat), '[]'::jsonb)
          from private.room_standings(g.id, private.game_round_count()) s))
    end
  from private.room_players me
  join private.rooms r on r.id = me.room_id
  join private.room_games g on g.room_id = r.id and g.game_no = r.game_no
  where me.id = p_player_id
    and r.phase in ('countdown', 'playing', 'result', 'finished')
$$;

-- A13.1's answer, plus "game" while there is one. Same version = small answer.
create or replace function private.room_state_view(p_player_id uuid, p_known_version integer, p_now timestamptz)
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
           || coalesce((select jsonb_build_object('game', v.game)
                        from (select private.room_game_view(me.id) as game) v
                        where v.game is not null), '{}'::jsonb)
         end
  end
  from private.room_players me
  join private.rooms r on r.id = me.room_id
  where me.id = p_player_id
$$;

-- ---------------------------------------------------------------------------
-- 7. Privileges (explicit, service_role included)
-- ---------------------------------------------------------------------------
revoke all on function private.room_countdown() from public, anon, authenticated, service_role;
revoke all on function private.room_load_time() from public, anon, authenticated, service_role;
revoke all on function private.room_guess_grace() from public, anon, authenticated, service_role;
revoke all on function private.room_result_time() from public, anon, authenticated, service_role;
revoke all on function private.room_skip_after() from public, anon, authenticated, service_role;
revoke all on function private.room_finished_time() from public, anon, authenticated, service_role;
revoke all on function private.room_longest_game(integer) from public, anon, authenticated, service_role;
revoke all on function private.room_early_close_at(uuid) from public, anon, authenticated, service_role;
revoke all on function private.room_next_step_at(uuid) from public, anon, authenticated, service_role;
revoke all on function private.room_has_orphan(uuid) from public, anon, authenticated, service_role;
revoke all on function private.room_open_round(uuid, uuid, integer, timestamptz) from public, anon, authenticated, service_role;
revoke all on function private.room_close_round(uuid, uuid, timestamptz) from public, anon, authenticated, service_role;
revoke all on function private.room_step(uuid, timestamptz) from public, anon, authenticated, service_role;
revoke all on function private.room_pick_images(uuid, timestamptz) from public, anon, authenticated, service_role;
revoke all on function private.room_start_game(uuid, timestamptz) from public, anon, authenticated, service_role;
revoke all on function private.room_time_used(timestamptz, timestamptz, timestamptz, boolean) from public, anon, authenticated, service_role;
revoke all on function private.room_round_image(uuid) from public, anon, authenticated, service_role;
revoke all on function private.room_round_result(uuid, boolean) from public, anon, authenticated, service_role;
revoke all on function private.room_standings(uuid, integer) from public, anon, authenticated, service_role;
revoke all on function private.room_round_story(uuid) from public, anon, authenticated, service_role;
revoke all on function private.room_game_view(uuid) from public, anon, authenticated, service_role;
-- create or replace keeps the ACL; restated so the intent is visible here.
revoke all on function private.room_expires_at(uuid) from public, anon, authenticated, service_role;
revoke all on function private.room_is_due(uuid, uuid, timestamptz) from public, anon, authenticated, service_role;
revoke all on function private.room_advance(uuid, uuid, timestamptz) from public, anon, authenticated, service_role;
revoke all on function private.room_remove_player(uuid, text, timestamptz) from public, anon, authenticated, service_role;
revoke all on function private.room_state_view(uuid, integer, timestamptz) from public, anon, authenticated, service_role;
