-- A7.3 profile: overview, data export and account deletion RPCs, plus a
-- display-name control-character rule.
--
--   * get_profile_overview() / export_my_data() / delete_my_account(text):
--     permanent accounts only (auth.users.is_anonymous read from the TABLE,
--     never from a JWT claim), always about auth.uid() and nothing else.
--   * Overview counts only COMPLETED games and returns no answer data.
--     The export includes round answers ONLY for completed games.
--   * delete_my_account needs the constant confirmation 'DELETE', a sign-in
--     within the last 15 minutes and no admin role; it then deletes the
--     auth.users row. Everything else follows by ON DELETE CASCADE / SET NULL
--     (profiles -> games -> rounds -> guesses, game_era_filters, user_roles,
--     private.merge_tickets, auth identities / sessions).
-- No client table access is added.

do $$
begin
  if not has_table_privilege('postgres', 'auth.users', 'DELETE') then
    raise exception 'A7.3 needs DELETE on auth.users for the migration owner (use an Edge Function instead)';
  end if;
end;
$$;

-- ---------------------------------------------------------------------------
-- Display name: no control characters (existing rows are not re-checked)
-- ---------------------------------------------------------------------------
alter table public.profiles
  add constraint profiles_display_name_no_control
  -- The pattern is built with chr() so no regex "backslash-u" escape has to be
  -- understood: ASCII/C0 controls and DEL via [:cntrl:], C1 controls
  -- U+0080-U+009F, line separator U+2028, paragraph separator U+2029.
  check (
    display_name is null
    or display_name !~ ('[[:cntrl:]' || chr(128) || '-' || chr(159) || chr(8232) || chr(8233) || ']')
  )
  not valid;

-- ---------------------------------------------------------------------------
-- merge_tickets: a deleted claimer must not block account deletion.
-- A7.2 required (used_at is null) = (used_by is null), but used_by is
-- ON DELETE SET NULL: deleting the account that claimed a ticket would set
-- used_by to null while used_at stays, violate that CHECK and abort the whole
-- deletion. A ticket that was used stays used; only "used_by without used_at"
-- is still impossible.
-- ---------------------------------------------------------------------------
alter table private.merge_tickets drop constraint merge_tickets_used_together;
alter table private.merge_tickets
  add constraint merge_tickets_used_consistent
  check (used_by is null or used_at is not null);

-- ---------------------------------------------------------------------------
-- private.require_permanent_uid(): the caller, who must be a permanent account
-- ---------------------------------------------------------------------------
create function private.require_permanent_uid()
returns uuid
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_uid();
  v_anon boolean;
begin
  select u.is_anonymous into v_anon from auth.users u where u.id = v_uid;
  if v_anon is distinct from false then
    perform private.raise_error('55000', 'not_permanent');
  end if;
  return v_uid;
end;
$$;

revoke all on function private.require_permanent_uid() from public, anon, authenticated, service_role;

-- ---------------------------------------------------------------------------
-- public.get_profile_overview()
-- ---------------------------------------------------------------------------
create function public.get_profile_overview()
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
  select jsonb_build_object('display_name', p.display_name, 'created_at', p.created_at)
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

comment on function public.get_profile_overview() is
  'A7.3 RPC: profile numbers of the calling permanent account (completed games only, no answer data).';

-- ---------------------------------------------------------------------------
-- public.export_my_data()
-- ---------------------------------------------------------------------------
create function public.export_my_data()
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

  select jsonb_build_object('display_name', p.display_name, 'locale', p.locale, 'created_at', p.created_at)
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

comment on function public.export_my_data() is
  'A7.3 RPC: everything stored about the calling permanent account; round answers only for completed games.';

-- ---------------------------------------------------------------------------
-- public.delete_my_account(p_confirm)
-- ---------------------------------------------------------------------------
create function public.delete_my_account(p_confirm text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_permanent_uid();
  v_last timestamptz;
begin
  if p_confirm is distinct from 'DELETE' then
    perform private.raise_error('22023', 'confirm_mismatch');
  end if;

  if exists (select 1 from public.user_roles ur where ur.user_id = v_uid and ur.role = 'admin') then
    perform private.raise_error('55000', 'admin_account');
  end if;

  select u.last_sign_in_at into v_last from auth.users u where u.id = v_uid;
  if v_last is null or v_last < now() - interval '15 minutes' then
    perform private.raise_error('55000', 'reauth_required');
  end if;

  -- Same lock the game RPCs take: no game write slips in while deleting.
  perform 1 from public.profiles p where p.user_id = v_uid for no key update;

  delete from auth.users u where u.id = v_uid;
end;
$$;

comment on function public.delete_my_account(text) is
  'A7.3 RPC: deletes the calling permanent account and, by cascade, all of its data (needs confirmation DELETE, a sign-in within 15 minutes, no admin role).';

-- ---------------------------------------------------------------------------
-- Privileges (explicit, service_role included)
-- ---------------------------------------------------------------------------
revoke all on function public.get_profile_overview() from public, anon, authenticated, service_role;
revoke all on function public.export_my_data() from public, anon, authenticated, service_role;
revoke all on function public.delete_my_account(text) from public, anon, authenticated, service_role;
grant execute on function public.get_profile_overview() to authenticated;
grant execute on function public.export_my_data() to authenticated;
grant execute on function public.delete_my_account(text) to authenticated;
