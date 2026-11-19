-- A7.2 schema check (READ-ONLY: only SELECT statements, changes nothing).
--
-- Run in Supabase Dashboard -> SQL Editor after `supabase db push --remote`.
-- Produces ONE result table:
--   ok = true  -> as expected
--   ok = false -> problem; the first row (00 SUMMARY) counts them.
--
-- Scope: public.create_merge_ticket(), public.claim_merge_ticket(text),
-- private.merge_tickets and the surface they must not change. Together with
-- a3_3_schema_check.sql / a5_5_schema_check.sql, which know fewer RPCs and
-- list the new ones under "other functions" as ok = false (expected; those
-- scripts are not changed). The migration's own assertion
-- (20261119100100_a7_2_security_assert.sql) enforces the same rules.

with
fns(sig, oid) as (
  values ('public.create_merge_ticket()', to_regprocedure('public.create_merge_ticket()')::oid),
         ('public.claim_merge_ticket(text)', to_regprocedure('public.claim_merge_ticket(text)')::oid)
),
checks(section, item, ok, info) as (
  select '01 function', f.sig || ' exists', f.oid is not null, '' from fns f
  union all
  select '01 function', f.sig || ': SECURITY DEFINER, search_path empty, not STRICT, owner postgres, returns '
                        || case when f.sig like 'public.create%' then 'text' else 'jsonb' end,
         coalesce((select p.prosecdef and not p.proisstrict and 'search_path=""' = any (p.proconfig)
                          and pg_get_userbyid(p.proowner) = 'postgres'
                          and p.prorettype = (case when f.sig like 'public.create%' then 'text' else 'jsonb' end)::regtype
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
  select '03 body', 'create_merge_ticket reads auth.users.is_anonymous, hashes the token, no JWT claim',
         coalesce((select p.prosrc ~* 'auth\.users' and p.prosrc ~* 'is_anonymous' and p.prosrc ~* 'token_hash'
                          and p.prosrc ~* 'too_many_tickets' and p.prosrc !~* 'jwt'
                   from pg_proc p where p.oid = to_regprocedure('public.create_merge_ticket()')), false), ''
  union all
  select '03 body', 'claim_merge_ticket: table-based is_anonymous, locks ticket, one error, no user_roles, no JWT',
         coalesce((select p.prosrc ~* 'auth\.users' and p.prosrc ~* 'is_anonymous' and p.prosrc ~* 'for\s+update'
                          and p.prosrc ~* 'ticket_invalid' and p.prosrc ~* 'not_permanent'
                          and p.prosrc !~* 'user_roles' and p.prosrc !~* 'jwt'
                   from pg_proc p where p.oid = to_regprocedure('public.claim_merge_ticket(text)')), false), ''
  union all
  select '04 table', 'private.merge_tickets exists with RLS on and no policy',
         to_regclass('private.merge_tickets') is not null
         and coalesce((select c.relrowsecurity from pg_class c where c.oid = to_regclass('private.merge_tickets')), false)
         and not exists (select 1 from pg_policies where schemaname = 'private'), ''
  union all
  select '04 table', r.rolname || ' has no privilege on private.merge_tickets',
         to_regclass('private.merge_tickets') is not null
         and not has_table_privilege(r.rolname, 'private.merge_tickets', 'SELECT')
         and not has_table_privilege(r.rolname, 'private.merge_tickets', 'INSERT')
         and not has_table_privilege(r.rolname, 'private.merge_tickets', 'UPDATE')
         and not has_table_privilege(r.rolname, 'private.merge_tickets', 'DELETE'), ''
  from (values ('anon'), ('authenticated'), ('service_role')) r(rolname)
  union all
  select '04 table', 'schema private closed to anon/authenticated/service_role',
         not exists (select 1 from (values ('anon'), ('authenticated'), ('service_role')) r(rolname)
                     where has_schema_privilege(r.rolname, 'private', 'USAGE')), ''
  union all
  select '05 client access', 'authenticated has no SELECT on ' || t.name,
         not has_table_privilege('authenticated', 'public.' || t.name, 'SELECT'), ''
  from (values ('images'), ('image_answers'), ('image_hints'),
               ('daily_challenges'), ('daily_challenge_images')) t(name)
  union all
  select '06 policies', 'exactly 9 policies in public',
         (select count(*) from pg_policies where schemaname = 'public') = 9,
         (select count(*)::text from pg_policies where schemaname = 'public')
  union all
  select '07 rls', 'RLS enabled on ' || c.relname, c.relrowsecurity, ''
  from pg_class c join pg_namespace n on n.oid = c.relnamespace
  where n.nspname = 'public' and c.relkind in ('r', 'p')
  union all
  select '08 rpc count', 'exactly 10 public functions executable by authenticated (the 10 RPCs)',
         (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
          where n.nspname = 'public' and has_function_privilege('authenticated', p.oid, 'EXECUTE')
            and not exists (select 1 from pg_depend d
                            where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e')) = 10,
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
