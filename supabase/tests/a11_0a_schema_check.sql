-- A11.0a schema check (READ-ONLY: only SELECT statements, changes nothing;
-- no RPC is called).
--
-- Run in Supabase Dashboard -> SQL Editor after `supabase db push --remote`.
-- Produces ONE result table (the SQL Editor shows only the last result):
--   ok = true  -> as expected
--   ok = false -> problem; the first row (00 SUMMARY) counts them.
--
-- Scope: the A11.0a nickname / avatar surface (profile columns, unique index,
-- column privileges, update policy, the private name functions and tables,
-- the two new RPCs, the back-fill audit row) plus the surface it must not
-- change (28 public RPCs after A8.5, 9 policies, RLS). Names are never shown: row 07
-- reports counts only.

with
fns(sig, oid) as (
  select s, to_regprocedure(s)::oid
  from unnest(array[
    'private.nickname_clean(text)',
    'private.nickname_problem(text)',
    'private.nickname_key(text)',
    'private.nickname_filter_key(text)',
    'private.nickname_exact_candidates(text)',
    'private.nickname_block_kind(text)',
    'private.nickname_rule_problem(text)',
    'private.guest_nickname()',
    'private.backfill_guest_nicknames()',
    'private.nickname_change_state(uuid)',
    'private.profile_identity_view(uuid)',
    'private.handle_new_user()'
  ]) s
),
rpcs(sig, oid) as (
  select s, to_regprocedure(s)::oid
  from unnest(array['public.set_profile(text, integer)', 'public.check_nickname(text)']) s
),
tbls(name) as (
  select unnest(array['private.nickname_blocklist', 'private.nickname_changes', 'private.nickname_check_counters'])
),
checks(section, item, ok, info) as (
  select '01 functions', f.sig || ' exists', f.oid is not null, ''
  from fns f
  union all
  select '01 functions', f.sig || ' is SECURITY DEFINER with search_path = '''' and closed to clients',
         coalesce((select p.prosecdef and 'search_path=""' = any (p.proconfig) from pg_proc p where p.oid = f.oid), false)
         and not has_function_privilege('anon', f.oid, 'EXECUTE')
         and not has_function_privilege('authenticated', f.oid, 'EXECUTE')
         and not has_function_privilege('service_role', f.oid, 'EXECUTE'), ''
  from fns f
  union all
  select '02 rpc', r.sig || ' exists, SECURITY DEFINER, search_path = '''', returns jsonb',
         coalesce((select p.prosecdef and 'search_path=""' = any (p.proconfig) and not p.proisstrict
                          and p.prorettype = 'jsonb'::regtype
                   from pg_proc p where p.oid = r.oid), false), ''
  from rpcs r
  union all
  select '02 rpc', r.sig || ' is executable by authenticated only',
         r.oid is not null and has_function_privilege('authenticated', r.oid, 'EXECUTE')
         and not has_function_privilege('anon', r.oid, 'EXECUTE')
         and not has_function_privilege('service_role', r.oid, 'EXECUTE'), ''
  from rpcs r
  union all
  select '02 rpc', 'set_profile: permanent check, row lock, then change count',
         coalesce((select position('require_permanent_uid' in lower(p.prosrc)) > 0
                          and position('require_permanent_uid' in lower(p.prosrc)) < position('for no key update' in lower(p.prosrc))
                          and position('for no key update' in lower(p.prosrc)) < position('from private.nickname_changes' in lower(p.prosrc))
                   from pg_proc p where p.oid = to_regprocedure('public.set_profile(text, integer)')), false), ''
  union all
  select '03 profiles', 'column ' || c || ' exists',
         exists (select 1 from information_schema.columns
                 where table_schema = 'public' and table_name = 'profiles' and column_name = c), ''
  from unnest(array['avatar_id', 'nickname_key', 'nickname_set_at']) c
  union all
  select '03 profiles', 'avatar_id is NOT NULL with a 1-12 check',
         exists (select 1 from pg_attribute a where a.attrelid = 'public.profiles'::regclass
                 and a.attname = 'avatar_id' and a.attnotnull)
         and exists (select 1 from pg_constraint where conname = 'profiles_avatar_id_check'
                     and conrelid = 'public.profiles'::regclass), ''
  union all
  select '03 profiles', 'unique partial index on nickname_key',
         exists (select 1 from pg_indexes where schemaname = 'public' and indexname = 'profiles_nickname_key_uidx'
                 and indexdef ~* 'unique' and indexdef ~* '\(nickname_key\)' and indexdef ~* 'nickname_key is not null'), ''
  union all
  select '03 profiles', 'no profiles CHECK calls a private function',
         not exists (select 1 from pg_constraint con where con.conrelid = 'public.profiles'::regclass
                     and con.contype = 'c' and pg_get_constraintdef(con.oid) ~* 'private\.'), ''
  union all
  select '03 profiles', 'the A2.1 / A7.3 display name constraints still exist',
         exists (select 1 from pg_constraint where conname = 'profiles_display_name_check')
         and exists (select 1 from pg_constraint where conname = 'profiles_display_name_no_control'), ''
  union all
  select '04 privileges', 'authenticated may UPDATE profiles.locale',
         has_column_privilege('authenticated', 'public.profiles', 'locale', 'UPDATE'), ''
  union all
  select '04 privileges', 'authenticated may not write profiles.' || c,
         not has_column_privilege('authenticated', 'public.profiles', c, 'UPDATE')
         and not has_column_privilege('authenticated', 'public.profiles', c, 'INSERT'), ''
  from unnest(array['display_name', 'avatar_id', 'nickname_key', 'nickname_set_at', 'user_id', 'created_at']) c
  union all
  select '04 privileges', 'profiles_update_own checks only the own row (no display_name condition)',
         coalesce((select p.with_check !~* 'display_name' and p.with_check ~* 'auth\.uid\(\)'
                   from pg_policies p where p.schemaname = 'public' and p.tablename = 'profiles'
                     and p.policyname = 'profiles_update_own'), false), ''
  union all
  select '05 private tables', t.name || ' exists with RLS and no client grant',
         to_regclass(t.name) is not null
         and coalesce((select c.relrowsecurity from pg_class c where c.oid = to_regclass(t.name)), false)
         and not exists (select 1 from pg_class c
                         cross join lateral aclexplode(coalesce(c.relacl, acldefault('r', c.relowner))) x
                         where c.oid = to_regclass(t.name) and x.grantee <> c.relowner), ''
  from tbls t
  union all
  select '05 private tables', 'nickname_changes stores no name',
         (select array_agg(column_name::text order by column_name::text) from information_schema.columns
          where table_schema = 'private' and table_name = 'nickname_changes')
         = array['changed_at', 'counted', 'id', 'user_id'], ''
  union all
  select '06 block list', 'at least the 77 seed terms',
         (select count(*) from private.nickname_blocklist) >= 77,
         (select count(*)::text || ' terms (' || count(*) filter (where kind = 'reserved') || ' reserved, '
                 || count(*) filter (where match = 'contains') || ' contains)' from private.nickname_blocklist)
  union all
  select '06 block list', 'probe: admin / 4dm1n / Ali Sik refused, Badminton / Moda / Kasif pass',
         private.nickname_rule_problem('admin') = 'nickname_reserved'
         and private.nickname_rule_problem('4dm1n') = 'nickname_reserved'
         and private.nickname_rule_problem('Ali Sik') = 'nickname_reserved'
         and private.nickname_rule_problem('Badminton') is null
         and private.nickname_rule_problem('Moda') is null
         and private.nickname_rule_problem('Kasif') is null, ''
  union all
  select '07 back-fill', 'profile.backfill audit row: updated_at checksum unchanged',
         exists (select 1 from private.admin_audit a where a.action = 'profile.backfill'
                 and a.actor_user_id is null and a.target_id is null
                 and a.detail ? 'updated_at_md5_before'
                 and a.detail ->> 'updated_at_md5_before' = a.detail ->> 'updated_at_md5_after'),
         coalesce((select 'rows=' || (a.detail ->> 'rows') from private.admin_audit a
                   where a.action = 'profile.backfill' order by a.id desc limit 1), 'no audit row')
  union all
  select '07 back-fill', 'every profile has a display name',
         not exists (select 1 from public.profiles where display_name is null),
         (select count(*)::text || ' without a name' from public.profiles where display_name is null)
  union all
  select '07 back-fill', 'the profile updated_at trigger is enabled',
         exists (select 1 from pg_trigger where tgname = 'profiles_set_updated_at'
                 and tgrelid = 'public.profiles'::regclass and tgenabled = 'O'), ''
  union all
  select '07 back-fill', 'chosen keys are consistent with the names (count of mismatches)',
         not exists (select 1 from public.profiles p
                     where p.nickname_key is not null
                       and p.nickname_key is distinct from private.nickname_key(p.display_name)),
         (select count(*)::text || ' permanent accounts, ' || count(*) filter (where p.nickname_set_at is null) || ' pending setup'
          from public.profiles p join auth.users u on u.id = p.user_id and not u.is_anonymous)
  union all
  select '08 public', 'exactly 9 policies in public',
         (select count(*) from pg_policies where schemaname = 'public') = 9,
         (select count(*)::text from pg_policies where schemaname = 'public')
  union all
  select '08 public', 'RLS enabled on ' || c.relname, c.relrowsecurity, ''
  from pg_class c join pg_namespace n on n.oid = c.relnamespace
  where n.nspname = 'public' and c.relkind in ('r', 'p')
  union all
  select '08 public', 'exactly 28 public functions executable by authenticated (A8.5: + 3)',
         (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
          where n.nspname = 'public' and has_function_privilege('authenticated', p.oid, 'EXECUTE')
            and not exists (select 1 from pg_depend d
                            where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e')) = 28,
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
