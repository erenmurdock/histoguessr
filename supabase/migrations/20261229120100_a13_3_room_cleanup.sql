-- A13.3 part 2: the clean-up of the rooms.
-- Works without pg_cron (call it by hand); the schedule is the last A13.3 file.
-- Operation: docs/ops/a13_3_room_cleanup.md.
--
--   * The rooms run without it: every request applies what is due. This job
--     looks after what nobody asks for any more, and deletes.
--   * It never waits for a player: a locked room is skipped and has its turn
--     in the next run. It only touches rooms whose step is a minute overdue.
--   * One subtransaction per room: a broken row costs only itself.
--   * Counts only: no id, code or name in the answer or in the audit log.

-- How long a closed room is kept. The promise is "gone within 24 hours": 12
-- leave room for a job that stands still for a while.
create function private.room_closed_retention() returns interval
language sql immutable parallel safe security definer set search_path = ''
as $$ select interval '12 hours' $$;

comment on function private.room_closed_retention() is
  'A13.3: a closed room is deleted after this time. Change with a new migration.';

-- Deletes one room with everything in it. Caller holds the room lock.
-- Busy rows raise lock_not_available: the caller tries again another time.
create function private.room_purge(p_room_id uuid)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
begin
  -- The room is the only trace of a guest who played nothing else: keep it on
  -- the profile, or private.cleanup_guest_accounts would delete the account
  -- too early. (The profile lock comes after the room here, so it must not
  -- wait: nowait.)
  perform 1
  from public.profiles pr
  join private.room_players p on p.user_id = pr.user_id
  join auth.users u on u.id = pr.user_id
  where p.room_id = p_room_id and u.is_anonymous and pr.updated_at < p.last_seen_at
  for no key update of pr nowait;
  update public.profiles pr
  set updated_at = p.last_seen_at -- the trigger writes the time of this run
  from private.room_players p, auth.users u
  where p.room_id = p_room_id and p.user_id = pr.user_id and u.id = pr.user_id
    and u.is_anonymous and pr.updated_at < p.last_seen_at;

  perform 1 from private.room_players p where p.room_id = p_room_id order by p.id for update nowait;
  delete from private.rooms r where r.id = p_room_id;
end;
$$;

comment on function private.room_purge(uuid) is
  'A13.3: deletes one room and, by cascade, its players, games, guesses and reactions. Copies in public.games stay.';

