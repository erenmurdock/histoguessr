-- A10.6b tests: the pg_cron job of the guest clean-up
--   cron.job 'histoguessr-guest-cleanup' (30 0 * * *, postgres,
--   select private.cleanup_guest_accounts(false, 500)).
--
-- SAFE TO RUN: nothing is kept. Everything runs inside one transaction and the
-- script ALWAYS ends with an intentional error, which rolls back all changes,
-- including every cron.schedule / cron.alter_job / cron.unschedule call made
-- here (they only write rows of cron.job; the real job is left as it was).
-- The error message IS the report:
--   "A10.6b cron tests: N passed, 0 failed, 0 skipped ..." -> all good
--   any line starting with FAIL                             -> a rule is missing/wrong
-- Run in Supabase Dashboard -> SQL Editor (as postgres). Needs pg_cron.
-- Dry run (before db push): paste the two A10.6b migrations right after the
-- first `begin;` line below, then the rest. Afterwards
--   select count(*) from cron.job where jobname like 'histoguessr-%';
-- must return 0 (everything was rolled back).
--
-- REAL ACCOUNTS ARE NEVER TOUCHED: the job command itself is NOT executed;
-- only its dry-run form (p_dry_run = true) is, which deletes nothing.
--
-- Not covered here: "pg_cron missing" (the extension cannot be dropped inside
-- a test on Supabase). That path was shown locally, see README.

begin;

-- Runs p_sql as a client role and returns 'ok' or 'SQLSTATE'.
create function pg_temp.call_as(p_role text, p_sql text)
returns text
language plpgsql
as $f$
begin
  perform set_config('request.jwt.claims', json_build_object('role', p_role)::text, true);
  execute format('set local role %I', p_role);
  execute p_sql;
  set local role none;
  return 'ok';
exception when others then
  set local role none;
  return sqlstate;
end;
$f$;

create function pg_temp.mk(p_id text, p_label text, p_ok boolean, p_info text default '')
returns jsonb
language sql
as $f$
  select jsonb_build_array(jsonb_build_object(
    'id', p_id, 'label', p_label, 'ok', coalesce(p_ok, false), 'info', coalesce(p_info, '')))
$f$;

do $do$
declare
  c_job constant text := 'histoguessr-guest-cleanup';
  c_schedule constant text := '30 0 * * *';
  c_command constant text := 'select private.cleanup_guest_accounts(false, 500)';
  v_checks jsonb := '[]';
  v_report text := '';
  v_passed integer := 0;
  v_failed integer := 0;
  v_step text := 'start';
  v_jobid bigint;
  v_id bigint;
  v_id2 bigint;
  v_n integer;
  v_audit integer;
  v_r jsonb;
  v_text text;
  v_ok boolean;
  v_tz text := current_setting('cron.timezone', true);
  j record;
  c record;
