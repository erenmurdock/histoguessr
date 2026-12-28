-- A13.3 part 4: schedule the clean-up of the rooms with pg_cron.
--
--   * Job 'histoguessr-room-cleanup', every 5 minutes, command
--       select private.cleanup_rooms(100)
--   * Same rules as the guest clean-up (A10.6b): the pg_cron EXTENSION IS NOT
--     CREATED HERE (dashboard: Integrations -> Cron), the job runs as the role
--     that schedules it (postgres, the owner), no privilege is granted, and
--     scheduling again updates the one job.
--   * This file is the last one of A13.3: without pg_cron only it stops, the
--     room mode itself works without the job.

do $$
declare
  v_tz text := current_setting('cron.timezone', true);
begin
  if not exists (select 1 from pg_extension where extname = 'pg_cron') then
    raise exception 'A13.3 needs the pg_cron extension. Enable it in the Supabase dashboard (Integrations -> Cron, or Database -> Extensions -> pg_cron) and push again. This migration does not create the extension.';
  end if;
  if to_regprocedure('private.cleanup_rooms(integer, uuid[])') is null then
    raise exception 'A13.3: private.cleanup_rooms is missing (push the other A13.3 migrations first)';
  end if;
  if current_user <> 'postgres' then
    raise exception 'A13.3 must run as postgres (the job runs as the role that schedules it; current_user is %)', current_user;
  end if;
  if nullif(v_tz, '') is not null
     and lower(v_tz) not in ('gmt', 'utc', 'etc/utc', 'etc/gmt') then
    raise exception 'A13.3 needs cron.timezone = GMT/UTC like the guest clean-up (is %)', v_tz;
  end if;
  if exists (select 1 from cron.job
             where jobname = 'histoguessr-room-cleanup' and username <> current_user) then
    raise exception 'A13.3: a job named histoguessr-room-cleanup already exists for another role; remove it first';
  end if;
end;
$$;

select cron.schedule(
  'histoguessr-room-cleanup',
  '*/5 * * * *',
  $cmd$select private.cleanup_rooms(100)$cmd$
);

-- The jobs are exactly as intended (the guest clean-up is untouched).
do $$
declare
  problems text[] := '{}';
  r record;
begin
  for r in
    with expected(jobname, schedule, command) as (values
      ('histoguessr-guest-cleanup', '30 0 * * *', 'select private.cleanup_guest_accounts(false, 500)'),
      ('histoguessr-room-cleanup', '*/5 * * * *', 'select private.cleanup_rooms(100)'))
    select coalesce(e.jobname, j.jobname) as jobname, e.jobname as want, j.jobname as got,
           j.schedule = e.schedule and j.command = e.command and j.username = 'postgres'
             and j.database = current_database() as same,
           j.active
    from expected e
    full join (select * from cron.job where jobname like 'histoguessr-%') j on j.jobname = e.jobname
  loop
    if r.want is null then
      problems := problems || format('unexpected job %s', r.jobname);
    elsif r.got is null then
      problems := problems || format('job %s is missing', r.jobname);
    elsif r.same is not true then
      problems := problems || format('job %s has another schedule, command, role or database', r.jobname);
    elsif r.jobname = 'histoguessr-room-cleanup' and not r.active then
      problems := problems || format('job %s is not active', r.jobname);
    end if;
  end loop;
  if cardinality(problems) > 0 then
    raise exception 'A13.3 cron check failed: %', array_to_string(problems, '; ');
  end if;
  raise notice 'A13.3 cron check passed.';
end;
$$;
