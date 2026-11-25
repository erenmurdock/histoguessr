-- A11.1 + A11.2: keep the round result across a page reload, show every hint
-- and the story of a closed round.
--
-- What changes:
--   * private.closed_round_extras(round_id, uid): {hints:[all 1-3 cards],
--     story:{story_tr, story_en, story_source_url} | null}. THE GATE: returns
--     null unless the round belongs to a game of p_uid AND its guess row
--     exists (guessed or closed as timed out). The only player path that reads
--     image_hints beyond the revealed ones and the story columns.
--   * private.round_result_view(round_id, uid): the submit_guess response
--     shape rebuilt from the STORED rows (guesses, image_answers, regions),
--     same gate (null otherwise).
--   * public.submit_guess: the response gets two more keys, hints and story
--     (closed_round_extras, after the guess row is written). The body is the
--     A3.2 body; only the returned object differs. Old clients ignore the keys.
--   * public.resume_game(game_id): NEW. The page-load entry point. Returns the
--     state of the caller's game: abandoned / completed / no_round / open
--     (the open round, no answer) / result (the last round is closed: its
--     result). An expired open round is closed with 0 points first (as
--     start_round does), then returned as result.
--   * public.get_game_summary: every round gets a story key (completed games
--     only, as before; read through closed_round_extras).
--
-- Rules (CLAUDE.md "Mimari ve güvenlik kuralları"):
--   * answer, hints and story only for a closed round (guess row exists) of
--     the caller's own game; never for an open round, never for someone else
--   * resume_game checks ownership (games.user_id = auth.uid()) BEFORE any
--     helper is called; the helpers check it again (second line of defence)
--   * an abandoned game returns no round data at all
--   * the Daily Challenge: reveal_hint keeps hints_disabled during the round;
--     after the round the hints are shown like in Free Play (user decision)
--   * ai_prompt, internal_title, theme_tags, source_name never returned
--
-- Public RPC count: 22 -> 23. Errors (message = fixed code):
--   42501 not_authenticated, P0002 game_not_found.

