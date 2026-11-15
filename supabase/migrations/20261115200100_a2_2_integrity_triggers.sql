-- A2.2 cross-table integrity rules, enforced with constraint triggers.
--
-- All rules are DEFERRABLE INITIALLY DEFERRED: they are checked at COMMIT, so
-- a writer may build a valid state in several statements of one transaction
-- (e.g. insert a published image, its answer and its hints). Separate REST
-- requests are separate transactions and therefore cannot do that.
--
-- Rules (every violation raises SQLSTATE 23514 check_violation):
--   1. A published image has an image_answers row and hints 1, 2 and 3.
--      This also blocks deleting the answer or a hint of a published image.
--   2. daily_challenge_images may only reference published images.
--   3. Every daily challenge has exactly 5 images.
--   4. An image used by a daily challenge dated today (UTC) or later cannot
--      leave 'published'. Images of past challenges can (e.g. takedown).
--   5. game_era_filters rows exist only for free-mode games (also when a
--      game's mode is changed afterwards).
--
-- Concurrency: each check locks the parent row FOR SHARE before reading
-- children. Two concurrent transactions that each look valid on their own
-- (publish vs. delete a hint, unpublish vs. add to a daily, ...) are thereby
-- serialized on that row; under READ COMMITTED the later check sees the
-- other's committed change and fails.
--
-- All functions: private schema, SECURITY DEFINER (they must see every row
-- regardless of RLS and be able to take row locks), search_path = '',
-- EXECUTE revoked from everyone.

-- ---------------------------------------------------------------------------
-- Rule 1: publish completeness
-- ---------------------------------------------------------------------------
create function private.assert_image_publishable(p_image_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_status public.image_status;
  v_has_answer boolean;
  v_hint_count integer;
begin
  select i.status into v_status
  from public.images i
  where i.id = p_image_id
  for share;

  -- Image deleted (children cascade) or not published: nothing to enforce.
  if not found or v_status <> 'published' then
    return;
  end if;

  select exists (select 1 from public.image_answers a where a.image_id = p_image_id)
  into v_has_answer;

  select count(*) into v_hint_count
  from public.image_hints h
  where h.image_id = p_image_id
    and h.position between 1 and 3;

  if not v_has_answer or v_hint_count <> 3 then
    raise exception using
      errcode = '23514',
      message = format(
        'image %s cannot be published: answer row %s, %s of 3 hints',
        p_image_id,
        case when v_has_answer then 'present' else 'missing' end,
        v_hint_count
      ),
      hint = 'A published image needs an image_answers row and hints 1, 2 and 3.';
  end if;
end;
$$;

create function private.images_check_publishable()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform private.assert_image_publishable(new.id);
  return null;
end;
$$;

-- Shared by image_answers and image_hints (both have image_id).
create function private.image_children_check_publishable()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform private.assert_image_publishable(old.image_id);
  return null;
end;
$$;

create constraint trigger images_publish_complete
  after insert or update on public.images
  deferrable initially deferred
  for each row
  when (new.status = 'published')
  execute function private.images_check_publishable();

create constraint trigger image_answers_keep_published_complete
  after delete or update of image_id on public.image_answers
  deferrable initially deferred
  for each row
  execute function private.image_children_check_publishable();

create constraint trigger image_hints_keep_published_complete
  after delete or update of image_id, position on public.image_hints
  deferrable initially deferred
  for each row
  execute function private.image_children_check_publishable();

-- ---------------------------------------------------------------------------
-- Rule 2: daily challenges only use published images
-- ---------------------------------------------------------------------------
create function private.daily_challenge_images_check_published()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_status public.image_status;
  v_image_found boolean;
begin
  select i.status into v_status
  from public.images i
  where i.id = new.image_id
  for share;
  v_image_found := found;

  -- Row removed or changed again later in the transaction: that change has
  -- its own trigger event.
  if not exists (
    select 1 from public.daily_challenge_images d
    where d.challenge_date = new.challenge_date and d.image_id = new.image_id
  ) then
    return null;
  end if;

  if v_image_found and v_status <> 'published' then
    raise exception using
      errcode = '23514',
      message = format(
        'daily challenge %s cannot use image %s: image status is %s',
        new.challenge_date, new.image_id, v_status
      ),
      hint = 'Only published images can be added to a daily challenge.';
  end if;
  return null;
end;
$$;

create constraint trigger daily_challenge_images_published_only
  after insert or update of image_id on public.daily_challenge_images
  deferrable initially deferred
  for each row
  execute function private.daily_challenge_images_check_published();

-- ---------------------------------------------------------------------------
-- Rule 3: exactly five images per daily challenge
-- ---------------------------------------------------------------------------
create function private.assert_daily_challenge_has_five(p_date date)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_count integer;
begin
  perform 1
  from public.daily_challenges c
  where c.challenge_date = p_date
  for share;

  -- Challenge deleted (its images cascade): nothing to enforce.
  if not found then
    return;
  end if;

  select count(*) into v_count
  from public.daily_challenge_images d
  where d.challenge_date = p_date;

  if v_count <> 5 then
    raise exception using
      errcode = '23514',
      message = format('daily challenge %s has %s images, exactly 5 required', p_date, v_count),
      hint = 'Create or edit a daily challenge and its 5 images in one transaction.';
  end if;
end;
$$;

create function private.daily_challenges_check_five()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform private.assert_daily_challenge_has_five(new.challenge_date);
  return null;
end;
$$;

create function private.daily_challenge_images_check_five()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_op in ('DELETE', 'UPDATE') then
    perform private.assert_daily_challenge_has_five(old.challenge_date);
  end if;
  if tg_op in ('INSERT', 'UPDATE') then
    perform private.assert_daily_challenge_has_five(new.challenge_date);
  end if;
  return null;
end;
$$;

create constraint trigger daily_challenges_has_five_images
  after insert on public.daily_challenges
  deferrable initially deferred
  for each row
  execute function private.daily_challenges_check_five();

create constraint trigger daily_challenge_images_keep_five
  after insert or delete or update of challenge_date on public.daily_challenge_images
  deferrable initially deferred
  for each row
  execute function private.daily_challenge_images_check_five();

-- ---------------------------------------------------------------------------
-- Rule 4: images of today's / upcoming daily challenges stay published
-- ---------------------------------------------------------------------------
create function private.images_check_daily_unpublish()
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

  -- UTC date, independent of the session's TimeZone setting.
  select min(d.challenge_date) into v_date
  from public.daily_challenge_images d
  where d.image_id = new.id
    and d.challenge_date >= (now() at time zone 'utc')::date;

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

create constraint trigger images_daily_keeps_published
  after update of status on public.images
  deferrable initially deferred
  for each row
  when (old.status = 'published' and new.status <> 'published')
  execute function private.images_check_daily_unpublish();

-- ---------------------------------------------------------------------------
-- Rule 5: era filters only for free-mode games
-- ---------------------------------------------------------------------------
create function private.assert_game_era_filters_valid(p_game_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_mode public.game_mode;
begin
  select g.mode into v_mode
  from public.games g
  where g.id = p_game_id
  for share;

  if not found or v_mode = 'free' then
    return;
  end if;

  if exists (select 1 from public.game_era_filters f where f.game_id = p_game_id) then
    raise exception using
      errcode = '23514',
      message = format('game %s is a %s game and cannot have era filters', p_game_id, v_mode),
      hint = 'Era filters exist only for Free Play (mode = free).';
  end if;
end;
$$;

create function private.game_era_filters_check_free()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform private.assert_game_era_filters_valid(new.game_id);
  return null;
end;
$$;

create function private.games_check_era_filters()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform private.assert_game_era_filters_valid(new.id);
  return null;
end;
$$;

create constraint trigger game_era_filters_free_only
  after insert or update of game_id on public.game_era_filters
  deferrable initially deferred
  for each row
  execute function private.game_era_filters_check_free();

create constraint trigger games_mode_keeps_era_filters_valid
  after update of mode on public.games
  deferrable initially deferred
  for each row
  execute function private.games_check_era_filters();

-- ---------------------------------------------------------------------------
-- Nobody may execute these functions directly.
-- ---------------------------------------------------------------------------
revoke all on function private.assert_image_publishable(uuid)
  from public, anon, authenticated, service_role;
revoke all on function private.images_check_publishable()
  from public, anon, authenticated, service_role;
revoke all on function private.image_children_check_publishable()
  from public, anon, authenticated, service_role;
revoke all on function private.daily_challenge_images_check_published()
  from public, anon, authenticated, service_role;
revoke all on function private.assert_daily_challenge_has_five(date)
  from public, anon, authenticated, service_role;
revoke all on function private.daily_challenges_check_five()
  from public, anon, authenticated, service_role;
revoke all on function private.daily_challenge_images_check_five()
  from public, anon, authenticated, service_role;
revoke all on function private.images_check_daily_unpublish()
  from public, anon, authenticated, service_role;
revoke all on function private.assert_game_era_filters_valid(uuid)
  from public, anon, authenticated, service_role;
revoke all on function private.game_era_filters_check_free()
  from public, anon, authenticated, service_role;
revoke all on function private.games_check_era_filters()
  from public, anon, authenticated, service_role;

comment on function private.assert_image_publishable(uuid) is
  'Raises 23514 if the image is published without an answer row and hints 1-3.';
comment on function private.assert_daily_challenge_has_five(date) is
  'Raises 23514 if an existing daily challenge does not have exactly 5 images.';
comment on function private.assert_game_era_filters_valid(uuid) is
  'Raises 23514 if a non-free game has era filter rows.';
