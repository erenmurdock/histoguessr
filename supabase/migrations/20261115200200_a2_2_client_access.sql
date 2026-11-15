-- A2.2 client access: grants and RLS policies for the authenticated role.
--
-- Players always have a session (guests use Supabase anonymous sign-in), so
-- they are always "authenticated". "anon" gets nothing. Clients never write
-- game data: games, rounds, hints and guesses are written by Edge Functions
-- (service_role, A3). Admin policies come in A8.1.
--
-- Access matrix (authenticated):
--   profiles            SELECT own row; UPDATE own row, columns display_name and locale only
--   user_roles          SELECT own rows
--   eras, regions       SELECT all rows
--   games               SELECT own games
--   game_era_filters    SELECT rows of own games
--   rounds              SELECT rows of own games
--   guesses             SELECT rows of own games
--   images, image_answers, image_hints, daily_challenges, daily_challenge_images:
--                       no grant, no policy (queries fail with 42501)
--
-- auth.uid() / auth.jwt() are wrapped in (select ...) so they are evaluated
-- once per statement (initPlan), not once per row.

-- ---------------------------------------------------------------------------
-- Grants
-- ---------------------------------------------------------------------------
grant select on table public.profiles to authenticated;
-- Column-level: user_id, created_at, updated_at can never be set by a client.
-- (updated_at is written by the BEFORE UPDATE trigger, which is not subject
-- to column privileges.)
grant update (display_name, locale) on table public.profiles to authenticated;

grant select on table public.user_roles to authenticated;
grant select on table public.eras to authenticated;
grant select on table public.regions to authenticated;
grant select on table public.games to authenticated;
grant select on table public.game_era_filters to authenticated;
grant select on table public.rounds to authenticated;
grant select on table public.guesses to authenticated;

-- ---------------------------------------------------------------------------
-- profiles
-- ---------------------------------------------------------------------------
create policy profiles_select_own
  on public.profiles
  as permissive
  for select
  to authenticated
  using (user_id = (select auth.uid()));

-- Guests (anonymous sign-in, JWT claim is_anonymous = true) may change their
-- locale but cannot set a display name; they get one after upgrading to a
-- permanent account.
create policy profiles_update_own
  on public.profiles
  as permissive
  for update
  to authenticated
  using (user_id = (select auth.uid()))
  with check (
    user_id = (select auth.uid())
    and (
      display_name is null
      or coalesce(((select auth.jwt()) ->> 'is_anonymous')::boolean, false) = false
    )
  );

comment on policy profiles_select_own on public.profiles is
  'A user reads only their own profile.';
comment on policy profiles_update_own on public.profiles is
  'A user updates only their own profile (columns limited by grant); guests cannot set display_name.';

-- ---------------------------------------------------------------------------
-- user_roles
-- ---------------------------------------------------------------------------
create policy user_roles_select_own
  on public.user_roles
  as permissive
  for select
  to authenticated
  using (user_id = (select auth.uid()));

comment on policy user_roles_select_own on public.user_roles is
  'A user sees only their own roles. No client writes.';

-- ---------------------------------------------------------------------------
-- eras, regions (filter lists; inactive rows stay visible for game history,
-- the client filters on is_active)
-- ---------------------------------------------------------------------------
create policy eras_select_all
  on public.eras
  as permissive
  for select
  to authenticated
  using (true);

create policy regions_select_all
  on public.regions
  as permissive
  for select
  to authenticated
  using (true);

comment on policy eras_select_all on public.eras is 'Every signed-in user reads the era list.';
comment on policy regions_select_all on public.regions is 'Every signed-in user reads the region list.';

-- ---------------------------------------------------------------------------
-- games and children
-- ---------------------------------------------------------------------------
create policy games_select_own
  on public.games
  as permissive
  for select
  to authenticated
  using (user_id = (select auth.uid()));

create policy game_era_filters_select_own
  on public.game_era_filters
  as permissive
  for select
  to authenticated
  using (
    game_id in (
      select g.id from public.games g where g.user_id = (select auth.uid())
    )
  );

create policy rounds_select_own
  on public.rounds
  as permissive
  for select
  to authenticated
  using (
    game_id in (
      select g.id from public.games g where g.user_id = (select auth.uid())
    )
  );

create policy guesses_select_own
  on public.guesses
  as permissive
  for select
  to authenticated
  using (
    round_id in (
      select r.id
      from public.rounds r
      join public.games g on g.id = r.game_id
      where g.user_id = (select auth.uid())
    )
  );

comment on policy games_select_own on public.games is 'A user reads only their own games.';
comment on policy game_era_filters_select_own on public.game_era_filters is
  'A user reads the era filters of their own games.';
comment on policy rounds_select_own on public.rounds is
  'A user reads the rounds of their own games (image_id only; answers stay secret).';
comment on policy guesses_select_own on public.guesses is
  'A user reads the guesses of their own games.';
