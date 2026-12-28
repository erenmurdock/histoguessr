-- A13.3 tests: the pg_cron job of the room clean-up
--   cron.job 'histoguessr-room-cleanup' (*/5 * * * *, postgres,
--   select private.cleanup_rooms(100)).
--
-- SAFE TO RUN: nothing is kept. Everything runs inside one transaction and the
-- script ALWAYS ends with an intentional error, which rolls back all changes,
-- including every cron call made here. The error message IS the report:
--   "A13.3 cron tests: N passed, 0 failed ..." -> all good
--   any line starting with FAIL                -> a rule is missing/wrong
-- Run in Supabase Dashboard -> SQL Editor (as postgres). Needs pg_cron.
-- T3 runs the stored command once: it is what the job does every 5 minutes,
-- and here it is rolled back.
-- Not covered here: "pg_cron missing" (shown locally, see README).

begin;

create temp table t_checks (n serial, id text, label text, ok boolean, info text) on commit drop;

create function pg_temp.eq(p_id text, p_label text, p_got text, p_want text)
returns void
language sql
as $f$
  insert into t_checks (id, label, ok, info)
  values (p_id, p_label, p_got is not distinct from p_want, format('got %s, want %s', p_got, p_want))
$f$;

create function pg_temp.job()
returns text
language sql
as $f$
  select coalesce(string_agg(concat_ws(' | ', j.schedule, j.command, j.active, j.username, j.database = current_database()), '; '), 'no job')
  from cron.job j where j.jobname = 'histoguessr-room-cleanup'
$f$;

do $do$
declare
  c_good constant text := '*/5 * * * * | select private.cleanup_rooms(100) | t | postgres | t';
  v_id bigint;
  v_id2 bigint;
  v_guest text;
  v_r jsonb;
  v_n integer;
  v_other integer;
  v_command text;
  v_passed integer;
  v_failed integer;
  v_report text;
begin
  perform pg_temp.eq('T1.01', 'exactly one job, as the migration defined it', pg_temp.job(), c_good);
  select string_agg(concat_ws(' | ', schedule, command, active), '; ') into v_guest from cron.job where jobname = 'histoguessr-guest-cleanup';
  perform pg_temp.eq('T1.02', 'the guest clean-up is still scheduled as before', left(v_guest, 63), '30 0 * * * | select private.cleanup_guest_accounts(false, 500) ');

  select jobid, command into v_id, v_command from cron.job where jobname = 'histoguessr-room-cleanup';
  v_id2 := cron.schedule('histoguessr-room-cleanup', '*/5 * * * *', 'select private.cleanup_rooms(100)');
  perform pg_temp.eq('T2.01', 'scheduling again updates the one job', pg_temp.job() || ' ' || (v_id = v_id2)::text, c_good || ' true');
  perform cron.alter_job(v_id, active := false);
  perform pg_temp.eq('T2.02', 'pause as documented', (select active::text from cron.job where jobid = v_id), 'false');
  perform cron.alter_job(v_id, active := true);
  perform pg_temp.eq('T2.03', 'resume as documented', pg_temp.job(), c_good);

  execute v_command into v_r;
  perform pg_temp.eq('T3.01', 'the stored command runs as the job role and answers with counts', (v_r->>'batch_size') || ' ' || (v_r->>'scoped') || ' ' || (v_r->>'error'), '100 false 0');
  perform pg_temp.eq('T3.02', '... it can clean its own run history (null = no privilege)', (v_r->>'history_deleted' is not null)::text, 'true');

  -- Run history: only this job's rows, only old ones. A role that may not
  -- write there (depends on the project) skips this part.
  begin
    insert into cron.job_run_details (jobid, runid, database, username, command, status, start_time, end_time)
    select j.jobid, 9000000000 + 10 * j.jobid + d.n, current_database(), 'postgres', 'a13_3 test', 'succeeded', now() - d.ago, now() - d.ago
    from cron.job j cross join (values (1, interval '3 days'), (2, interval '1 day')) d(n, ago)
    where j.jobname in ('histoguessr-room-cleanup', 'histoguessr-guest-cleanup');
    v_r := private.cleanup_rooms(1);
    select count(*) filter (where d.jobid = v_id), count(*) filter (where d.jobid <> v_id) into v_n, v_other
    from cron.job_run_details d where d.command = 'a13_3 test';
    perform pg_temp.eq('T3.03', 'the run history: own rows older than 2 days go, younger ones and other jobs stay', v_n || ' ' || v_other || ' ' || (v_r->>'history_deleted')::int, '1 2 1');
  exception when insufficient_privilege then
    raise notice 'T3.03 skipped: no INSERT on cron.job_run_details';
  end;

  perform cron.unschedule('histoguessr-room-cleanup');
  perform pg_temp.eq('T4.01', 'remove as documented', pg_temp.job(), 'no job');
  v_r := private.cleanup_rooms(100);
  perform pg_temp.eq('T4.02', 'without the job the function still works by hand', v_r->>'error', '0');
  perform cron.schedule('histoguessr-room-cleanup', '*/5 * * * *', 'select private.cleanup_rooms(100)');
  perform pg_temp.eq('T4.03', 'restore as documented', pg_temp.job(), c_good);

  select count(*) filter (where ok), count(*) filter (where not ok),
         coalesce(string_agg(format(E'\nFAIL %s: %s [%s]', id, label, left(info, 500)), '' order by n) filter (where not ok), '')
  into v_passed, v_failed, v_report
  from t_checks;
  raise exception using errcode = 'P0001', message = format(
    'A13.3 cron tests: %s passed, %s failed. (Intentional error: everything is rolled back.)%s', v_passed, v_failed, v_report);
end;
$do$;

rollback;
