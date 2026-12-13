-- A10.6 schema check (READ-ONLY: only SELECT statements, changes nothing;
-- the clean-up function is NOT called, not even as a dry run).
--
-- Run in Supabase Dashboard -> SQL Editor after `supabase db push --remote`.
-- Produces ONE result table (the SQL Editor shows only the last result):
--   ok = true  -> as expected
--   ok = false -> problem; the first row (00 SUMMARY) counts them.
--
-- Scope: the A10.6 guest clean-up (six private functions, the shared deletion
-- step used by delete_my_account, the system audit writer) plus the surface it
-- must not change (28 public RPCs after A8.5, client grants, policies, RLS, deletion
-- chain). pg_cron is reported for information only (row 09 is ok either way;
-- scheduling is a separate step, docs/ops/a10_6_guest_cleanup.md).

with
fns(sig, oid) as (
  select s, to_regprocedure(s)::oid
  from unnest(array[
    'private.guest_retention_days()',
    'private.guest_last_activity(uuid)',
    'private.delete_account_cascade(uuid, boolean)',
    'private.write_system_audit(text, jsonb)',
    'private.cleanup_guest_accounts_run(boolean, integer, uuid[], timestamp with time zone)',
    'private.cleanup_guest_accounts(boolean, integer)'
  ]) s
),
src(name, body) as (
  select 'cascade', (select p.prosrc from pg_proc p where p.oid = to_regprocedure('private.delete_account_cascade(uuid, boolean)'))
  union all
  select 'worker', (select p.prosrc from pg_proc p
                    where p.oid = to_regprocedure('private.cleanup_guest_accounts_run(boolean, integer, uuid[], timestamp with time zone)'))
  union all
  select 'delete_my_account', (select p.prosrc from pg_proc p where p.oid = to_regprocedure('public.delete_my_account(text)'))
  union all
  select 'audit', (select p.prosrc from pg_proc p where p.oid = to_regprocedure('private.write_system_audit(text, jsonb)'))
),
checks(section, item, ok, info) as (
  select '01 functions', f.sig || ' exists', f.oid is not null, ''
  from fns f
  union all
  select '02 private', f.sig || ' is SECURITY DEFINER with search_path = ''''',
         coalesce((select p.prosecdef and 'search_path=""' = any (p.proconfig) from pg_proc p where p.oid = f.oid), false), ''
  from fns f
  union all
  select '02 private', f.sig || ' is closed to ' || r.rolname,
         f.oid is not null and not has_function_privilege(r.rolname, f.oid, 'EXECUTE'), ''
  from fns f
  cross join (values ('anon'), ('authenticated'), ('service_role')) r(rolname)
  union all
  select '02 private', 'nobody but the owner has an EXECUTE grant on ' || f.sig,
         not exists (select 1 from pg_proc p
                     cross join lateral aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) x
                     where p.oid = f.oid and x.privilege_type = 'EXECUTE' and x.grantee <> p.proowner), ''
  from fns f
  union all
  select '03 retention', 'guest_retention_days() = 30',
         coalesce((select p.prosrc ~ 'select\s+30\M' from pg_proc p
                   where p.oid = to_regprocedure('private.guest_retention_days()')), false), ''
  union all
  select '04 deletion', 'delete_account_cascade: profile lock, then DELETE with the account kind in the condition',
         coalesce((select body ~* 'for\s+no\s+key\s+update'
                          and body ~* 'delete\s+from\s+auth\.users\s+u\s+where\s+u\.id\s*=\s*p_uid\s+and\s+u\.is_anonymous\s*=\s*p_expect_anonymous'
                   from src where name = 'cascade'), false), ''
  union all
  select '04 deletion', 'delete_my_account: A7.3 checks + delete_account_cascade(v_uid, false)',
         coalesce((select body ~* 'confirm_mismatch' and body ~* 'admin_account' and body ~* 'reauth_required'
                          and body ~* 'delete_account_cascade\s*\(\s*v_uid\s*,\s*false\s*\)'
                   from src where name = 'delete_my_account'), false), ''
  union all
  select '04 deletion', 'only delete_account_cascade deletes from auth.users',
         not exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                     where n.nspname in ('public', 'private') and p.prosrc ~* 'delete\s+from\s+auth\.users'
                       and p.oid is distinct from to_regprocedure('private.delete_account_cascade(uuid, boolean)')::oid),
         ''
  union all
  select '05 worker', 'anonymous only; skips roles, active tickets, identities; deletes via delete_account_cascade(r.uid, true)',
         coalesce((select body ~* 'u\.is_anonymous\s*=\s*true' and body ~* 'public\.user_roles'
                          and body ~* 'private\.merge_tickets' and body ~* 'auth\.identities'
                          and body ~* 'delete_account_cascade\s*\(\s*r\.uid\s*,\s*true\s*\)'
                   from src where name = 'worker'), false), ''
  union all
  select '05 worker', 'batch 1-1000, cutoff override needs a scope, lock_timeout 2s',
         coalesce((select body ~* 'invalid_batch_size' and body ~* 'p_batch_size\s*>\s*1000' and body ~* 'scope_required'
                   from src where name = 'worker'), false)
         and coalesce((select 'lock_timeout=2s' = any (p.proconfig) from pg_proc p
                       where p.oid = to_regprocedure('private.cleanup_guest_accounts_run(boolean, integer, uuid[], timestamp with time zone)')), false),
         ''
  union all
  select '05 worker', 'entry point defaults to dry run, batch 500',
         coalesce(pg_get_function_arguments(to_regprocedure('private.cleanup_guest_accounts(boolean, integer)'))
                  ~* 'p_dry_run boolean DEFAULT true, p_batch_size integer DEFAULT 500', false), ''
  union all
  select '06 audit', 'write_system_audit writes actor and target as null',
         coalesce((select body ~* 'values\s*\(\s*null\s*,\s*p_action\s*,\s*null' from src where name = 'audit'), false), ''
  union all
  select '06 audit', 'admin_audit.actor_user_id is nullable (system rows)',
         exists (select 1 from pg_attribute a
                 where a.attrelid = 'private.admin_audit'::regclass and a.attname = 'actor_user_id' and not a.attnotnull), ''
  union all
  select '07 deletion chain', con.conrelid::regclass::text || ' -> ' || con.confrelid::regclass::text
                              || ' is ON DELETE CASCADE or SET NULL',
         con.confdeltype in ('c', 'n'), 'confdeltype=' || con.confdeltype::text
  from pg_constraint con
  join pg_class cl on cl.oid = con.conrelid
  join pg_namespace n on n.oid = cl.relnamespace
  where con.contype = 'f' and n.nspname in ('public', 'private')
    and con.confrelid in ('auth.users'::regclass, 'public.profiles'::regclass,
                          'public.games'::regclass, 'public.rounds'::regclass)
  union all
  select '07 deletion chain', 'daily tables have no user foreign key',
         not exists (select 1 from pg_constraint con
                     where con.contype = 'f'
                       and con.conrelid in ('public.daily_challenges'::regclass, 'public.daily_challenge_images'::regclass)
                       and con.confrelid in ('auth.users'::regclass, 'public.profiles'::regclass, 'public.games'::regclass)), ''
  union all
  select '08 public', 'no clean-up function in public',
         not exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                     where n.nspname = 'public'
                       and p.proname ~* '(cleanup|guest|delete_account_cascade|system_audit|retention)'), ''
  union all
  select '08 public', 'exactly 9 policies in public',
         (select count(*) from pg_policies where schemaname = 'public') = 9,
         (select count(*)::text from pg_policies where schemaname = 'public')
  union all
  select '08 public', 'RLS enabled on ' || c.relname, c.relrowsecurity, ''
  from pg_class c join pg_namespace n on n.oid = c.relnamespace
  where n.nspname = 'public' and c.relkind in ('r', 'p')
  union all
  select '08 public', 'exactly 28 public functions executable by authenticated (A11.0a: + set_profile, check_nickname; A8.5: + 3)',
         (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
          where n.nspname = 'public' and has_function_privilege('authenticated', p.oid, 'EXECUTE')
            and not exists (select 1 from pg_depend d
                            where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e')) = 28,
         (select count(*)::text from pg_proc p join pg_namespace n on n.oid = p.pronamespace
          where n.nspname = 'public' and has_function_privilege('authenticated', p.oid, 'EXECUTE')
            and not exists (select 1 from pg_depend d
                            where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e'))
  union all
  select '09 info', 'pg_cron installed (information only; scheduling is a separate step)',
         true,
         coalesce((select 'installed ' || e.extversion from pg_extension e where e.extname = 'pg_cron'),
                  case when exists (select 1 from pg_available_extensions where name = 'pg_cron')
                       then 'available, not installed' else 'not available' end)
)
select '00 SUMMARY' as section,
       count(*) filter (where not ok) || ' problem(s) in ' || count(*) || ' checks' as item,
       count(*) filter (where not ok) = 0 as ok,
       '' as info
from checks
union all
select section, item, ok, info from checks
order by 1, 2;
