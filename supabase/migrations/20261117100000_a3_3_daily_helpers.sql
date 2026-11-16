-- A3.3 part 1: Daily Challenge helpers and the changes they need in the
-- A3.2 flow. Nothing here touches a pushed migration; replaced functions use
-- CREATE OR REPLACE with the same signature (privileges are kept and restated
-- at the end).
--
-- Daily Challenge rules (CLAUDE.md "Günlük Meydan Okuma RPC'leri (A3.3)"):
--   * The day is the calendar date in Europe/Istanbul, the same for everyone.
--     private.daily_date_at(timestamptz) is the ONLY place that turns a
--     timestamp into that date; RPCs call it with now().
--   * The set of the day (5 published images, fixed order) is built by the
--     server on the first request of that day: private.build_daily_challenge.
--     Free Play also triggers it (try_ensure_daily_challenge), so an image
--     shown in Free Play can never enter that day's set afterwards.
--   * Today's daily images are excluded from Free Play (count, create, pick).
--   * No hints in the Daily Challenge: reveal_hint -> 55000 hints_disabled.
--
-- Lock order everywhere: profile / game row first, advisory lock last.

-- ---------------------------------------------------------------------------
-- Date and constants
-- ---------------------------------------------------------------------------
create function private.daily_date_at(p_ts timestamptz)
returns date
language sql
stable
parallel safe
security definer
set search_path = ''
as $$
  select (p_ts at time zone 'Europe/Istanbul')::date
$$;

-- First instant of the day after p_date (Istanbul midnight).
create function private.daily_next_start(p_date date)
returns timestamptz
language sql
stable
parallel safe
security definer
set search_path = ''
as $$
  select ((p_date + 1)::timestamp at time zone 'Europe/Istanbul')
$$;

create function private.daily_round_time_limit_seconds()
returns integer
language sql
immutable
parallel safe
security definer
set search_path = ''
as $$
  select 120
$$;

-- ---------------------------------------------------------------------------
-- The one place that builds a day's set.
--   true  = the day has a set now (it existed, or this call wrote it)
--   false = fewer than 5 published images: nothing was written, no error
-- An existing day (e.g. created by an admin) is never touched. The advisory
-- lock (per date) serializes concurrent builders: the second waits until the
-- first transaction commits and then sees its rows. The primary key of
-- daily_challenges is the last line of defence.
-- Choice: images never used in any daily first, then the longest unused;
-- random within a tier; the five chosen are shuffled into positions 1..5.
-- ---------------------------------------------------------------------------
create function private.build_daily_challenge(p_date date)
returns boolean
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_ids uuid[];
begin
  perform pg_advisory_xact_lock(hashtextextended('histoguessr:daily:' || p_date::text, 0));

  if exists (select 1 from public.daily_challenges c where c.challenge_date = p_date) then
    return true;
  end if;

  select array_agg(s.id order by random()) into v_ids
  from (
    select i.id
    from public.images i
    where i.status = 'published'
    order by
      (select max(d.challenge_date)
       from public.daily_challenge_images d
       where d.image_id = i.id) asc nulls first,
      random()
    limit 5
  ) s;

  if coalesce(cardinality(v_ids), 0) < 5 then
    return false;
  end if;

  insert into public.daily_challenges (challenge_date) values (p_date);
  insert into public.daily_challenge_images (challenge_date, position, image_id)
  select p_date, u.ord::smallint, u.id
  from unnest(v_ids) with ordinality as u(id, ord);

  return true;
end;
$$;

-- Daily RPCs: no set possible -> not_enough_images.
create function private.ensure_daily_challenge(p_date date)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
begin
  if not private.build_daily_challenge(p_date) then
    perform private.raise_error('55000', 'not_enough_images');
  end if;
end;
$$;

-- Free Play: same logic, never an error because of the daily set.
create function private.try_ensure_daily_challenge(p_date date)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
begin
  perform private.build_daily_challenge(p_date);
end;
$$;

