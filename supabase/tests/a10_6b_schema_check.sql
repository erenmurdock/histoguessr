-- A10.6b schema check (READ-ONLY: only SELECT statements, changes nothing; the
-- clean-up function is NOT called).
--
-- Run in Supabase Dashboard -> SQL Editor after `supabase db push --remote`.
-- Produces ONE result table (the SQL Editor shows only the last result):
--   ok = true  -> as expected
--   ok = false -> problem; the first row (00 SUMMARY) counts them.
--
-- Scope: the pg_cron job of the guest clean-up (name, schedule, command,
-- active, role, database, time zone), no other histoguessr job, the 28 public
-- RPCs of A8.5 and the owner-only private surface. Row 09 shows the last runs
-- for information only (ok either way).
-- Needs pg_cron (cron.job); without it the script fails with "relation
-- cron.job does not exist", which itself means the migration was not applied.

with
job as (
  select j.jobid, j.schedule, j.command, j.active, j.username, j.database
  from cron.job j
  where j.jobname = 'histoguessr-guest-cleanup'
),
rpcs(sig) as (
  select unnest(array[
    'public.count_free_game_images(text[], text, text)',
    'public.create_free_game(text[], text, text, integer)',
    'public.start_round(uuid)',
    'public.reveal_hint(uuid)',
    'public.submit_guess(uuid, integer, double precision, double precision)',
    'public.start_daily_game()',
    'public.get_daily_status()',
    'public.get_game_summary(uuid)',
    'public.create_merge_ticket()',
    'public.claim_merge_ticket(text)',
    'public.get_profile_overview()',
    'public.export_my_data()',
    'public.delete_my_account(text)',
    'public.get_admin_status()',
    'public.admin_list_images(integer, integer, text, text, text)',
    'public.admin_pool_stats()',
    'public.admin_get_image(uuid)',
    'public.admin_reserve_upload()',
    'public.admin_complete_upload(uuid, integer, integer, integer, integer, text)',
    'public.admin_create_image(uuid, jsonb)',
    'public.admin_update_image(uuid, integer, jsonb, uuid)',
    'public.admin_set_image_status(uuid, integer, text)',
    'public.resume_game(uuid)',
    'public.set_profile(text, integer)',
    'public.check_nickname(text)',
    'public.admin_delete_draft_images(uuid[])',
    'public.admin_list_file_removals()',
    'public.admin_finish_file_removals(text[])'
  ])
),
authfns as (
  select p.oid
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and has_function_privilege('authenticated', p.oid, 'EXECUTE')
    and not exists (select 1 from pg_depend d
                    where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e')
),
cleanup_fns(sig) as (
  select unnest(array[
    'private.guest_retention_days()',
    'private.guest_last_activity(uuid)',
    'private.delete_account_cascade(uuid, boolean)',
    'private.write_system_audit(text, jsonb)',
    'private.cleanup_guest_accounts_run(boolean, integer, uuid[], timestamp with time zone)',
    'private.cleanup_guest_accounts(boolean, integer)'
  ])
),
checks(section, item, ok, info) as (
  select '01 pg_cron', 'pg_cron installed',
         exists (select 1 from pg_extension where extname = 'pg_cron'),
         coalesce((select 'version ' || extversion from pg_extension where extname = 'pg_cron'), 'not installed')
  union all
  select '01 pg_cron', 'cron.timezone is GMT/UTC (unset = GMT default)',
         nullif(current_setting('cron.timezone', true), '') is null
           or lower(current_setting('cron.timezone', true)) in ('gmt', 'utc', 'etc/utc', 'etc/gmt'),
         coalesce(current_setting('cron.timezone', true), '(unset)')
  union all
  select '02 job', 'exactly one histoguessr-guest-cleanup job',
         (select count(*) from job) = 1, (select count(*)::text from job)
  union all
  select '02 job', 'schedule = 30 0 * * * (03:30 Turkey time)',
         coalesce((select schedule = '30 0 * * *' from job limit 1), false),
         coalesce((select schedule from job limit 1), '')
  union all
  select '02 job', 'command = select private.cleanup_guest_accounts(false, 500)',
         coalesce((select command = 'select private.cleanup_guest_accounts(false, 500)' from job limit 1), false),
         coalesce((select command from job limit 1), '')
  union all
  select '02 job', 'active',
         coalesce((select active from job limit 1), false), ''
  union all
  select '02 job', 'runs as postgres',
         coalesce((select username = 'postgres' from job limit 1), false),
         coalesce((select username from job limit 1), '')
  union all
  select '02 job', 'runs in this database',
         coalesce((select database = current_database() from job limit 1), false),
         coalesce((select database from job limit 1), '')
  union all
  select '03 others', 'no other histoguessr-% job',
         not exists (select 1 from cron.job
                     where jobname like 'histoguessr-%' and jobname <> 'histoguessr-guest-cleanup'),
         coalesce((select string_agg(jobname, ', ') from cron.job
                   where jobname like 'histoguessr-%' and jobname <> 'histoguessr-guest-cleanup'), '')
  union all
  select '04 public', 'exactly 28 public functions executable by authenticated',
         (select count(*) from authfns) = 28, (select count(*)::text from authfns)
  union all
  select '04 public', r.sig || ' exists and is executable by authenticated',
         to_regprocedure(r.sig) is not null
           and to_regprocedure(r.sig)::oid in (select oid from authfns), ''
  from rpcs r
  union all
  select '04 public', 'no RPC executable by anon / service_role',
         not exists (select 1 from rpcs r cross join (values ('anon'), ('service_role')) v(rolname)
                     where to_regprocedure(r.sig) is not null
                       and has_function_privilege(v.rolname, to_regprocedure(r.sig), 'EXECUTE')), ''
  union all
  select '05 private', 'schema private closed to anon / authenticated / service_role',
         not exists (select 1 from (values ('anon'), ('authenticated'), ('service_role')) v(rolname)
                     where has_schema_privilege(v.rolname, 'private', 'USAGE')
                        or has_schema_privilege(v.rolname, 'private', 'CREATE')), ''
  union all
  select '05 private', 'no EXECUTE grant on any private function except the owner',
         not exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                     cross join lateral aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) x
                     where n.nspname = 'private' and x.privilege_type = 'EXECUTE' and x.grantee <> p.proowner),
         ''
  union all
  select '05 private', f.sig || ' exists, owned by postgres, closed to clients',
         to_regprocedure(f.sig) is not null
           and (select pg_get_userbyid(p.proowner) = 'postgres' from pg_proc p where p.oid = to_regprocedure(f.sig))
           and not has_function_privilege('anon', to_regprocedure(f.sig), 'EXECUTE')
           and not has_function_privilege('authenticated', to_regprocedure(f.sig), 'EXECUTE')
           and not has_function_privilege('service_role', to_regprocedure(f.sig), 'EXECUTE'),
         ''
  from cleanup_fns f
  union all
  select '06 job role', 'postgres (job role) can execute private.cleanup_guest_accounts',
         to_regprocedure('private.cleanup_guest_accounts(boolean, integer)') is not null
           and has_function_privilege('postgres', to_regprocedure('private.cleanup_guest_accounts(boolean, integer)'), 'EXECUTE'),
         ''
  union all
  select '09 info', 'last runs (information only)', true,
         coalesce((select string_agg(to_char(d.start_time at time zone 'UTC', 'YYYY-MM-DD HH24:MI') || ' UTC '
                                     || d.status, '; ' order by d.start_time desc)
                   from (select rd.start_time, rd.status
                         from cron.job_run_details rd
                         where rd.jobid = (select jobid from job limit 1)
                         order by rd.start_time desc
                         limit 5) d),
                  'no run yet')
)
select '00 SUMMARY' as section,
       count(*) filter (where not ok) || ' problem(s) in ' || count(*) || ' checks' as item,
       count(*) filter (where not ok) = 0 as ok,
       '' as info
from checks
union all
select section, item, ok, info from checks
order by 1, 2;
