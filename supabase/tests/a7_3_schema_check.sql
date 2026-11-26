-- A7.3 schema check (READ-ONLY: only SELECT statements, changes nothing).
--
-- Run in Supabase Dashboard -> SQL Editor after `supabase db push --remote`.
-- Produces ONE result table:
--   ok = true  -> as expected
--   ok = false -> problem; the first row (00 SUMMARY) counts them.
--
-- Scope: public.get_profile_overview(), public.export_my_data(),
-- public.delete_my_account(text), private.require_permanent_uid(), the display
-- name constraint, the deletion chain (foreign keys) and the surface they must
-- not change. Earlier schema checks know fewer RPCs and list the new ones under
-- "other functions" as ok = false (expected). The migration's own assertion
-- (20261120100100_a7_3_security_assert.sql) enforces the same rules.

with
fns(sig, oid, ret) as (
  values ('public.get_profile_overview()', to_regprocedure('public.get_profile_overview()')::oid, 'jsonb'),
         ('public.export_my_data()', to_regprocedure('public.export_my_data()')::oid, 'jsonb'),
         ('public.delete_my_account(text)', to_regprocedure('public.delete_my_account(text)')::oid, 'void')
),
checks(section, item, ok, info) as (
  select '01 function', f.sig || ' exists', f.oid is not null, '' from fns f
  union all
  select '01 function', f.sig || ': SECURITY DEFINER, search_path empty, not STRICT, owner postgres, returns ' || f.ret,
         coalesce((select p.prosecdef and not p.proisstrict and 'search_path=""' = any (p.proconfig)
                          and pg_get_userbyid(p.proowner) = 'postgres'
                          and p.prorettype = f.ret::regtype
                   from pg_proc p where p.oid = f.oid), false), ''
  from fns f
  union all
  select '02 execute', f.sig || ': authenticated can execute',
         coalesce(has_function_privilege('authenticated', f.oid, 'EXECUTE'), false), ''
  from fns f
  union all
  select '02 execute', f.sig || ': ' || r.rolname || ' cannot execute',
         not coalesce(has_function_privilege(r.rolname, f.oid, 'EXECUTE'), false), ''
  from fns f cross join (values ('anon'), ('service_role')) r(rolname)
  union all
  select '02 execute', f.sig || ': PUBLIC has no EXECUTE',
         not exists (
           select 1 from pg_proc p
           cross join lateral aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) x
           where p.oid = f.oid and x.grantee = 0 and x.privilege_type = 'EXECUTE'), ''
  from fns f
  union all
  select '03 body', f.sig || ': requires a permanent account, no JWT claim, no internal / secret field',
         coalesce((select p.prosrc ~* 'require_permanent_uid' and p.prosrc !~* 'jwt'
                          and p.prosrc !~* '(ai_prompt|ai_model|internal_title|storage_key|merge_tickets|granted_by|image_hints)'
                   from pg_proc p where p.oid = f.oid), false), ''
  from fns f
  union all
  select '03 body', 'overview and export read answers only for completed games',
         coalesce((select p.prosrc ~* 'status\s*=\s*''completed'''
                   from pg_proc p where p.oid = to_regprocedure('public.get_profile_overview()')), false)
         and coalesce((select p.prosrc ~* 'status\s*=\s*''completed'''
                       from pg_proc p where p.oid = to_regprocedure('public.export_my_data()')), false), ''
  union all
  select '03 body', 'delete_my_account: confirmation, admin role, fresh sign-in, auth.users delete',
         coalesce((select p.prosrc ~* 'confirm_mismatch' and p.prosrc ~* 'admin_account'
                          and p.prosrc ~* 'reauth_required' and p.prosrc ~* 'last_sign_in_at'
                          -- A10.6: the deletion step moved to private.delete_account_cascade
                          and (p.prosrc ~* 'delete\s+from\s+auth\.users'
                               or p.prosrc ~* 'delete_account_cascade\s*\(\s*v_uid\s*,\s*false\s*\)')
                   from pg_proc p where p.oid = to_regprocedure('public.delete_my_account(text)')), false), ''
  union all
  select '04 private', 'private.require_permanent_uid exists, SECURITY DEFINER, closed to clients',
         coalesce((select p.prosecdef and 'search_path=""' = any (p.proconfig)
                          and p.prosrc ~* 'is_anonymous' and p.prosrc !~* 'jwt'
                   from pg_proc p where p.oid = to_regprocedure('private.require_permanent_uid()')), false)
         and not coalesce(has_function_privilege('authenticated', to_regprocedure('private.require_permanent_uid()'), 'EXECUTE'), true)
         and not coalesce(has_function_privilege('anon', to_regprocedure('private.require_permanent_uid()'), 'EXECUTE'), true)
         and not coalesce(has_function_privilege('service_role', to_regprocedure('private.require_permanent_uid()'), 'EXECUTE'), true), ''
  union all
  select '05 display name', 'constraint profiles_display_name_no_control exists (NOT VALID is expected)',
         exists (select 1 from pg_constraint where conname = 'profiles_display_name_no_control'
                 and conrelid = 'public.profiles'::regclass), ''
  union all
  select '05 display name', 'constraint profiles_display_name_check (trim, 2-30) still exists',
         exists (select 1 from pg_constraint where conname = 'profiles_display_name_check'
                 and conrelid = 'public.profiles'::regclass), ''
  union all
  select '05 display name', 'merge_tickets: used_by SET NULL cannot break a CHECK (merge_tickets_used_together gone, used_consistent present)',
         not exists (select 1 from pg_constraint where conname = 'merge_tickets_used_together'
                     and conrelid = 'private.merge_tickets'::regclass)
         and exists (select 1 from pg_constraint where conname = 'merge_tickets_used_consistent'
                     and conrelid = 'private.merge_tickets'::regclass), ''
  union all
  select '06 deletion chain', con.conrelid::regclass::text || ' -> ' || con.confrelid::regclass::text
                              || ' is ON DELETE CASCADE or SET NULL',
         con.confdeltype in ('c', 'n'), 'confdeltype=' || con.confdeltype::text
  from pg_constraint con
  join pg_class cl on cl.oid = con.conrelid
  join pg_namespace n on n.oid = cl.relnamespace
  where con.contype = 'f' and n.nspname in ('public', 'private')
    and con.confrelid in ('auth.users'::regclass, 'public.profiles'::regclass,
                          'public.games'::regclass, 'public.rounds'::regclass)
  union all
  select '07 client access', 'authenticated has no SELECT on ' || t.name,
         not has_table_privilege('authenticated', 'public.' || t.name, 'SELECT'), ''
  from (values ('images'), ('image_answers'), ('image_hints'),
               ('daily_challenges'), ('daily_challenge_images')) t(name)
  union all
  select '08 policies', 'exactly 9 policies in public',
         (select count(*) from pg_policies where schemaname = 'public') = 9,
         (select count(*)::text from pg_policies where schemaname = 'public')
  union all
  select '09 rls', 'RLS enabled on ' || c.relname, c.relrowsecurity, ''
  from pg_class c join pg_namespace n on n.oid = c.relnamespace
  where n.nspname = 'public' and c.relkind in ('r', 'p')
  union all
  select '10 rpc count', 'exactly 13 public functions executable by authenticated (the 13 RPCs)',
         (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
          where n.nspname = 'public' and has_function_privilege('authenticated', p.oid, 'EXECUTE')
            and not exists (select 1 from pg_depend d
                            where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e')) = 13,
         (select count(*)::text from pg_proc p join pg_namespace n on n.oid = p.pronamespace
          where n.nspname = 'public' and has_function_privilege('authenticated', p.oid, 'EXECUTE')
            and not exists (select 1 from pg_depend d
                            where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e'))
)
select '00 SUMMARY' as section,
       count(*) filter (where not ok) || ' problem(s) in ' || count(*) || ' checks' as item,
       count(*) filter (where not ok) = 0 as ok,
       '' as info
from checks
union all
select section, item, ok, info from checks
order by 1, 2;
