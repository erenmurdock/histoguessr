-- A10.6b: schedule the A10.6 guest clean-up with pg_cron.
--
--   * Job 'histoguessr-guest-cleanup', every day at 00:30 UTC (= 03:30 in
--     Turkey, UTC+3 all year), command
--       select private.cleanup_guest_accounts(false, 500)
--   * The pg_cron EXTENSION IS NOT CREATED HERE. On Supabase it is enabled in
--     the dashboard (Integrations -> Cron, or Database -> Extensions ->
--     pg_cron), on the dev and on the production project alike. Without it
--     this migration stops with a clear message and changes nothing.
--   * Role: pg_cron stores current_user in cron.job.username and runs the job
--     as that role. `supabase db push` runs as postgres, so the job runs as
--     postgres, the OWNER of the private clean-up functions. No privilege is
--     granted anywhere: EXECUTE on private functions stays owner-only.
--   * Re-running: the named form of cron.schedule upserts on (jobname,
--     username) (pg_cron >= 1.3: ON CONFLICT ... DO UPDATE SET schedule,
--     command, database; same jobid, `active` untouched). Scheduling twice
--     never creates a second job, so no unschedule is needed first.
--   * Time zone: pg_cron interprets the schedule in cron.timezone (default
--     GMT; UTC on Supabase). Anything else would move the run away from 03:30
--     TR, so the migration stops. An unreadable / empty setting counts as the
--     pg_cron default GMT.
--   * No public / private function, table or grant is added; the public RPC
--     count stays 28 (A8.5).

do $$
declare
  v_tz text := current_setting('cron.timezone', true);
begin
  if not exists (select 1 from pg_extension where extname = 'pg_cron') then
    raise exception 'A10.6b needs the pg_cron extension. Enable it in the Supabase dashboard (Integrations -> Cron, or Database -> Extensions -> pg_cron) and push again. This migration does not create the extension.';
  end if;
  if to_regprocedure('private.cleanup_guest_accounts(boolean, integer)') is null then
    raise exception 'A10.6b needs the A10.6 migrations first (private.cleanup_guest_accounts is missing)';
  end if;
  if current_user <> 'postgres' then
    raise exception 'A10.6b must run as postgres (the job runs as the role that schedules it; current_user is %)', current_user;
  end if;
  if nullif(v_tz, '') is not null
     and lower(v_tz) not in ('gmt', 'utc', 'etc/utc', 'etc/gmt') then
    raise exception 'A10.6b needs cron.timezone = GMT/UTC (is %); the schedule 30 0 * * * means 03:30 Turkey time only in UTC', v_tz;
  end if;
  -- A job with this name owned by another role would not be updated by the
  -- upsert below and would leave two jobs. (cron.job has RLS; a role without
  -- BYPASSRLS sees only its own rows, then this check cannot see others and
  -- the security assertion is the backstop.)
  if exists (select 1 from cron.job
             where jobname = 'histoguessr-guest-cleanup' and username <> current_user) then
    raise exception 'A10.6b: a job named histoguessr-guest-cleanup already exists for another role; remove it first';
  end if;
end;
$$;

select cron.schedule(
  'histoguessr-guest-cleanup',
  '30 0 * * *',
  $cmd$select private.cleanup_guest_accounts(false, 500)$cmd$
);
