-- A13.3 part 1: the room mode meets the rest of the game.
-- Plan: docs/design/a13_plan.md; contracts: CLAUDE.md "Oda modu, bağlantılar (A13.3)".
--
--   * A finished room game is copied to everybody who played it to the end as
--     a normal finished Free Play game (games.is_room = true): summary,
--     history, profile numbers, export and guest transfer work as they are.
--   * Deleting an account takes the person out of the room first.
--   * Being in a room counts as activity of a guest account.
--   * The answer of a photo in a live room is locked in the admin panel.
--
-- No new public RPC (still 40). The replaced functions are the pushed bodies
-- with only the A13.3 lines added.

do $$
begin
  if to_regprocedure('private.room_step(uuid, timestamptz)') is null
     or to_regprocedure('private.cleanup_guest_accounts_run(boolean, integer, uuid[], timestamptz)') is null then
    raise exception 'A13.3 needs the A10.6 and A13.2 migrations first';
  end if;
  -- delete_account_cascade locks the account row before it touches a room.
  if not has_table_privilege('postgres', 'auth.users', 'UPDATE') then
    raise exception 'A13.3 needs UPDATE on auth.users for the migration owner (row lock)';
  end if;
end;
$$;

-- ---------------------------------------------------------------------------
-- 1. Columns
-- ---------------------------------------------------------------------------
alter table public.games
  add column is_room boolean not null default false,
  add constraint games_is_room_finished_free
    check (not is_room or (mode = 'free' and status = 'completed'));

comment on column public.games.is_room is
  'A13.3: a copy of a finished room game (written only by private.room_copy_results).';

-- The settings one game was played with: the owner may change the room's
-- settings before a late copy is written. Null in all four = unknown (rows
-- written by hand); era / region / kind null = all, as in rooms.
alter table private.room_games
  add column filter_era_ids text[],
  add column filter_region_id text,
  add column filter_kind public.image_kind,
  add column round_time_limit_seconds smallint;

update private.room_games g
set filter_era_ids = r.filter_era_ids, filter_region_id = r.filter_region_id,
    filter_kind = r.filter_kind, round_time_limit_seconds = r.round_time_limit_seconds
from private.rooms r
where r.id = g.room_id;

alter table private.room_game_players add column copied_at timestamptz;

comment on column private.room_game_players.copied_at is
  'A13.3: when this player got the copy of the game. Set in the same subtransaction as the copy: nobody gets two.';

-- ---------------------------------------------------------------------------
-- 2. The copy of a finished game
-- ---------------------------------------------------------------------------
-- Who still has to get a copy of a finished game: the account exists, at least
-- one real guess, and not gone before the last round closed. "After" is
-- strict: a player whose leaving closed the last round left at that very time.
create function private.room_copies_due(p_game_id uuid)
returns table (player_id uuid, user_id uuid)
language sql
stable
security definer
set search_path = ''
as $$
  select p.id, p.user_id
  from private.room_games g
  join private.room_rounds last on last.game_id = g.id and last.round_number = private.game_round_count()
  join private.room_game_players gp on gp.game_id = g.id
  join private.room_players p on p.id = gp.player_id
  where g.id = p_game_id and g.finished_at is not null
    and gp.copied_at is null
    and (gp.left_at is null or gp.left_at > last.closed_at)
    and exists (select 1
                from private.room_rounds rr
                join private.room_guesses gu on gu.round_id = rr.id
                where rr.game_id = g.id and gu.player_id = p.id and not gu.timed_out)
$$;

comment on function private.room_copies_due(uuid) is
  'A13.3: the players of a finished room game who have no copy yet but must get one.';

-- Writes the missing copies; returns how many. Caller holds the room lock.
-- Every player is a subtransaction: a failure costs only this copy, never the
-- room, and private.cleanup_rooms tries again. games comes first (it waits for
-- an account that is being deleted), copied_at last.
create function private.room_copy_results(p_game_id uuid)
returns integer
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_due record;
  v_copy uuid;
  v_copied integer := 0;