-- ---------------------------------------------------------------------------
-- Free Play: today's daily images are not available (one definition for
-- count, create and pick, as in A3.2).
-- ---------------------------------------------------------------------------
create or replace function private.free_filter_images(
  p_era_ids text[],
  p_region_id text,
  p_kind public.image_kind
)
returns setof uuid
language sql
stable
security definer
set search_path = ''
as $$
  select i.id
  from public.images i
  where i.status = 'published'
    and (p_era_ids is null or i.era_id = any (p_era_ids))
    and (p_region_id is null or i.region_id = p_region_id)
    and (p_kind is null or i.kind = p_kind)
    and not exists (
      select 1
      from public.daily_challenge_images d
      where d.image_id = i.id
        and d.challenge_date = private.daily_date_at(now())
    )
$$;

-- ---------------------------------------------------------------------------
-- pick_image: Free Play builds the day's set first; Daily takes the next
-- image of the game's own date (a game started yesterday keeps yesterday's set).
-- ---------------------------------------------------------------------------
create or replace function private.pick_image(p_game_id uuid, p_uid uuid)
returns uuid
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_game public.games%rowtype;
  v_era_ids text[];
  v_image_id uuid;
  v_next integer;
begin
  select g.* into v_game from public.games g where g.id = p_game_id;

  if v_game.mode = 'daily' then
    select coalesce(max(r.round_number), 0) + 1 into v_next
    from public.rounds r
    where r.game_id = p_game_id;

    select d.image_id into v_image_id
    from public.daily_challenge_images d
    where d.challenge_date = v_game.daily_date and d.position = v_next;

    if v_image_id is null then
      perform private.raise_error('55000', 'not_enough_images');
    end if;
    return v_image_id;
  end if;

  if v_game.mode <> 'free' then
    perform private.raise_error('55000', 'mode_not_supported');
  end if;

  -- Fix today's set before choosing, so a Free Play image can never enter it.
  perform private.try_ensure_daily_challenge(private.daily_date_at(now()));

  select array_agg(f.era_id order by f.era_id) into v_era_ids
  from public.game_era_filters f
  where f.game_id = p_game_id;

  select c.id into v_image_id
  from private.free_filter_images(v_era_ids, v_game.filter_region_id, v_game.filter_kind) as c(id)
  where not exists (
    select 1 from public.rounds r where r.game_id = p_game_id and r.image_id = c.id
  )
  order by
    exists (
      select 1
      from public.rounds r
      join public.games og on og.id = r.game_id
      where og.user_id = p_uid and r.image_id = c.id
    ),
    random()
  limit 1;

  if v_image_id is null then
    perform private.raise_error('55000', 'not_enough_images');
  end if;
  return v_image_id;
end;
$$;

-- ---------------------------------------------------------------------------
-- round_view: A3.2 body; hints_available is 0 in the Daily Challenge (no
-- hints), 3 in Free Play. All other fields are unchanged.
-- ---------------------------------------------------------------------------
create or replace function private.round_view(p_round_id uuid, p_resumed boolean)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'round_id', r.id,
    'round_number', r.round_number,
    'started_at', r.started_at,
    'deadline_at', r.deadline_at,
    'server_now', now(),
    'resumed', p_resumed,
    'hints_revealed', r.hints_revealed,
    'hints_available', case when g.mode = 'daily' then 0 else private.max_hints() end,
    'hints', coalesce(
      (
        select jsonb_agg(private.hint_view(r.image_id, p.n) order by p.n)
        from generate_series(1, r.hints_revealed) as p(n)
      ),
      '[]'::jsonb
    ),
    'image', jsonb_build_object(
      'storage_key', i.storage_key,
      'kind', i.kind,
      'width', i.width,
      'height', i.height
    )
  )
  from public.rounds r
  join public.games g on g.id = r.game_id
  join public.images i on i.id = r.image_id
  where r.id = p_round_id
$$;

