-- A5.5: get_game_summary(game_id) for the Game Over screen.
--
-- Returns the finished game of auth.uid() round by round: image key (thumb),
-- answer (title, year range, location) and the player's guess with the scores
-- the server stored. It is the only way for the client to read this data
-- (images / image_answers stay closed); it works after a page reload and for
-- Free Play and Daily games alike.
--
-- Rules:
--   * own game only; a missing game and someone else's game give the same
--     answer (P0002 game_not_found)
--   * the answer data is returned ONLY when games.status = 'completed'
--     (game_status enum: in_progress | completed | abandoned). Any other
--     status -> 55000 game_not_finished, checked BEFORE any answer is read
--   * ai_prompt, internal_title, source/license, hint texts are never returned
--   * hint_penalty = 500 * guesses.hints_used (nominal, same as round_score)
--   * year_error = distance of the guessed year to [year_min, year_max]
--     (0 inside the range); null when there is no guess
--
-- SECURITY DEFINER, search_path = '', owned by postgres, jsonb, not STRICT,
-- EXECUTE for authenticated only (guests are authenticated through anonymous
-- sign-in). anon, PUBLIC and service_role are revoked explicitly.
--
-- Errors (message = fixed code, no detail/hint):
--   42501 not_authenticated
--   P0002 game_not_found
--   55000 game_not_finished

create function public.get_game_summary(p_game_id uuid)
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
          )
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
  'A5.5 RPC: the finished game of auth.uid() round by round (image key, answer, guess, scores). 55000 game_not_finished before the game is completed; no answer data then.';

revoke all on function public.get_game_summary(uuid) from public, anon, authenticated, service_role;
grant execute on function public.get_game_summary(uuid) to authenticated;