begin
  for v_due in select d.player_id, d.user_id from private.room_copies_due(p_game_id) d order by d.player_id
  loop
    begin
      insert into public.games
        (user_id, mode, status, is_room, filter_region_id, filter_kind, round_time_limit_seconds,
         total_score, started_at, finished_at, created_at, updated_at)
      select v_due.user_id, 'free', 'completed', true, g.filter_region_id, g.filter_kind, g.round_time_limit_seconds,
             (select coalesce(sum(gu.round_score), 0)
              from private.room_rounds rr
              join private.room_guesses gu on gu.round_id = rr.id and gu.player_id = v_due.player_id
              where rr.game_id = g.id),
             g.started_at, g.finished_at, g.finished_at, g.finished_at
      from private.room_games g
      where g.id = p_game_id
      returning id into v_copy;

      insert into public.game_era_filters (game_id, era_id)
      select v_copy, e.era_id
      from private.room_games g
      cross join lateral unnest(g.filter_era_ids) as e(era_id)
      where g.id = p_game_id;

      insert into public.rounds
        (game_id, round_number, image_id, hints_revealed, started_at, deadline_at, created_at, updated_at)
      select v_copy, rr.round_number, rr.image_id, 0, rr.started_at, rr.deadline_at, g.finished_at, g.finished_at
      from private.room_rounds rr
      join private.room_games g on g.id = rr.game_id
      where rr.game_id = p_game_id;

      -- A guess without a distance (its answer row is gone, manual SQL only)
      -- is worth 0 and becomes an empty one: public.guesses knows no guess
      -- without a distance.
      insert into public.guesses
        (round_id, guessed_year, guessed_lat, guessed_lng, hints_used, year_score, location_score,
         distance_km, timed_out, submitted_at, created_at)
      select ro.id,
             case when gu.distance_km is not null then gu.guessed_year end,
             case when gu.distance_km is not null then gu.guessed_lat end,
             case when gu.distance_km is not null then gu.guessed_lng end,
             0, gu.year_score, gu.location_score,
             gu.distance_km, gu.distance_km is null, gu.submitted_at, gu.submitted_at
      from public.rounds ro
      join private.room_rounds rr on rr.game_id = p_game_id and rr.round_number = ro.round_number
      join private.room_guesses gu on gu.round_id = rr.id and gu.player_id = v_due.player_id
      where ro.game_id = v_copy;

      update private.room_game_players gp
      set copied_at = clock_timestamp()
      where gp.game_id = p_game_id and gp.player_id = v_due.player_id;
      v_copied := v_copied + 1;
    exception when others then
      null; -- still due: private.room_copies_due keeps listing this player
    end;
  end loop;
  return v_copied;
end;
$$;

comment on function private.room_copy_results(uuid) is
  'A13.3: writes the finished room game to its players as finished Free Play games (is_room). Safe to repeat.';

-- ---------------------------------------------------------------------------
-- 3. The room engine (A13.1 / A13.2 bodies plus the copy)
-- ---------------------------------------------------------------------------
create or replace function private.room_start_game(p_room_id uuid, p_now timestamptz)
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
  insert into private.room_games (room_id, game_no, started_at,
                                  filter_era_ids, filter_region_id, filter_kind, round_time_limit_seconds)
  select r.id, r.game_no, p_now, r.filter_era_ids, r.filter_region_id, r.filter_kind, r.round_time_limit_seconds
  from private.rooms r where r.id = p_room_id
  returning id into v_game_id;
  insert into private.room_game_players (game_id, seat, player_id)
  select v_game_id, p.seat, p.id from private.room_players p where p.room_id = p_room_id and p.left_at is null;
  insert into private.room_rounds (game_id, round_number, image_id)
  select v_game_id, u.n, u.image_id from unnest(v_images) with ordinality as u(image_id, n);