-- ---------------------------------------------------------------------------
-- Rule 4 (today's / upcoming daily images stay published) now uses the
-- Istanbul date instead of the UTC date.
-- ---------------------------------------------------------------------------
create or replace function private.images_check_daily_unpublish()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_status public.image_status;
  v_date date;
begin
  select i.status into v_status
  from public.images i
  where i.id = new.id
  for share;

  -- Deleted, or published again later in the same transaction.
  if not found or v_status = 'published' then
    return null;
  end if;

  select min(d.challenge_date) into v_date
  from public.daily_challenge_images d
  where d.image_id = new.id
    and d.challenge_date >= private.daily_date_at(now());

  if v_date is not null then
    raise exception using
      errcode = '23514',
      message = format(
        'image %s is used by the daily challenge of %s and must stay published',
        new.id, v_date
      ),
      hint = 'Replace the image in today''s and upcoming daily challenges first.';
  end if;
  return null;
end;
$$;

-- ---------------------------------------------------------------------------
-- count_free_game_images / create_free_game: A3.2 bodies + the daily set is
-- fixed before counting. (If create then fails with not_enough_images the
-- whole call, including the set, is rolled back; nothing was shown.)
-- ---------------------------------------------------------------------------
create or replace function public.count_free_game_images(
  p_era_ids text[] default null,
  p_region_id text default null,
  p_kind text default null
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_filters record;
  v_count bigint;
begin
  perform private.require_uid();
  select * into v_filters from private.validate_free_filters(p_era_ids, p_region_id, p_kind);

  perform private.try_ensure_daily_challenge(private.daily_date_at(now()));

  select count(*) into v_count
  from private.free_filter_images(v_filters.era_ids, v_filters.region_id, v_filters.kind);

  return jsonb_build_object(
    'count', v_count,
    'enough', v_count >= private.game_round_count()
  );
end;
$$;

comment on function public.count_free_game_images(text[], text, text) is
  'A3.2/A3.3 RPC: number of published images (today''s daily images excluded) matching a Free Play filter -> {count, enough}. No image data.';

create or replace function public.create_free_game(
  p_era_ids text[] default null,
  p_region_id text default null,
  p_kind text default null,
  p_round_time_limit_seconds integer default null
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_uid();
  v_filters record;
  v_count bigint;
  v_game_id uuid;
begin
  -- The profile row (created by the auth trigger) is the FK target of games.
  -- Locking it serializes concurrent create_free_game calls of one player,
  -- so at most one Free Play game stays in progress.
  perform 1 from public.profiles p where p.user_id = v_uid for no key update;
  if not found then
    perform private.raise_error('42501', 'not_authenticated');
  end if;

  select * into v_filters from private.validate_free_filters(p_era_ids, p_region_id, p_kind);

  if p_round_time_limit_seconds is not null and p_round_time_limit_seconds not in (30, 60, 120) then
    perform private.raise_error('22023', 'invalid_time_limit');
  end if;

  perform private.try_ensure_daily_challenge(private.daily_date_at(now()));

  select count(*) into v_count
  from private.free_filter_images(v_filters.era_ids, v_filters.region_id, v_filters.kind);
  if v_count < private.game_round_count() then
    perform private.raise_error('55000', 'not_enough_images');
  end if;

  update public.games g
  set status = 'abandoned', finished_at = now()
  where g.user_id = v_uid and g.mode = 'free' and g.status = 'in_progress';

  insert into public.games (user_id, mode, filter_region_id, filter_kind, round_time_limit_seconds)
  values (v_uid, 'free', v_filters.region_id, v_filters.kind, p_round_time_limit_seconds)
  returning id into v_game_id;

  if v_filters.era_ids is not null then
    insert into public.game_era_filters (game_id, era_id)
    select v_game_id, e from unnest(v_filters.era_ids) e;
  end if;

  return jsonb_build_object(
    'game_id', v_game_id,
    'mode', 'free',
    'status', 'in_progress',
    'round_count', private.game_round_count(),
    'round_time_limit_seconds', p_round_time_limit_seconds,
    'filters', jsonb_build_object(
      'era_ids', to_jsonb(v_filters.era_ids),
      'region_id', v_filters.region_id,
      'kind', v_filters.kind
    ),
    'total_score', 0
  );
end;
$$;

comment on function public.create_free_game(text[], text, text, integer) is
  'A3.2 RPC: creates a Free Play game for auth.uid() (older in-progress Free Play games become abandoned).';

-- ---------------------------------------------------------------------------
-- reveal_hint: A3.2 body + no hints in the Daily Challenge.
-- ---------------------------------------------------------------------------
create or replace function public.reveal_hint(p_round_id uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_uid();
  v_round public.rounds%rowtype;
  v_status public.game_status;
  v_mode public.game_mode;
  v_position integer;
  v_hint jsonb;
begin
  v_round := private.lock_owned_round(p_round_id, v_uid);

  select g.status, g.mode into v_status, v_mode from public.games g where g.id = v_round.game_id;
  if v_mode = 'daily' then
    perform private.raise_error('55000', 'hints_disabled');
  end if;
  if v_status <> 'in_progress' then
    perform private.raise_error('55000', 'game_finished');
  end if;
  if exists (select 1 from public.guesses gs where gs.round_id = v_round.id) then
    perform private.raise_error('55000', 'round_already_guessed');
  end if;
  if not private.round_is_open(v_round.deadline_at) then
    perform private.raise_error('55000', 'round_closed');
  end if;
  if v_round.hints_revealed >= private.max_hints() then
    perform private.raise_error('55000', 'no_more_hints');
  end if;

  v_position := v_round.hints_revealed + 1;
  v_hint := private.hint_view(v_round.image_id, v_position);
  if v_hint is null then
    perform private.raise_error('55000', 'no_more_hints');
  end if;

  update public.rounds r set hints_revealed = v_position where r.id = v_round.id;

  return jsonb_build_object(
    'round_id', v_round.id,
    'hints_revealed', v_position,
    'hint', v_hint
  );
end;
$$;

comment on function public.reveal_hint(uuid) is
  'A3.2/A3.3 RPC: reveals the next hint (1 -> 2 -> 3) of an own open Free Play round; Daily Challenge rounds have no hints (hints_disabled).';

-- ---------------------------------------------------------------------------
-- Privileges
-- ---------------------------------------------------------------------------
revoke all on function private.daily_date_at(timestamptz) from public, anon, authenticated, service_role;
revoke all on function private.daily_next_start(date) from public, anon, authenticated, service_role;
revoke all on function private.daily_round_time_limit_seconds() from public, anon, authenticated, service_role;
revoke all on function private.build_daily_challenge(date) from public, anon, authenticated, service_role;
revoke all on function private.ensure_daily_challenge(date) from public, anon, authenticated, service_role;
revoke all on function private.try_ensure_daily_challenge(date) from public, anon, authenticated, service_role;

-- Replaced functions keep their ACL; restated so the file is self-contained.
revoke all on function private.free_filter_images(text[], text, public.image_kind)
  from public, anon, authenticated, service_role;
revoke all on function private.pick_image(uuid, uuid) from public, anon, authenticated, service_role;
revoke all on function private.round_view(uuid, boolean) from public, anon, authenticated, service_role;
revoke all on function private.images_check_daily_unpublish()
  from public, anon, authenticated, service_role;

revoke all on function public.count_free_game_images(text[], text, text)
  from public, anon, authenticated, service_role;
revoke all on function public.create_free_game(text[], text, text, integer)
  from public, anon, authenticated, service_role;
revoke all on function public.reveal_hint(uuid)
  from public, anon, authenticated, service_role;
grant execute on function public.count_free_game_images(text[], text, text) to authenticated;
grant execute on function public.create_free_game(text[], text, text, integer) to authenticated;
grant execute on function public.reveal_hint(uuid) to authenticated;
