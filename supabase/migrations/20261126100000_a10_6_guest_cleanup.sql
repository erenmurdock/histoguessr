-- A10.6 guest (anonymous) account clean-up.
--
--   * A guest account (auth.users.is_anonymous = true, read from the TABLE) whose
--     last activity is older than private.guest_retention_days() (30) is
--     deleted with all of its data. Permanent accounts are never candidates.
--   * Last activity = the latest of: auth.users.created_at / last_sign_in_at,
--     profiles.updated_at, games.updated_at, rounds.updated_at,
--     guesses.submitted_at, merge_tickets.created_at (as source). Silent token
--     refreshes (auth.sessions / refresh_tokens / auth.users.updated_at) and
--     read-only page views do NOT count.
--   * Deletion: private.delete_account_cascade(uid, expect_anonymous) is the
--     ONE place that deletes an auth.users row (profile lock, then delete; the
--     is_anonymous condition sits inside the DELETE, so it is re-checked after
--     the row lock). public.delete_my_account (A7.3) now calls it too. The
--     rest follows by ON DELETE CASCADE / SET NULL (profiles -> games ->
--     rounds -> guesses, game_era_filters, user_roles, merge_tickets, auth
--     identities / sessions).
--   * Skipped (counted, never deleted): any user_roles row, an unused and
--     unexpired merge ticket, a non-pure guest (email / phone / identity row),
--     a lock not obtained within 2 s (busy), a row that changed meanwhile.
--   * Batches: at most p_batch_size (1-1000, default 500) deletion attempts per
--     call; every call can simply be repeated (idempotent).
--   * dry_run (the DEFAULT) deletes nothing and returns only counts.
--   * Every call writes ONE summary row to private.admin_audit (actor null,
--     no user id, no personal data).
--   * Nothing here is callable by a client: private schema, EXECUTE only for
--     the owner. The public RPC count stays 23.
--   * pg_cron is NOT required and NOT touched here; scheduling is a separate,
--     manual step (docs/ops/a10_6_guest_cleanup.md).

do $$
begin
  if not has_table_privilege('postgres', 'auth.users', 'SELECT')
     or not has_table_privilege('postgres', 'auth.users', 'DELETE') then
    raise exception 'A10.6 needs SELECT and DELETE on auth.users for the migration owner';
  end if;
  if not has_table_privilege('postgres', 'auth.identities', 'SELECT') then
    raise exception 'A10.6 needs SELECT on auth.identities for the migration owner';
  end if;
end;
$$;

-- ---------------------------------------------------------------------------
-- Retention period: the ONLY place where the number of days lives.
-- ---------------------------------------------------------------------------
create function private.guest_retention_days()
returns integer
language sql
immutable
security definer
set search_path = ''
as $$
  select 30
$$;

comment on function private.guest_retention_days() is
  'A10.6: days of inactivity after which a guest account is deleted. Change with a new migration.';

-- ---------------------------------------------------------------------------
-- Last activity of an account (null for an unknown user)
-- ---------------------------------------------------------------------------
create function private.guest_last_activity(p_uid uuid)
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
    (select max(t.created_at) from private.merge_tickets t where t.source_user_id = u.id)
  )
  from auth.users u
  where u.id = p_uid
$$;

comment on function private.guest_last_activity(uuid) is
  'A10.6: latest gameplay / sign-in / ticket timestamp of an account. Token refreshes do not count.';

-- ---------------------------------------------------------------------------
-- The single account deletion step (shared by delete_my_account and clean-up)
-- ---------------------------------------------------------------------------
create function private.delete_account_cascade(p_uid uuid, p_expect_anonymous boolean)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
begin
  if p_uid is null or p_expect_anonymous is null then
    return false;
  end if;

  -- Same lock the game RPCs take: no game write slips in while deleting.
  perform 1 from public.profiles p where p.user_id = p_uid for no key update;

  -- The kind of account is part of the DELETE condition, so it is re-checked
  -- after the row lock: an account converted meanwhile is never deleted.
  delete from auth.users u where u.id = p_uid and u.is_anonymous = p_expect_anonymous;
  return found;
end;
$$;

comment on function private.delete_account_cascade(uuid, boolean) is
  'A10.6: deletes one auth.users row of the expected kind (anonymous or permanent); all data follows by cascade. Returns true when deleted.';

-- ---------------------------------------------------------------------------
-- System audit row (no session, no actor)
-- ---------------------------------------------------------------------------
create function private.write_system_audit(p_action text, p_detail jsonb)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into private.admin_audit (actor_user_id, action, target_id, detail)
  values (null, p_action, null, coalesce(p_detail, '{}'::jsonb));
end;
$$;

comment on function private.write_system_audit(text, jsonb) is
  'A10.6: appends one admin_audit row written by the system (actor and target null).';

-- ---------------------------------------------------------------------------
-- The clean-up worker
--   p_scope  : null = every guest; otherwise only these accounts (tests)
--   p_cutoff : null = now() - retention; an override needs p_scope (tests)
-- ---------------------------------------------------------------------------
create function private.cleanup_guest_accounts_run(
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
          if private.delete_account_cascade(r.uid, true) then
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

comment on function private.cleanup_guest_accounts_run(boolean, integer, uuid[], timestamptz) is
  'A10.6: guest clean-up worker (counts only, never ids). Scope / cutoff overrides are for tests.';

-- ---------------------------------------------------------------------------
-- Entry point for the SQL Editor and pg_cron (dry run by default)
-- ---------------------------------------------------------------------------
create function private.cleanup_guest_accounts(p_dry_run boolean default true, p_batch_size integer default 500)
returns jsonb
language sql
volatile
security definer
set search_path = ''
as $$
  select private.cleanup_guest_accounts_run(p_dry_run, p_batch_size, null, null)
$$;

comment on function private.cleanup_guest_accounts(boolean, integer) is
  'A10.6: deletes guest accounts inactive for guest_retention_days() (dry run unless p_dry_run = false), at most p_batch_size per call; one audit row per call.';

-- ---------------------------------------------------------------------------
-- public.delete_my_account: same checks as A7.3, the deletion step is shared
-- ---------------------------------------------------------------------------
create or replace function public.delete_my_account(p_confirm text)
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

  perform private.delete_account_cascade(v_uid, false);
end;
$$;

comment on function public.delete_my_account(text) is
  'A7.3 RPC: deletes the calling permanent account and, by cascade, all of its data (needs confirmation DELETE, a sign-in within 15 minutes, no admin role). Deletion step: private.delete_account_cascade (A10.6).';

-- ---------------------------------------------------------------------------
-- Privileges: private helpers are for the owner only (A2.2 rule).
-- delete_my_account keeps its A7.3 grants (create or replace keeps the ACL).
-- ---------------------------------------------------------------------------
revoke all on function private.guest_retention_days() from public, anon, authenticated, service_role;
revoke all on function private.guest_last_activity(uuid) from public, anon, authenticated, service_role;
revoke all on function private.delete_account_cascade(uuid, boolean) from public, anon, authenticated, service_role;
revoke all on function private.write_system_audit(text, jsonb) from public, anon, authenticated, service_role;
revoke all on function private.cleanup_guest_accounts_run(boolean, integer, uuid[], timestamptz)
  from public, anon, authenticated, service_role;
revoke all on function private.cleanup_guest_accounts(boolean, integer) from public, anon, authenticated, service_role;