-- ---------------------------------------------------------------------------
-- Private helpers
-- ---------------------------------------------------------------------------
create function private.closed_round_extras(p_round_id uuid, p_uid uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  -- Gate: own game AND the round is closed (a guess row exists).
  select jsonb_build_object(
    'hints', coalesce(
      (
        select jsonb_agg(
          jsonb_build_object(
            'position', h.position,
            'title_tr', h.title_tr,
            'title_en', h.title_en,
            'body_tr', h.body_tr,
            'body_en', h.body_en
          )
          order by h.position
        )
        from public.image_hints h
        where h.image_id = r.image_id
      ),
      '[]'::jsonb
    ),
    'story', (
      select case
        when a.story_tr is null then null
        else jsonb_build_object(
          'story_tr', a.story_tr,
          'story_en', a.story_en,
          'story_source_url', a.story_source_url
        )
      end
      from public.image_answers a
      where a.image_id = r.image_id
    )
  )
  from public.rounds r
  join public.games g on g.id = r.game_id
  where r.id = p_round_id
    and p_uid is not null
    and g.user_id = p_uid
    and exists (select 1 from public.guesses gs where gs.round_id = r.id)
$$;

comment on function private.closed_round_extras(uuid, uuid) is
  'A11.1: all hints + story of a CLOSED round (guess row exists) of a game of p_uid; null otherwise.';

create function private.round_result_view(p_round_id uuid, p_uid uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  -- Gate: own game AND the round is closed (inner join on guesses).
  -- Scores, penalty basis, distance and the echoed guess are the stored
  -- values; year_error and distance_scale_km are derived the same way as in
  -- submit_guess (tests prove equality with its response).
  select jsonb_build_object(
    'round_id', r.id,
    'round_number', r.round_number,
    'timed_out', gs.timed_out,
    'guess', jsonb_build_object(
      'year', gs.guessed_year,
      'lat', gs.guessed_lat,
      'lng', gs.guessed_lng
    ),
    'score', jsonb_build_object(
      'year_score', gs.year_score,
      'location_score', gs.location_score,
      'hint_penalty', 500 * gs.hints_used,
      'round_score', gs.round_score,
      'year_error', case
        when gs.timed_out or gs.guessed_year is null then null
        else greatest(a.year_min - gs.guessed_year, gs.guessed_year - a.year_max, 0)
      end,
      'distance_km', gs.distance_km,
      'distance_scale_km', coalesce(
        (select rg.scoring_scale_km from public.regions rg where rg.id = g.filter_region_id),
        private.world_scoring_scale_km()
      )
    ),
    'answer', private.answer_view(r.image_id),
    'game', private.game_view(g.id)
  ) || private.closed_round_extras(r.id, p_uid)
  from public.rounds r
  join public.games g on g.id = r.game_id
  join public.guesses gs on gs.round_id = r.id
  left join public.image_answers a on a.image_id = r.image_id
  where r.id = p_round_id
    and p_uid is not null
    and g.user_id = p_uid
$$;

comment on function private.round_result_view(uuid, uuid) is
  'A11.1: the submit_guess response of a CLOSED round of a game of p_uid, rebuilt from the stored rows; null otherwise.';

-- ---------------------------------------------------------------------------
-- submit_guess: the A3.2 body; the response also carries hints and story.
-- ---------------------------------------------------------------------------
create or replace function public.submit_guess(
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
  -- A11.1: the round is closed and owned by the caller: all hints + story.
  ) || coalesce(private.closed_round_extras(v_round.id, v_uid), '{"hints": [], "story": null}'::jsonb);
end;
$$;

comment on function public.submit_guess(uuid, integer, double precision, double precision) is
  'A3.2 RPC (A11.1: + hints, story): the single guess of an own round; scores it on the server (late = timed out, 0 points) and reveals the answer.';

-- ---------------------------------------------------------------------------
-- RPC: resume_game
-- ---------------------------------------------------------------------------
create function public.resume_game(p_game_id uuid)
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
begin
  -- Ownership first: nothing else is read for a foreign or missing game.
  select g.* into v_game
  from public.games g
  where g.id = p_game_id and g.user_id = v_uid
  for update;
  if not found then
    perform private.raise_error('P0002', 'game_not_found');
  end if;

  if v_game.status = 'abandoned' then
    return jsonb_build_object('state', 'abandoned', 'game', private.game_view(v_game.id));
  end if;
  if v_game.status = 'completed' then
    -- The Game Over view reads get_game_summary.
    return jsonb_build_object('state', 'completed', 'game', private.game_view(v_game.id));
  end if;

  select r.* into v_last
  from public.rounds r
  where r.game_id = v_game.id
  order by r.round_number desc
  limit 1
  for update;

  if not found then
    return jsonb_build_object('state', 'no_round', 'game', private.game_view(v_game.id));
  end if;

  if not exists (select 1 from public.guesses gs where gs.round_id = v_last.id) then
    if private.round_is_open(v_last.deadline_at) then
      -- Open round: the image and the revealed hints only, no answer.
      return jsonb_build_object(
        'state', 'open',
        'game', private.game_view(v_game.id),
        'round', private.round_view(v_last.id, true)
      );
    end if;
    -- Expired round: close it with 0 points (as start_round does); the
    -- player has not seen this result yet, so it is returned below.
    perform private.close_round_timed_out(v_last.id);
  end if;

  -- The last round is closed (guess row exists) and belongs to v_uid.
  return jsonb_build_object(
    'state', 'result',
    'game', private.game_view(v_game.id),
    'round', private.round_view(v_last.id, true),
    'result', private.round_result_view(v_last.id, v_uid)
  );
end;
$$;

comment on function public.resume_game(uuid) is
  'A11.1 RPC: state of an own game for a page load: abandoned | completed | no_round | open (no answer) | result (the closed last round). Closes an expired round with 0 points.';

-- ---------------------------------------------------------------------------
-- get_game_summary: the A5.5 body; every round also carries its story.
-- ---------------------------------------------------------------------------
create or replace function public.get_game_summary(p_game_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_uid();
  v_game public.games%rowtype;
begin
  select g.* into v_game
  from public.games g
  where g.id = p_game_id and g.user_id = v_uid;
  if not found then
    perform private.raise_error('P0002', 'game_not_found');
  end if;

  -- No answer data before the game is over.
  if v_game.status <> 'completed' then
    perform private.raise_error('55000', 'game_not_finished');
  end if;

  return jsonb_build_object(
    'game', jsonb_build_object(
      'game_id', v_game.id,
      'mode', v_game.mode,
      'daily_date', v_game.daily_date,
      'filter_region_id', v_game.filter_region_id,
      'filter_kind', v_game.filter_kind,
      'total_score', v_game.total_score,
      'round_count', private.game_round_count(),
      'finished_at', v_game.finished_at
    ),
    'rounds', coalesce((
      select jsonb_agg(
        jsonb_build_object(
          'round_number', r.round_number,
          'image', jsonb_build_object(
            'storage_key', i.storage_key,
            'kind', i.kind,
            'width', i.width,
            'height', i.height
          ),
          'answer', jsonb_build_object(
            'year_min', a.year_min,
            'year_max', a.year_max,
            'lat', a.lat,
            'lng', a.lng,
            'location_label_tr', a.location_label_tr,
            'location_label_en', a.location_label_en,
            'result_title_tr', a.result_title_tr,
            'result_title_en', a.result_title_en
          ),
          'guess', case
            when gs.guessed_year is null then null
            else jsonb_build_object(
              'year', gs.guessed_year,
              'lat', gs.guessed_lat,
              'lng', gs.guessed_lng
            )
          end,
          'timed_out', coalesce(gs.timed_out, true),
          'score', jsonb_build_object(
            'year_score', coalesce(gs.year_score, 0),
            'location_score', coalesce(gs.location_score, 0),
            'hint_penalty', 500 * coalesce(gs.hints_used, 0),
            'round_score', coalesce(gs.round_score, 0),
            'year_error', case
              when gs.guessed_year is null then null
              else greatest(a.year_min - gs.guessed_year, gs.guessed_year - a.year_max, 0)
            end,
            'distance_km', gs.distance_km
          ),
          -- A11.2: the story of the (closed) round; null without one.
          'story', private.closed_round_extras(r.id, v_uid) -> 'story'
        )
        order by r.round_number
      )
      from public.rounds r
      join public.images i on i.id = r.image_id
      join public.image_answers a on a.image_id = r.image_id
      left join public.guesses gs on gs.round_id = r.id
      where r.game_id = v_game.id
    ), '[]'::jsonb)
  );
end;
$$;

comment on function public.get_game_summary(uuid) is
  'A5.5 RPC (A11.2: + story per round): the finished game of auth.uid() round by round (image key, answer, guess, scores). 55000 game_not_finished before the game is completed; no answer data then.';

-- ---------------------------------------------------------------------------
-- Privileges
-- ---------------------------------------------------------------------------
revoke all on function private.closed_round_extras(uuid, uuid) from public, anon, authenticated, service_role;
revoke all on function private.round_result_view(uuid, uuid) from public, anon, authenticated, service_role;

revoke all on function public.resume_game(uuid) from public, anon, authenticated, service_role;
grant execute on function public.resume_game(uuid) to authenticated;

-- create or replace keeps the ACL; restated so the intent is visible here.
revoke all on function public.submit_guess(uuid, integer, double precision, double precision)
  from public, anon, authenticated, service_role;
grant execute on function public.submit_guess(uuid, integer, double precision, double precision) to authenticated;
revoke all on function public.get_game_summary(uuid) from public, anon, authenticated, service_role;
grant execute on function public.get_game_summary(uuid) to authenticated;