end;
$$;

create or replace function private.room_step(p_room_id uuid, p_at timestamptz)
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
    perform private.room_copy_results(v_game_id);
  end if;
end;
$$;

create or replace function private.room_close(p_room_id uuid, p_at timestamptz)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_game_id uuid;
begin
  -- Everybody left on the last result screen: the game was played to the end.
  select g.id into v_game_id
  from private.rooms r
  join private.room_games g on g.room_id = r.id and g.game_no = r.game_no
  where r.id = p_room_id and r.closed_at is null and g.finished_at is null
    and (select count(*) from private.room_rounds rr where rr.game_id = g.id and rr.closed_at is not null)
        = private.game_round_count();
  if v_game_id is not null then
    update private.room_games g set finished_at = p_at where g.id = v_game_id;
    perform private.room_copy_results(v_game_id);
  end if;

  update private.rooms r
  set phase = 'closed', closed_at = greatest(p_at, r.created_at), phase_ends_at = null, version = r.version + 1
  where r.id = p_room_id and r.closed_at is null;
  update private.room_players p
  set left_at = p_at, left_reason = 'closed', ready = false
  where p.room_id = p_room_id and p.left_at is null;
end;
$$;

-- ---------------------------------------------------------------------------
-- 4. Profile and export: is_room (A11.0a bodies plus one key)
-- ---------------------------------------------------------------------------
create or replace function public.get_profile_overview()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_permanent_uid();
  v_today date := private.daily_date_at(now());
  v_profile jsonb;
  v_played integer;
  v_avg integer;
  v_best integer;
  v_streak integer;
  v_eras jsonb;
  v_recent jsonb;
begin
  select jsonb_build_object(
           'display_name', p.display_name,
           'created_at', p.created_at,
           'avatar_id', p.avatar_id,
           'nickname_set_at', p.nickname_set_at,
           'nickname', private.nickname_change_state(p.user_id))
  into v_profile
  from public.profiles p
  where p.user_id = v_uid;

  select count(*)::integer, round(avg(g.total_score))::integer, max(g.total_score)
  into v_played, v_avg, v_best
  from public.games g
  where g.user_id = v_uid and g.status = 'completed';

  -- Daily streak: consecutive completed daily dates ending today or yesterday
  -- (dates are Europe/Istanbul days: games.daily_date).
  with days as (
    select distinct g.daily_date as d
    from public.games g
    where g.user_id = v_uid and g.mode = 'daily' and g.status = 'completed'
  ),
  grp as (
    select d, d - (row_number() over (order by d))::integer as k from days
  ),
  isl as (
    select max(d) as last_d, count(*)::integer as n from grp group by k
  )
  select i.n into v_streak
  from isl i
  where i.last_d >= v_today - 1
  order by i.last_d desc
  limit 1;

  select coalesce(jsonb_agg(
           jsonb_build_object('era_id', e.id, 'average_round_score', x.avg_score, 'rounds', x.n)
           order by e.sort_order, e.id), '[]'::jsonb)
  into v_eras
  from public.eras e
  cross join lateral (
    select round(avg(gs.round_score))::integer as avg_score, count(*)::integer as n
    from public.games g
    join public.rounds r on r.game_id = g.id
    join public.images i on i.id = r.image_id
    join public.guesses gs on gs.round_id = r.id
    where g.user_id = v_uid and g.status = 'completed' and i.era_id = e.id
  ) x
  where e.is_active;

  select coalesce(jsonb_agg(t.j order by t.finished_at desc, t.id), '[]'::jsonb)
  into v_recent
  from (
    select g.id, g.finished_at,
           jsonb_build_object(
             'game_id', g.id,
             'mode', g.mode,
             'is_room', g.is_room,
             'daily_date', g.daily_date,
             'finished_at', g.finished_at,
             'total_score', g.total_score,
             'filters', jsonb_build_object(
               'era_ids', coalesce((select jsonb_agg(f.era_id order by f.era_id)
                                    from public.game_era_filters f where f.game_id = g.id), '[]'::jsonb),
               'region_id', g.filter_region_id,
               'kind', g.filter_kind)) as j
    from public.games g
    where g.user_id = v_uid and g.status = 'completed'
    order by g.finished_at desc, g.id
    limit 10
  ) t;

  return jsonb_build_object(
    'profile', v_profile,
    'stats', jsonb_build_object(
      'games_played', v_played,
      'average_score', v_avg,
      'best_score', v_best,
      'daily_streak', coalesce(v_streak, 0)),
    'eras', v_eras,
    'recent', v_recent
  );
