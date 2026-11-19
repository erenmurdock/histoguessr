-- A7.2 merge tickets: move a guest's games to an existing permanent account.
--
-- Flow: while still a guest, the client calls create_merge_ticket() and keeps
-- the returned token in its own browser storage. After signing in to the
-- existing account it calls claim_merge_ticket(token); the guest's games
-- (rounds / guesses / era filters follow the game row) move to the caller.
--
--   * Only sha256(token) is stored; the plain token exists only in the
--     create_merge_ticket() response.
--   * Single use, 30 minutes, at most 5 valid tickets per guest.
--   * "Anonymous" is read from auth.users, never from a JWT claim.
--   * Every unusable ticket (unknown, malformed, used, expired, own, source no
--     longer anonymous) gives the SAME error: P0002 ticket_invalid.
--   * user_roles and profiles are never moved. A daily game whose date the
--     target already played stays with the guest and is reported.
--   * Open Free Play games that move are marked abandoned (a player has one
--     open Free Play game at a time).
-- No client table access is added.

do $$
begin
  if to_regprocedure('extensions.gen_random_bytes(integer)') is null then
    raise exception 'A7.2 needs extensions.gen_random_bytes (pgcrypto in schema extensions)';
  end if;
end;
$$;

-- ---------------------------------------------------------------------------
-- private.merge_tickets (no client access at all)
-- ---------------------------------------------------------------------------
create table private.merge_tickets (
  id uuid primary key default gen_random_uuid(),
  token_hash bytea not null,
  source_user_id uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null,
  used_at timestamptz,
  used_by uuid references auth.users (id) on delete set null,
  constraint merge_tickets_token_hash_key unique (token_hash),
  constraint merge_tickets_token_hash_len check (octet_length(token_hash) = 32),
  constraint merge_tickets_lifetime check (expires_at = created_at + interval '30 minutes'),
  constraint merge_tickets_used_together check ((used_at is null) = (used_by is null))
);

create index merge_tickets_source_idx on private.merge_tickets (source_user_id);

alter table private.merge_tickets enable row level security;
revoke all on table private.merge_tickets from public, anon, authenticated, service_role;

comment on table private.merge_tickets is
  'A7.2: single-use guest-to-account game transfer tickets (sha256 of the token only).';

-- ---------------------------------------------------------------------------
-- public.create_merge_ticket()
-- ---------------------------------------------------------------------------
create function public.create_merge_ticket()
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_uid();
  v_anon boolean;
  v_valid integer;
  v_token text;
begin
  select u.is_anonymous into v_anon from auth.users u where u.id = v_uid;
  if v_anon is distinct from true then
    perform private.raise_error('55000', 'not_anonymous');
  end if;

  -- Serialises ticket creation of this guest (the count below stays exact).
  perform 1 from public.profiles p where p.user_id = v_uid for no key update;

  delete from private.merge_tickets t
  where t.source_user_id = v_uid
    and (t.expires_at <= now() or t.used_at < now() - interval '30 days');

  select count(*) into v_valid
  from private.merge_tickets t
  where t.source_user_id = v_uid and t.used_at is null and t.expires_at > now();
  if v_valid >= 5 then
    perform private.raise_error('55000', 'too_many_tickets');
  end if;

  v_token := encode(extensions.gen_random_bytes(32), 'hex');
  insert into private.merge_tickets (token_hash, source_user_id, created_at, expires_at)
  values (sha256(convert_to(v_token, 'utf8')), v_uid, now(), now() + interval '30 minutes');

  return v_token;
end;
$$;

comment on function public.create_merge_ticket() is
  'A7.2 RPC: a guest (auth.users.is_anonymous) gets a single-use 30-minute transfer token; only its sha256 is stored.';

-- ---------------------------------------------------------------------------
-- public.claim_merge_ticket(token)
-- ---------------------------------------------------------------------------
create function public.claim_merge_ticket(p_token text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_uid();
  v_anon boolean;
  v_ticket private.merge_tickets%rowtype;
  v_src_anon boolean;
  v_skipped date[];
  v_moved integer;
begin
  select u.is_anonymous into v_anon from auth.users u where u.id = v_uid;
  if v_anon is distinct from false then
    perform private.raise_error('55000', 'not_permanent');
  end if;

  if p_token is null or p_token !~ '^[0-9a-f]{64}$' then
    perform private.raise_error('P0002', 'ticket_invalid');
  end if;

  select * into v_ticket
  from private.merge_tickets t
  where t.token_hash = sha256(convert_to(p_token, 'utf8'))
  for update;

  if not found
     or v_ticket.used_at is not null
     or v_ticket.expires_at <= now()
     or v_ticket.source_user_id = v_uid then
    perform private.raise_error('P0002', 'ticket_invalid');
  end if;

  select u.is_anonymous into v_src_anon from auth.users u where u.id = v_ticket.source_user_id;
  if v_src_anon is distinct from true then
    perform private.raise_error('P0002', 'ticket_invalid');
  end if;

  -- Same lock the game RPCs take; fixed order avoids deadlocks.
  perform 1 from public.profiles p
  where p.user_id in (v_uid, v_ticket.source_user_id)
  order by p.user_id
  for no key update;

  select coalesce(array_agg(g.daily_date order by g.daily_date), '{}') into v_skipped
  from public.games g
  where g.user_id = v_ticket.source_user_id
    and g.mode = 'daily'
    and exists (
      select 1 from public.games t
      where t.user_id = v_uid and t.mode = 'daily' and t.daily_date = g.daily_date
    );

  -- Open Free Play games do not stay open in the target account.
  update public.games g
  set status = 'abandoned', finished_at = now()
  where g.user_id = v_ticket.source_user_id
    and g.mode = 'free' and g.status = 'in_progress';

  with moved as (
    update public.games g
    set user_id = v_uid
    where g.user_id = v_ticket.source_user_id
      and not (g.mode = 'daily' and g.daily_date = any (v_skipped))
    returning g.id
  )
  select count(*) into v_moved from moved;

  update private.merge_tickets t
  set used_at = now(), used_by = v_uid
  where t.id = v_ticket.id;

  return jsonb_build_object(
    'moved_games', v_moved,
    'skipped_daily_dates', to_jsonb(v_skipped)
  );
end;
$$;

comment on function public.claim_merge_ticket(text) is
  'A7.2 RPC: a permanent account claims a guest ticket; the guest''s games move to auth.uid() (conflicting daily dates stay and are listed).';

-- ---------------------------------------------------------------------------
-- Privileges (explicit, service_role included)
-- ---------------------------------------------------------------------------
revoke all on function public.create_merge_ticket() from public, anon, authenticated, service_role;
revoke all on function public.claim_merge_ticket(text) from public, anon, authenticated, service_role;
grant execute on function public.create_merge_ticket() to authenticated;
grant execute on function public.claim_merge_ticket(text) to authenticated;