begin
  begin
    -- =======================================================================
    -- T1 the job as the migration left it
    -- =======================================================================
    v_step := 'T1';
    v_checks := v_checks || pg_temp.mk('T1.01', 'pg_cron is installed',
      exists (select 1 from pg_extension where extname = 'pg_cron'));
    select count(*) into v_n from cron.job where jobname = c_job;
    v_checks := v_checks || pg_temp.mk('T1.02', 'exactly one job named ' || c_job, v_n = 1, v_n::text);
    select * into j from cron.job where jobname = c_job;
    v_jobid := j.jobid;
    v_checks := v_checks || pg_temp.mk('T1.03', 'schedule is 30 0 * * *', j.schedule = c_schedule, j.schedule);
    v_checks := v_checks || pg_temp.mk('T1.04', 'command is exactly the non-dry-run call, batch 500',
      j.command = c_command, j.command);
    v_checks := v_checks || pg_temp.mk('T1.05', 'job is active', j.active is true);
    v_checks := v_checks || pg_temp.mk('T1.06', 'job runs as postgres', j.username = 'postgres', j.username);
    v_checks := v_checks || pg_temp.mk('T1.07', 'job runs in this database',
      j.database = current_database(), j.database);
    v_checks := v_checks || pg_temp.mk('T1.08', 'no other histoguessr-% job',
      not exists (select 1 from cron.job where jobname like 'histoguessr-%' and jobname <> c_job));
    v_checks := v_checks || pg_temp.mk('T1.09', 'cron.timezone is GMT/UTC (unset = GMT default)',
      nullif(v_tz, '') is null or lower(v_tz) in ('gmt', 'utc', 'etc/utc', 'etc/gmt'), coalesce(v_tz, '(unset)'));

    -- =======================================================================
    -- T2 applying the migration's statement again keeps one job
    -- =======================================================================
    v_step := 'T2';
    v_id := cron.schedule('histoguessr-guest-cleanup', '30 0 * * *',
                          $cmd$select private.cleanup_guest_accounts(false, 500)$cmd$);
    v_id2 := cron.schedule('histoguessr-guest-cleanup', '30 0 * * *',
                           $cmd$select private.cleanup_guest_accounts(false, 500)$cmd$);
    select count(*) into v_n from cron.job where jobname = c_job;
    v_checks := v_checks || pg_temp.mk('T2.01', 'scheduling twice more still leaves one job', v_n = 1, v_n::text);
    v_checks := v_checks || pg_temp.mk('T2.02', 'the same jobid is returned (upsert, no new job)',
      v_id = v_jobid and v_id2 = v_jobid, format('%s %s %s', v_jobid, v_id, v_id2));
    select * into j from cron.job where jobname = c_job;
    v_checks := v_checks || pg_temp.mk('T2.03', 'values unchanged after re-applying',
      j.schedule = c_schedule and j.command = c_command and j.active and j.username = 'postgres');

    v_id := cron.schedule(c_job, '0 12 * * *', 'select 1');
    select * into j from cron.job where jobname = c_job;
    v_checks := v_checks || pg_temp.mk('T2.04', 'scheduling with other values UPDATES the same job',
      v_id = v_jobid and j.schedule = '0 12 * * *' and j.command = 'select 1'
      and (select count(*) from cron.job where jobname = c_job) = 1, j.schedule || ' / ' || j.command);
    v_id := cron.schedule('histoguessr-guest-cleanup', '30 0 * * *',
                          $cmd$select private.cleanup_guest_accounts(false, 500)$cmd$);
    select * into j from cron.job where jobname = c_job;
    v_checks := v_checks || pg_temp.mk('T2.05', 're-applying the migration statement restores the definition',
      v_id = v_jobid and j.schedule = c_schedule and j.command = c_command);

    -- =======================================================================
    -- T3 the job role can run the function; clients cannot
    -- =======================================================================
    v_step := 'T3';
    v_checks := v_checks || pg_temp.mk('T3.01', 'private.cleanup_guest_accounts is owned by the job role',
      (select pg_get_userbyid(p.proowner) from pg_proc p
       where p.oid = to_regprocedure('private.cleanup_guest_accounts(boolean, integer)')) = j.username);
    v_checks := v_checks || pg_temp.mk('T3.02', 'the job role has EXECUTE (as owner, no grant)',
      has_function_privilege(j.username, 'private.cleanup_guest_accounts(boolean, integer)', 'EXECUTE')
      and not exists (select 1 from pg_proc p
                      cross join lateral aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) x
                      where p.oid = to_regprocedure('private.cleanup_guest_accounts(boolean, integer)')
                        and x.privilege_type = 'EXECUTE' and x.grantee <> p.proowner));

    -- the stored command with dry run switched on, run as the job role
    v_text := replace(j.command, 'cleanup_guest_accounts(false, ', 'cleanup_guest_accounts(true, ');
    select count(*) into v_audit from private.admin_audit where action = 'guest_cleanup.dry_run';
    execute format('set local role %I', j.username);
    execute v_text into v_r;
    set local role none;
    v_checks := v_checks || pg_temp.mk('T3.03', 'the job command (dry-run form) runs as the job role',
      v_text <> j.command and (v_r->>'dry_run')::boolean and (v_r->>'deleted')::int = 0
      and (v_r->>'batch_size')::int = 500 and not (v_r->>'scoped')::boolean, v_r::text);
    v_checks := v_checks || pg_temp.mk('T3.04', 'that call wrote one system audit row',
      (select count(*) from private.admin_audit where action = 'guest_cleanup.dry_run') = v_audit + 1);

    for c in select r from (values ('anon'), ('authenticated'), ('service_role')) v(r)
    loop
      v_text := pg_temp.call_as(c.r, 'select private.cleanup_guest_accounts(true, 1)');
      v_checks := v_checks || pg_temp.mk('T3.05.' || c.r, c.r || ' cannot call the clean-up (42501)',
        v_text = '42501', v_text);
    end loop;

    -- =======================================================================
    -- T4 pause / resume as documented (docs/ops)
    -- =======================================================================
    v_step := 'T4';
    perform cron.alter_job(v_jobid, active := false);
    v_checks := v_checks || pg_temp.mk('T4.01', 'alter_job(active := false) pauses the job',
      (select active from cron.job where jobid = v_jobid) is false);
    perform cron.schedule('histoguessr-guest-cleanup', '30 0 * * *',
                          $cmd$select private.cleanup_guest_accounts(false, 500)$cmd$);
    v_checks := v_checks || pg_temp.mk('T4.02', 're-scheduling does NOT resume a paused job (documented)',
      (select active from cron.job where jobid = v_jobid) is false);
    perform cron.alter_job(v_jobid, active := true);
    v_checks := v_checks || pg_temp.mk('T4.03', 'alter_job(active := true) resumes it',
      (select active from cron.job where jobid = v_jobid) is true);

    -- =======================================================================
    -- T5 remove and restore as documented
    -- =======================================================================
    v_step := 'T5';
    -- separate statements: a subquery in the same expression would still see
    -- the snapshot taken before the delete
    v_ok := cron.unschedule(c_job);
    v_checks := v_checks || pg_temp.mk('T5.01', 'unschedule by name removes the job',
      v_ok and not exists (select 1 from cron.job where jobname = c_job));
    v_id := cron.schedule('histoguessr-guest-cleanup', '30 0 * * *',
                          $cmd$select private.cleanup_guest_accounts(false, 500)$cmd$);
    select * into j from cron.job where jobname = c_job;
    v_checks := v_checks || pg_temp.mk('T5.02', 'the documented restore creates exactly one active job again',
      (select count(*) from cron.job where jobname = c_job) = 1 and j.active
      and j.schedule = c_schedule and j.command = c_command and j.username = 'postgres');

    raise exception using errcode = 'P0001', message = '__a106b_done__';
  exception when others then
    set local role none;
    if sqlerrm <> '__a106b_done__' then
      v_checks := v_checks || pg_temp.mk(v_step, 'scenario aborted at ' || v_step, false, sqlstate || ' ' || sqlerrm);
    end if;
  end;

  -- the scenario block was rolled back: the job is as the migration left it
  v_checks := v_checks || pg_temp.mk('T6.01', 'after the scenario the original job is unchanged',
    (select count(*) from cron.job where jobname = c_job) = 1
    and exists (select 1 from cron.job where jobname = c_job and jobid = v_jobid and active
                and schedule = c_schedule and command = c_command));

  -- =========================================================================
  -- Report
  -- =========================================================================
  for c in select e from jsonb_array_elements(v_checks) with ordinality x(e, ord) order by ord
  loop
    if (c.e->>'ok')::boolean is true then
      v_passed := v_passed + 1;
      v_report := v_report || format(E'PASS %s %s\n', c.e->>'id', c.e->>'label');
    else
      v_failed := v_failed + 1;
      v_report := v_report || format(E'FAIL %s %s: %s\n', c.e->>'id', c.e->>'label', c.e->>'info');
    end if;
  end loop;

  raise notice '%', v_report;

  raise exception using
    errcode = 'P0001',
    message = format(
      E'A10.6b cron tests: %s passed, %s failed, 0 skipped. (Intentional error: everything is rolled back.)\n%s',
      v_passed, v_failed, v_report
    );
end;
$do$;

rollback;
