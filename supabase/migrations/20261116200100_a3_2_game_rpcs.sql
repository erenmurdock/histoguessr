-- A3.2 game flow RPCs: Free Play game creation and the shared round flow
-- (start/resume a round, reveal a hint, submit a guess).
--
-- Clients never write game tables and never read images/answers/hints
-- (A2.2). Everything below runs inside Postgres as SECURITY DEFINER functions
-- owned by postgres. The caller is always auth.uid(); nothing identifies the
-- player through an argument.
--
-- Public RPCs (EXECUTE for authenticated only; anon, PUBLIC and service_role
-- are revoked explicitly; guests are authenticated through anonymous sign-in):
--   count_free_game_images(p_era_ids, p_region_id, p_kind)                -> {count, enough}
--   create_free_game(p_era_ids, p_region_id, p_kind, p_round_time_limit_seconds)
--   start_round(p_game_id)       starts the next round or returns the open one
--   reveal_hint(p_round_id)      reveals the next hint (1 -> 2 -> 3)
--   submit_guess(p_round_id, p_year, p_lat, p_lng)
-- Contracts: CLAUDE.md "Oyun akışı RPC'leri (A3.2)".
--
-- Secrecy: the answer (image_answers) is read only by submit_guess, after the
-- guess row of the round has been written. Hints are read only for positions
-- the server has handed out (rounds.hints_revealed). start_round returns just
-- what is needed to show the image (storage_key, kind, width, height).
--
-- Errors: message = a fixed snake_case code (the client maps it to its l10n
-- files), no detail or hint, never an id or an internal value.
--   42501 not_authenticated
--   P0002 game_not_found | round_not_found   (missing and foreign look the same)
--   22023 invalid_era | invalid_region | invalid_kind | invalid_time_limit |
--         invalid_year | invalid_latitude | invalid_longitude | guess_incomplete
--   55000 game_finished | round_already_guessed | round_closed | no_more_hints |
--         not_enough_images | mode_not_supported | round_unavailable
--
-- Time: only the server clock (now(), the transaction start). A round with a
-- limit accepts a scored guess until deadline_at + 3 s (network grace). After
-- that the round is closed with a timed-out guess (no year/location, 0 points)
-- and the answer is shown. An abandoned timed round is closed by the next
-- start_round call. Untimed rounds never close by themselves.
--
-- Concurrency: every RPC that changes a game locks the game row FOR UPDATE
-- first and then the round row FOR UPDATE (same order everywhere, so no
-- deadlocks). A concurrent second guess waits for the first, then sees its
-- guess row and is rejected; the guesses primary key is the last line of
-- defence (23505 -> round_already_guessed).
--
-- Daily Challenge (A3.3): games.mode = 'daily' flows through the same
-- start_round/reveal_hint/submit_guess; only private.pick_image has to learn
-- the daily branch (it raises mode_not_supported until then).

-- ---------------------------------------------------------------------------
-- Constants and small helpers
-- ---------------------------------------------------------------------------
create function private.game_round_count()
returns integer
language sql
immutable
parallel safe
security definer
set search_path = ''
as $$
  select 5
$$;

create function private.max_hints()
returns integer
language sql
immutable
parallel safe
security definer
set search_path = ''
as $$
  select 3
$$;

create function private.guess_grace()
returns interval
language sql
immutable
parallel safe
security definer
set search_path = ''
as $$
  select interval '3 seconds'
$$;