end;
$$;

create or replace function public.export_my_data()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_permanent_uid();
  v_account jsonb;
  v_profile jsonb;
  v_roles jsonb;
  v_games jsonb;
begin
  select jsonb_build_object('email', u.email, 'created_at', u.created_at)
  into v_account
  from auth.users u
  where u.id = v_uid;

  select jsonb_build_object('display_name', p.display_name, 'locale', p.locale,
                            'avatar_id', p.avatar_id, 'created_at', p.created_at)
  into v_profile
  from public.profiles p
  where p.user_id = v_uid;

  select coalesce(jsonb_agg(jsonb_build_object('role', ur.role, 'created_at', ur.created_at)
                            order by ur.created_at, ur.role), '[]'::jsonb)
  into v_roles
  from public.user_roles ur
  where ur.user_id = v_uid;

  select coalesce(jsonb_agg(
    jsonb_build_object(
      'id', g.id,
      'mode', g.mode,
      'is_room', g.is_room,
      'daily_date', g.daily_date,
      'status', g.status,
      'filters', jsonb_build_object(
        'era_ids', coalesce((select jsonb_agg(f.era_id order by f.era_id)
                             from public.game_era_filters f where f.game_id = g.id), '[]'::jsonb),
        'region_id', g.filter_region_id,
        'kind', g.filter_kind),
      'round_time_limit_seconds', g.round_time_limit_seconds,
      'total_score', g.total_score,
      'started_at', g.started_at,
      'finished_at', g.finished_at,
      'rounds', coalesce((
        select jsonb_agg(
          jsonb_build_object(
            'round_number', r.round_number,
            'started_at', r.started_at,
            'deadline_at', r.deadline_at,
            'hints_revealed', r.hints_revealed,
            'guess', (
              select jsonb_build_object(
                       'year', gs.guessed_year, 'lat', gs.guessed_lat, 'lng', gs.guessed_lng,
                       'hints_used', gs.hints_used, 'year_score', gs.year_score,
                       'location_score', gs.location_score, 'round_score', gs.round_score,
                       'distance_km', gs.distance_km, 'timed_out', gs.timed_out,
                       'submitted_at', gs.submitted_at)
              from public.guesses gs where gs.round_id = r.id),
            -- Answers only once the game is over.
            'answer', case when g.status = 'completed' then (
              select jsonb_build_object(
                       'year_min', a.year_min, 'year_max', a.year_max, 'lat', a.lat, 'lng', a.lng,
                       'result_title_tr', a.result_title_tr, 'result_title_en', a.result_title_en,
                       'location_label_tr', a.location_label_tr, 'location_label_en', a.location_label_en)
              from public.image_answers a where a.image_id = r.image_id) end)
          order by r.round_number)
        from public.rounds r where r.game_id = g.id), '[]'::jsonb))
    order by g.started_at, g.id), '[]'::jsonb)
  into v_games
  from public.games g
  where g.user_id = v_uid;

  return jsonb_build_object(
    'version', 1,
    'generated_at', now(),
    'account', v_account,
    'profile', v_profile,
    'roles', v_roles,
    'games', v_games
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- 5. Accounts (A10.6 bodies plus the room)
-- ---------------------------------------------------------------------------
create or replace function private.guest_last_activity(p_uid uuid)
returns timestamptz
language sql
stable
security definer
set search_path = ''
as $$
  -- greatest() ignores nulls.
  select greatest(
    u.created_at,
    u.last_sign_in_at,
    (select p.updated_at from public.profiles p where p.user_id = u.id),
    (select max(g.updated_at) from public.games g where g.user_id = u.id),
    (select max(r.updated_at)
     from public.games g join public.rounds r on r.game_id = g.id
     where g.user_id = u.id),
    (select max(gs.submitted_at)
     from public.games g
     join public.rounds r on r.game_id = g.id
     join public.guesses gs on gs.round_id = r.id
     where g.user_id = u.id),
    (select max(t.created_at) from private.merge_tickets t where t.source_user_id = u.id),
    (select max(rp.last_seen_at) from private.room_players rp where rp.user_id = u.id)
  )
  from auth.users u
  where u.id = p_uid
$$;

comment on function private.guest_last_activity(uuid) is
  'A10.6, A13.3: latest gameplay / sign-in / ticket / room timestamp of an account. Token refreshes do not count.';

create or replace function private.delete_account_cascade(p_uid uuid, p_expect_anonymous boolean)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_player private.room_players%rowtype;
  v_now timestamptz;
begin
  if p_uid is null or p_expect_anonymous is null then
    return false;
  end if;

  -- Same lock the game RPCs take: no game write slips in while deleting.
  perform 1 from public.profiles p where p.user_id = p_uid for no key update;

  -- The kind of account is checked first, on the locked row: somebody whose
  -- account stays is not taken out of a room.
  perform 1 from auth.users u where u.id = p_uid and u.is_anonymous = p_expect_anonymous for update;
  if not found then
    return false;
  end if;

  -- Then the room (lock order: profile -> room). They leave it like anybody
  -- else: ownership passes on, the others get a new version and do not wait
  -- for them. A room they left before needs no lock: if it is writing their
  -- copy right now, one of the two waits for the other at the profile row.
  select * into v_player from private.room_players p where p.user_id = p_uid and p.left_at is null;
  if found then
    perform 1 from private.rooms r where r.id = v_player.room_id for update;
    v_now := clock_timestamp();
    perform private.room_advance(v_player.room_id, v_player.id, v_now);
    perform private.room_remove_player(v_player.id, 'left', v_now);
  end if;

  -- The kind of account is part of the DELETE condition, so it is re-checked
  -- after the row lock: an account converted meanwhile is never deleted.
  delete from auth.users u where u.id = p_uid and u.is_anonymous = p_expect_anonymous;
  return found;
end;
$$;

comment on function private.delete_account_cascade(uuid, boolean) is
  'A10.6, A13.3: deletes one auth.users row of the expected kind (anonymous or permanent) after taking the person out of the room; all data follows by cascade. Returns true when deleted.';

create or replace function private.cleanup_guest_accounts_run(
  p_dry_run boolean,
  p_batch_size integer,
  p_scope uuid[] default null,
  p_cutoff timestamptz default null
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
set lock_timeout = '2s'
as $$
declare
  v_started timestamptz := clock_timestamp();
  v_days integer := private.guest_retention_days();
  v_cutoff timestamptz;
  v_eligible integer := 0;
  v_attempted integer := 0;
  v_deleted integer := 0;
  v_role integer := 0;
  v_ticket integer := 0;
  v_not_pure integer := 0;
  v_busy integer := 0;
  v_changed integer := 0;
  v_error integer := 0;
  v_result jsonb;
  r record;
begin
  if p_dry_run is null then
    perform private.raise_error('22023', 'invalid_dry_run');
  end if;
  if p_batch_size is null or p_batch_size < 1 or p_batch_size > 1000 then
    perform private.raise_error('22023', 'invalid_batch_size');
  end if;
  if p_cutoff is not null and p_scope is null then
    perform private.raise_error('22023', 'scope_required');
  end if;

  v_cutoff := coalesce(p_cutoff, now() - make_interval(days => v_days));

  for r in
    select c.uid, c.reason
    from (
      select u.id as uid,
             a.last_activity,
             case
               when exists (select 1 from public.user_roles ur where ur.user_id = u.id) then 'role'
               when exists (select 1 from private.merge_tickets t
                            where t.source_user_id = u.id and t.used_at is null and t.expires_at > now())
                 then 'merge_ticket'
               when u.email is not null or u.phone is not null
                    or exists (select 1 from auth.identities i where i.user_id = u.id)
                 then 'not_pure_guest'
             end as reason
      from auth.users u
      cross join lateral (select private.guest_last_activity(u.id) as last_activity) a
      where u.is_anonymous = true
        and (p_scope is null or u.id = any (p_scope))
        and a.last_activity < v_cutoff
    ) c
    order by c.last_activity, c.uid
  loop
    if r.reason = 'role' then
      v_role := v_role + 1;
    elsif r.reason = 'merge_ticket' then
      v_ticket := v_ticket + 1;
    elsif r.reason = 'not_pure_guest' then
      v_not_pure := v_not_pure + 1;
    else
      v_eligible := v_eligible + 1;
      if not p_dry_run and v_attempted < p_batch_size then
        v_attempted := v_attempted + 1;
        begin
          -- The list is as old as the start of the run: whoever came back
          -- meanwhile keeps the account.
          perform 1 from public.profiles p where p.user_id = r.uid for no key update;
          if private.guest_last_activity(r.uid) >= v_cutoff then
            v_changed := v_changed + 1;
          elsif private.delete_account_cascade(r.uid, true) then
            v_deleted := v_deleted + 1;
          else
            v_changed := v_changed + 1;
          end if;
        exception
          when lock_not_available or deadlock_detected then
            v_busy := v_busy + 1;
          when others then
            -- Counted, never reported with an id; the run goes on.
            v_error := v_error + 1;
        end;
      end if;
    end if;
  end loop;

  v_result := jsonb_build_object(
    'dry_run', p_dry_run,
    'scoped', p_scope is not null,
    'retention_days', v_days,
    'cutoff', v_cutoff,
    'batch_size', p_batch_size,
    'eligible', v_eligible,
    'would_delete_this_run', least(v_eligible, p_batch_size),
    'deleted', v_deleted,
    'skipped', jsonb_build_object(
      'role', v_role,
      'merge_ticket', v_ticket,
      'not_pure_guest', v_not_pure,
      'busy', v_busy,
      'changed', v_changed,
      'error', v_error),
    'more_remaining', v_eligible > least(v_eligible, p_batch_size),
    'duration_ms', round(extract(epoch from (clock_timestamp() - v_started)) * 1000)::bigint
  );

  perform private.write_system_audit(
    case when p_dry_run then 'guest_cleanup.dry_run' else 'guest_cleanup.run' end,
    v_result);

  return v_result;
end;
$$;

-- ---------------------------------------------------------------------------
-- 6. Admin panel (A8.3 body plus live rooms)
-- ---------------------------------------------------------------------------
-- Used in any round, or in any game of a room that is still open: the final
-- screen reads the answer live, and a photo not shown yet is fixed as well.
create or replace function private.image_in_use(p_image_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select 1 from public.rounds r where r.image_id = p_image_id)
      or exists (select 1
                 from private.room_rounds rr
                 join private.room_games g on g.id = rr.game_id
                 join private.rooms r on r.id = g.room_id
                 where rr.image_id = p_image_id and r.closed_at is null)
$$;

-- ---------------------------------------------------------------------------
-- 7. Privileges (create or replace keeps the others)
-- ---------------------------------------------------------------------------
revoke all on function private.room_copies_due(uuid) from public, anon, authenticated, service_role;
revoke all on function private.room_copy_results(uuid) from public, anon, authenticated, service_role;