create function private.cleanup_rooms(
  p_batch_size integer default 100,
  p_scope uuid[] default null -- null = every room; otherwise only these (tests)
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
set lock_timeout = '2s'
as $$
declare
  c_overdue constant interval := interval '1 minute';
  -- A room lives 6 hours. One that cannot even be closed a day later is broken.
  c_give_up constant interval := interval '30 hours';
  v_started timestamptz := clock_timestamp();
  v_now timestamptz;
  v_advanced integer := 0;
  v_closed integer := 0;
  v_copied integer := 0;
  v_deleted integer := 0;
  v_forced integer := 0;
  v_lost integer := 0;
  v_busy integer := 0;
  v_error integer := 0;
  v_attempts integer := 0;
  v_history integer;
  v_missing integer;
  v_result jsonb;
  r record;
begin
  if p_batch_size is null or p_batch_size < 1 or p_batch_size > 1000 then
    perform private.raise_error('22023', 'invalid_batch_size');
  end if;

  -- 1. Rooms nobody asks for any more: steps, end of life, copies.
  for r in
    select o.id, o.created_at
    from (select ro.id, ro.created_at,
                 least(private.room_expires_at(ro.id), private.room_next_step_at(ro.id)) as due_at
          from private.rooms ro
          where ro.closed_at is null and (p_scope is null or ro.id = any (p_scope))) o
    where o.due_at <= v_started - c_overdue
    order by o.due_at, o.id
    limit p_batch_size
  loop
    begin
      perform 1 from private.rooms ro where ro.id = r.id and ro.closed_at is null for update skip locked;
      if not found then
        v_busy := v_busy + 1;
        continue;
      end if;
      v_now := clock_timestamp();
      -- Somebody may have come back and done it.
      continue when least(private.room_expires_at(r.id), private.room_next_step_at(r.id)) > v_now;
      perform private.room_advance(r.id, null, v_now);
      v_advanced := v_advanced + 1;
      if exists (select 1 from private.rooms ro where ro.id = r.id and ro.closed_at is not null) then
        v_closed := v_closed + 1;
      end if;
    exception
      when lock_not_available or deadlock_detected then
        v_busy := v_busy + 1;
      when others then
        v_error := v_error + 1;
        if r.created_at <= v_started - c_give_up then
          begin
            perform private.room_purge(r.id);
            v_forced := v_forced + 1;
          exception when others then
            null; -- counted above; the next run tries again
          end;
        end if;
    end;
  end loop;

  -- 2. Copies that failed when their game finished.
  for r in
    select g.id, g.room_id
    from private.room_games g
    where g.finished_at is not null
      and (p_scope is null or g.room_id = any (p_scope))
      and exists (select 1 from private.room_copies_due(g.id))
    order by g.finished_at, g.id
    limit p_batch_size
  loop
    perform 1 from private.rooms ro where ro.id = r.room_id for update skip locked;
    if found then
      v_copied := v_copied + private.room_copy_results(r.id);
    else
      v_busy := v_busy + 1;
    end if;
  end loop;

  -- 3. Closed long enough ago.
  for r in
    select ro.id
    from private.rooms ro
    where ro.closed_at <= v_started - private.room_closed_retention()
      and (p_scope is null or ro.id = any (p_scope))
    order by ro.closed_at, ro.id
    limit p_batch_size
  loop
    begin
      perform 1 from private.rooms ro where ro.id = r.id for update skip locked;
      if not found then
        v_busy := v_busy + 1;
        continue;
      end if;
      select count(*) into v_missing
      from private.room_games g
      cross join lateral private.room_copies_due(g.id) d
      where g.room_id = r.id;
      perform private.room_purge(r.id);
      v_deleted := v_deleted + 1;
      v_lost := v_lost + v_missing;
    exception
      when lock_not_available or deadlock_detected then
        v_busy := v_busy + 1;
      when others then
        v_error := v_error + 1;
    end;
  end loop;

  -- 4. Attempt counters: the longest window is an hour.
  delete from private.room_attempts a
  where (a.user_id, a.kind) in (
    select b.user_id, b.kind from private.room_attempts b
    where b.window_start < v_started - interval '1 day'
    for update skip locked);
  get diagnostics v_attempts = row_count;

  -- 5. This job's own run history (288 rows a day); no other job's rows.
  -- pg_cron is not required, so the statement is dynamic. null = not done.
  begin
    if to_regclass('cron.job_run_details') is not null and to_regclass('cron.job') is not null then
      execute $sql$
        delete from cron.job_run_details d
        using cron.job j
        where j.jobid = d.jobid and j.jobname = 'histoguessr-room-cleanup'
          and coalesce(d.end_time, d.start_time) < $1 - interval '2 days'
      $sql$ using v_started;
      get diagnostics v_history = row_count;
    end if;
  exception when others then
    v_history := null;
  end;

  v_result := jsonb_build_object(
    'scoped', p_scope is not null,
    'batch_size', p_batch_size,
    'advanced', v_advanced,
    'closed', v_closed,
    'copied', v_copied,
    'deleted', v_deleted,
    'forced', v_forced,
    'copies_lost', v_lost,
    'busy', v_busy,
    'error', v_error,
    'attempts_deleted', v_attempts,
    'history_deleted', v_history,
    'duration_ms', round(extract(epoch from (clock_timestamp() - v_started)) * 1000)::bigint
  );

  -- 288 runs a day: only what somebody should look at is written down, and a
  -- repeating error at most once an hour.
  if v_forced > 0 or v_lost > 0
     or (v_error > 0 and not exists (select 1 from private.admin_audit a
                                     where a.action = 'room_cleanup.problem'
                                       and a.created_at > v_started - interval '1 hour')) then
    perform private.write_system_audit('room_cleanup.problem', v_result);
  end if;
  return v_result;
end;
$$;

comment on function private.cleanup_rooms(integer, uuid[]) is
  'A13.3: applies overdue steps of abandoned rooms, retries failed copies, deletes rooms closed for room_closed_retention(). At most p_batch_size rooms per step and call; safe to repeat.';

-- ---------------------------------------------------------------------------
-- Privileges
-- ---------------------------------------------------------------------------
revoke all on function private.room_closed_retention() from public, anon, authenticated, service_role;
revoke all on function private.room_purge(uuid) from public, anon, authenticated, service_role;
revoke all on function private.cleanup_rooms(integer, uuid[]) from public, anon, authenticated, service_role;