-- Raises a client-facing error: fixed code as message, nothing else.
create function private.raise_error(p_sqlstate text, p_code text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  raise exception using errcode = p_sqlstate, message = p_code;
end;
$$;

-- The calling user (auth.uid()) or 42501 not_authenticated.
create function private.require_uid()
returns uuid
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid;
begin
  v_uid := auth.uid();
  if v_uid is null then
    perform private.raise_error('42501', 'not_authenticated');
  end if;
  return v_uid;
end;
$$;

-- A round accepts hints and scored guesses while this is true.
create function private.round_is_open(p_deadline_at timestamptz)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select p_deadline_at is null or now() <= p_deadline_at + private.guess_grace()
$$;

-- ---------------------------------------------------------------------------
-- Free Play filters: validation and the ONE definition of matching images.
-- count_free_game_images, create_free_game and pick_image all use these, so
-- the count and the actual selection can never disagree.
-- ---------------------------------------------------------------------------
create function private.validate_free_filters(
  p_era_ids text[],
  p_region_id text,
  p_kind text,
  out era_ids text[],
  out region_id text,
  out kind public.image_kind
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_n integer;
begin
  -- Eras: null or empty = all eras. Otherwise a flat list of distinct,
  -- existing, active era ids; stored sorted.
  v_n := coalesce(cardinality(p_era_ids), 0);
  if v_n = 0 then
    era_ids := null;
  else
    if array_ndims(p_era_ids) <> 1 or v_n > 32 then
      perform private.raise_error('22023', 'invalid_era');
    end if;
    if exists (select 1 from unnest(p_era_ids) e where e is null) then
      perform private.raise_error('22023', 'invalid_era');
    end if;
    if (select count(distinct e) from unnest(p_era_ids) e) <> v_n then
      perform private.raise_error('22023', 'invalid_era');
    end if;
    if (select count(*) from public.eras x where x.id = any (p_era_ids) and x.is_active) <> v_n then
      perform private.raise_error('22023', 'invalid_era');
    end if;
    era_ids := (select array_agg(e order by e) from unnest(p_era_ids) e);
  end if;

  -- Region: null = world. Otherwise an existing, active region id.
  if p_region_id is null then
    region_id := null;
  elsif exists (select 1 from public.regions x where x.id = p_region_id and x.is_active) then
    region_id := p_region_id;
  else
    perform private.raise_error('22023', 'invalid_region');
  end if;

  -- Kind: null = both. Taken as text so a wrong value gives 22023, not 22P02.
  if p_kind is null then
    kind := null;
  elsif p_kind in ('real', 'ai') then
    kind := p_kind::public.image_kind;
  else
    perform private.raise_error('22023', 'invalid_kind');
  end if;
end;
$$;

-- Published images matching a (validated) Free Play filter. Null = no filter.
create function private.free_filter_images(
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
$$;

-- Image for the next round of a game (game row already locked by the caller).
-- Free Play: matching published image not yet used in this game; images this
-- player has never seen (in any game) first, then random.
create function private.pick_image(p_game_id uuid, p_uid uuid)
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
begin
  select g.* into v_game from public.games g where g.id = p_game_id;

  if v_game.mode <> 'free' then
    -- A3.3 adds the Daily Challenge branch in a new migration.
    perform private.raise_error('55000', 'mode_not_supported');
  end if;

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
-- Locking and state changes
-- ---------------------------------------------------------------------------
-- Locks a round of the caller: game row first, then the round row.
-- Missing and foreign rounds give the same error.
create function private.lock_owned_round(p_round_id uuid, p_uid uuid)
returns public.rounds
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_game_id uuid;
  v_round public.rounds%rowtype;
begin
  select r.game_id into v_game_id
  from public.rounds r
  join public.games g on g.id = r.game_id
  where r.id = p_round_id and g.user_id = p_uid;
  if not found then
    perform private.raise_error('P0002', 'round_not_found');
  end if;

  perform 1 from public.games g where g.id = v_game_id and g.user_id = p_uid for update;
  if not found then
    perform private.raise_error('P0002', 'round_not_found');
  end if;

  select r.* into v_round from public.rounds r where r.id = p_round_id for update;
  if not found then
    perform private.raise_error('P0002', 'round_not_found');
  end if;
  return v_round;
end;
$$;

-- Recomputes the game total from its guesses; completes the game after the
-- last round. Caller holds the game lock.
create function private.apply_round_result(p_game_id uuid, p_round_number integer)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_last boolean := p_round_number >= private.game_round_count();
begin
  update public.games g
  set total_score = (
        select coalesce(sum(gs.round_score), 0)
        from public.rounds r
        join public.guesses gs on gs.round_id = r.id
        where r.game_id = p_game_id
      ),
      status = case when v_last then 'completed'::public.game_status else g.status end,
      finished_at = case when v_last then now() else g.finished_at end
  where g.id = p_game_id;
end;
$$;

-- Closes a round without a scored guess: no year/location, 0 points.
-- Caller holds the game and round locks and has checked there is no guess.
create function private.close_round_timed_out(p_round_id uuid)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_round public.rounds%rowtype;
begin
  select r.* into v_round from public.rounds r where r.id = p_round_id;

  begin
    insert into public.guesses
      (round_id, guessed_year, guessed_lat, guessed_lng, hints_used,
       year_score, location_score, distance_km, timed_out)
    values
      (v_round.id, null, null, null, v_round.hints_revealed, 0, 0, null, true);
  exception when unique_violation then
    perform private.raise_error('55000', 'round_already_guessed');
  end;

  perform private.apply_round_result(v_round.game_id, v_round.round_number);
end;
$$;

-- ---------------------------------------------------------------------------
-- Response builders. Only answer_view touches image_answers; only
-- submit_guess calls it, after the guess row exists.
-- ---------------------------------------------------------------------------
create function private.game_view(p_game_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'game_id', g.id,
    'status', g.status,
    'total_score', g.total_score,
    'rounds_played', (
      select count(*)
      from public.rounds r
      join public.guesses gs on gs.round_id = r.id
      where r.game_id = g.id
    ),
    'round_count', private.game_round_count()
  )
  from public.games g
  where g.id = p_game_id
$$;

create function private.hint_view(p_image_id uuid, p_position integer)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'position', h.position,
    'title_tr', h.title_tr,
    'title_en', h.title_en,
    'body_tr', h.body_tr,
    'body_en', h.body_en
  )
  from public.image_hints h
  where h.image_id = p_image_id and h.position = p_position
$$;

create function private.round_view(p_round_id uuid, p_resumed boolean)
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
    'hints_available', private.max_hints(),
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
  join public.images i on i.id = r.image_id
  where r.id = p_round_id
$$;

-- Answer of an image after the guess (ai_prompt and internal_title excluded).
create function private.answer_view(p_image_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'year_min', a.year_min,
    'year_max', a.year_max,
    'lat', a.lat,
    'lng', a.lng,
    'acceptance_radius_km', a.acceptance_radius_km,
    'location_label_tr', a.location_label_tr,
    'location_label_en', a.location_label_en,
    'result_title_tr', a.result_title_tr,
    'result_title_en', a.result_title_en,
    'source_url', a.source_url,
    'author', a.author,
    'license', a.license,
    'ai_model', a.ai_model,
    'ai_generated_on', a.ai_generated_on
  )
  from public.image_answers a
  where a.image_id = p_image_id
$$;

-- ---------------------------------------------------------------------------
-- RPC: count_free_game_images
-- ---------------------------------------------------------------------------
create function public.count_free_game_images(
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

  select count(*) into v_count
  from private.free_filter_images(v_filters.era_ids, v_filters.region_id, v_filters.kind);

  return jsonb_build_object(
    'count', v_count,
    'enough', v_count >= private.game_round_count()
  );
end;
$$;

comment on function public.count_free_game_images(text[], text, text) is
  'A3.2 RPC: number of published images matching a Free Play filter -> {count, enough}. No image data.';

-- ---------------------------------------------------------------------------
-- RPC: create_free_game
-- ---------------------------------------------------------------------------
create function public.create_free_game(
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
-- RPC: start_round
-- ---------------------------------------------------------------------------
create function public.start_round(p_game_id uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_uid();
  v_game public.games%rowtype;
  v_last public.rounds%rowtype;
  v_image_id uuid;
  v_round_id uuid;
begin
  select g.* into v_game
  from public.games g
  where g.id = p_game_id and g.user_id = v_uid
  for update;
  if not found then
    perform private.raise_error('P0002', 'game_not_found');
  end if;
  if v_game.status <> 'in_progress' then
    perform private.raise_error('55000', 'game_finished');
  end if;

  select r.* into v_last
  from public.rounds r
  where r.game_id = v_game.id
  order by r.round_number desc
  limit 1
  for update;

  if found and not exists (select 1 from public.guesses gs where gs.round_id = v_last.id) then
    if private.round_is_open(v_last.deadline_at) then
      -- Page reload / second call: the same round again, nothing new.
      return jsonb_build_object(
        'game', private.game_view(v_game.id),
        'round', private.round_view(v_last.id, true)
      );
    end if;
    -- Abandoned timed round: close it with 0 points first.
    perform private.close_round_timed_out(v_last.id);
    select g.* into v_game from public.games g where g.id = v_game.id;
    if v_game.status <> 'in_progress' then
      -- That was the last round: the game is over. Not an error, otherwise
      -- the closing above would be rolled back.
      return jsonb_build_object('game', private.game_view(v_game.id), 'round', null);
    end if;
  end if;

  if coalesce(v_last.round_number, 0) >= private.game_round_count() then
    perform private.raise_error('55000', 'game_finished');
  end if;

  v_image_id := private.pick_image(v_game.id, v_uid);

  insert into public.rounds (game_id, round_number, image_id, started_at, deadline_at)
  values (
    v_game.id,
    coalesce(v_last.round_number, 0) + 1,
    v_image_id,
    now(),
    case
      when v_game.round_time_limit_seconds is null then null
      else now() + make_interval(secs => v_game.round_time_limit_seconds)
    end
  )
  returning id into v_round_id;

  return jsonb_build_object(
    'game', private.game_view(v_game.id),
    'round', private.round_view(v_round_id, false)
  );
end;
$$;

comment on function public.start_round(uuid) is
  'A3.2 RPC: starts the next round of an own game, or returns the open one; closes an expired round with 0 points.';

-- ---------------------------------------------------------------------------
-- RPC: reveal_hint
-- ---------------------------------------------------------------------------
create function public.reveal_hint(p_round_id uuid)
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
  v_position integer;
  v_hint jsonb;
begin
  v_round := private.lock_owned_round(p_round_id, v_uid);

  select g.status into v_status from public.games g where g.id = v_round.game_id;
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
  'A3.2 RPC: reveals the next hint (1 -> 2 -> 3) of an own open round; returns only that hint.';

-- ---------------------------------------------------------------------------
-- RPC: submit_guess
-- ---------------------------------------------------------------------------
create function public.submit_guess(
  p_round_id uuid,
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
  v_uid uuid := private.require_uid();
  v_round public.rounds%rowtype;
  v_game public.games%rowtype;
  v_answer public.image_answers%rowtype;
  v_all_null boolean := p_year is null and p_lat is null and p_lng is null;
  v_timed_out boolean;
  v_scale double precision;
  v_score record;
  -- Response values; stay at "no score" for a timed-out round.
  v_year_score integer := 0;
  v_location_score integer := 0;
  v_round_score integer := 0;
  v_year_error integer := null;
  v_distance_km double precision := null;
  v_answer_json jsonb;
begin
  v_round := private.lock_owned_round(p_round_id, v_uid);
  select g.* into v_game from public.games g where g.id = v_round.game_id;

  if v_game.status <> 'in_progress' then
    perform private.raise_error('55000', 'game_finished');
  end if;
  if exists (select 1 from public.guesses gs where gs.round_id = v_round.id) then
    perform private.raise_error('55000', 'round_already_guessed');
  end if;

  -- Input. An empty guess is the client's "time is up" call and is accepted
  -- only after the deadline; any other guess must be complete and in range.
  if v_all_null then
    if v_round.deadline_at is null or now() <= v_round.deadline_at then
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

  v_scale := coalesce(
    (select rg.scoring_scale_km from public.regions rg where rg.id = v_game.filter_region_id),
    private.world_scoring_scale_km()
  );
  v_timed_out := v_all_null or not private.round_is_open(v_round.deadline_at);

  if v_timed_out then
    perform private.close_round_timed_out(v_round.id);
  else
    select a.* into v_answer from public.image_answers a where a.image_id = v_round.image_id;
    if not found then
      perform private.raise_error('55000', 'round_unavailable');
    end if;

    select * into v_score
    from private.score_round_with_scale(
      v_answer.year_min, v_answer.year_max, v_answer.lat, v_answer.lng, v_answer.acceptance_radius_km,
      p_year, p_lat, p_lng, v_round.hints_revealed, v_scale
    );

    begin
      insert into public.guesses
        (round_id, guessed_year, guessed_lat, guessed_lng, hints_used,
         year_score, location_score, distance_km, timed_out)
      values
        (v_round.id, p_year, p_lat, p_lng, v_round.hints_revealed,
         v_score.year_score, v_score.location_score, v_score.distance_km, false);
    exception when unique_violation then
      perform private.raise_error('55000', 'round_already_guessed');
    end;

    perform private.apply_round_result(v_round.game_id, v_round.round_number);

    v_year_score := v_score.year_score;
    v_location_score := v_score.location_score;
    v_round_score := v_score.total_score;
    v_year_error := v_score.year_error;
    v_distance_km := v_score.distance_km;
  end if;

  -- The guess row exists now: the answer may be shown.
  v_answer_json := private.answer_view(v_round.image_id);

  return jsonb_build_object(
    'round_id', v_round.id,
    'round_number', v_round.round_number,
    'timed_out', v_timed_out,
    'guess', jsonb_build_object(
      'year', case when v_timed_out then null else p_year end,
      'lat', case when v_timed_out then null else p_lat end,
      'lng', case when v_timed_out then null else p_lng end
    ),
    'score', jsonb_build_object(
      'year_score', v_year_score,
      'location_score', v_location_score,
      -- Nominal 500 per hint, as private.score_round_with_scale / guesses.round_score.
      'hint_penalty', 500 * v_round.hints_revealed,
      'round_score', v_round_score,
      'year_error', v_year_error,
      'distance_km', v_distance_km,
      'distance_scale_km', v_scale
    ),
    'answer', v_answer_json,
    'game', private.game_view(v_round.game_id)
  );
end;
$$;

comment on function public.submit_guess(uuid, integer, double precision, double precision) is
  'A3.2 RPC: the single guess of an own round; scores it on the server (late = timed out, 0 points) and reveals the answer.';

-- ---------------------------------------------------------------------------
-- Privileges
-- ---------------------------------------------------------------------------
-- Private helpers: nobody but the owner.
revoke all on function private.game_round_count() from public, anon, authenticated, service_role;
revoke all on function private.max_hints() from public, anon, authenticated, service_role;
revoke all on function private.guess_grace() from public, anon, authenticated, service_role;
revoke all on function private.raise_error(text, text) from public, anon, authenticated, service_role;
revoke all on function private.require_uid() from public, anon, authenticated, service_role;
revoke all on function private.round_is_open(timestamptz) from public, anon, authenticated, service_role;
revoke all on function private.validate_free_filters(text[], text, text)
  from public, anon, authenticated, service_role;
revoke all on function private.free_filter_images(text[], text, public.image_kind)
  from public, anon, authenticated, service_role;
revoke all on function private.pick_image(uuid, uuid) from public, anon, authenticated, service_role;
revoke all on function private.lock_owned_round(uuid, uuid) from public, anon, authenticated, service_role;
revoke all on function private.apply_round_result(uuid, integer) from public, anon, authenticated, service_role;
revoke all on function private.close_round_timed_out(uuid) from public, anon, authenticated, service_role;
revoke all on function private.game_view(uuid) from public, anon, authenticated, service_role;
revoke all on function private.hint_view(uuid, integer) from public, anon, authenticated, service_role;
revoke all on function private.round_view(uuid, boolean) from public, anon, authenticated, service_role;
revoke all on function private.answer_view(uuid) from public, anon, authenticated, service_role;

-- Public RPCs: authenticated only. service_role is revoked on purpose: the
-- RPCs act for auth.uid() and a service call has no player.
revoke all on function public.count_free_game_images(text[], text, text)
  from public, anon, authenticated, service_role;
revoke all on function public.create_free_game(text[], text, text, integer)
  from public, anon, authenticated, service_role;
revoke all on function public.start_round(uuid)
  from public, anon, authenticated, service_role;
revoke all on function public.reveal_hint(uuid)
  from public, anon, authenticated, service_role;
revoke all on function public.submit_guess(uuid, integer, double precision, double precision)
  from public, anon, authenticated, service_role;

grant execute on function public.count_free_game_images(text[], text, text) to authenticated;
grant execute on function public.create_free_game(text[], text, text, integer) to authenticated;
grant execute on function public.start_round(uuid) to authenticated;
grant execute on function public.reveal_hint(uuid) to authenticated;
grant execute on function public.submit_guess(uuid, integer, double precision, double precision) to authenticated;
