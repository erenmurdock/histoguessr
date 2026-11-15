-- A2.1 schema check (READ-ONLY: only SELECT statements, changes nothing).
--
-- Run in Supabase Dashboard -> SQL Editor after `supabase db push`.
-- Produces ONE result table, because the SQL Editor shows only the last result.
--   ok = true  -> as expected (or informational row)
--   ok = false -> problem; the first row (section 0 SUMMARY) counts them.
-- Sections: 1 tables, 2 RLS, 3 policies, 4 client grants, 5 effective client
-- access, 6 column grants, 7 service_role access, 8 functions, 9 default
-- privileges, 10 key constraints, 11 all constraints, 12 indexes, 13 triggers,
-- 14 enums, 15 lookup values.

with
expected_tables(name) as (
  values
    ('profiles'), ('user_roles'), ('eras'), ('regions'), ('images'),
    ('image_answers'), ('image_hints'), ('daily_challenges'),
    ('daily_challenge_images'), ('games'), ('game_era_filters'),
    ('rounds'), ('guesses')
),
expected_constraints(name) as (
  values
    ('images_ai_published_requires_checks'),
    ('images_ai_checks_only_for_ai'),
    ('images_storage_key_format'),
    ('images_id_kind_key'),
    ('image_answers_image_fkey'),
    ('image_answers_year_order'),
    ('image_answers_real_requires_attribution'),
    ('image_answers_ai_requires_metadata'),
    ('image_answers_real_has_no_ai_metadata'),
    ('image_hints_position_range'),
    ('daily_challenge_images_date_image_key'),
    ('daily_challenge_images_position_range'),
    ('games_daily_date_matches_mode'),
    ('games_filters_only_free'),
    ('rounds_game_image_key'),
    ('rounds_game_round_key'),
    ('rounds_hints_revealed_range'),
    ('guesses_pkey'),
    ('guesses_year_score_range'),
    ('guesses_location_score_range'),
    ('user_roles_pkey')
),
client_roles(rolname) as (values ('anon'), ('authenticated')),
privs(priv) as (
  values ('SELECT'), ('INSERT'), ('UPDATE'), ('DELETE'), ('TRUNCATE'), ('REFERENCES'), ('TRIGGER')
),
rel as (
  select c.oid, c.relname, c.relkind, c.relrowsecurity, c.relforcerowsecurity,
         c.relacl, c.relowner
  from pg_class c
  join pg_namespace n on n.oid = c.relnamespace
  where n.nspname = 'public'
    and c.relkind in ('r', 'p', 'v', 'm', 'f', 'S')
),
tbl as (select * from rel where relkind in ('r', 'p')),
checks(section, item, detail, ok) as (
  -- 1. tables exist / no unexpected relations
  select '01 tables', e.name,
         case when t.oid is null then 'MISSING' else 'present' end,
         t.oid is not null
  from expected_tables e
  left join tbl t on t.relname = e.name
  union all
  select '01 tables', r.relname::text, 'unexpected relation in public (relkind ' || r.relkind::text || ')', false
  from rel r
  where r.relname not in (select name from expected_tables)

  -- 2. RLS
  union all
  select '02 rls', t.relname::text,
         case when t.relrowsecurity then 'enabled' else 'DISABLED' end
           || case when t.relforcerowsecurity then ' (forced)' else '' end,
         t.relrowsecurity
  from tbl t

  -- 3. policies (0 expected in A2.1)
  union all
  select '03 policies', t.relname::text, count(p.policyname)::text || ' policies', count(p.policyname) = 0
  from tbl t
  left join pg_policies p on p.schemaname = 'public' and p.tablename = t.relname
  group by t.relname

  -- 4. explicit grants to PUBLIC / anon / authenticated (none expected)
  union all
  select '04 client_grants', r.relname::text,
         coalesce(g.rolname::text, 'PUBLIC') || ' has ' || x.privilege_type::text, false
  from rel r
  cross join lateral aclexplode(
    coalesce(r.relacl, acldefault(case when r.relkind = 'S' then 's'::"char" else 'r'::"char" end, r.relowner))
  ) x
  left join pg_roles g on g.oid = x.grantee
  where x.grantee = 0 or g.rolname in ('anon', 'authenticated')
  union all
  select '04 client_grants', '(all relations)', 'no grants to PUBLIC/anon/authenticated', true
  where not exists (
    select 1
    from rel r
    cross join lateral aclexplode(
      coalesce(r.relacl, acldefault(case when r.relkind = 'S' then 's'::"char" else 'r'::"char" end, r.relowner))
    ) x
    left join pg_roles g on g.oid = x.grantee
    where x.grantee = 0 or g.rolname in ('anon', 'authenticated')
  )

  -- 5. effective access (includes inherited role memberships)
  union all
  select '05 effective_client_access', t.relname::text,
         coalesce(
           string_agg(cr.rolname || ':' || pv.priv, ', ')
             filter (where has_table_privilege(cr.rolname, t.oid, pv.priv)),
           'none'
         ),
         not coalesce(bool_or(has_table_privilege(cr.rolname, t.oid, pv.priv)), false)
  from tbl t
  cross join client_roles cr
  cross join privs pv
  group by t.relname

  -- 6. column-level grants to client roles (none expected)
  union all
  select '06 column_grants', c.relname::text || '.' || a.attname::text,
         coalesce(g.rolname::text, 'PUBLIC') || ' has ' || x.privilege_type::text, false
  from pg_attribute a
  join pg_class c on c.oid = a.attrelid
  join pg_namespace n on n.oid = c.relnamespace
  cross join lateral aclexplode(a.attacl) x
  left join pg_roles g on g.oid = x.grantee
  where n.nspname = 'public'
    and a.attacl is not null
    and (x.grantee = 0 or g.rolname in ('anon', 'authenticated'))

  -- 7. service_role DML (expected on every table)
  union all
  select '07 service_role', t.relname::text,
         case when ok_all then 'select/insert/update/delete' else 'MISSING DML privileges' end,
         ok_all
  from (
    select t.relname,
           has_table_privilege('service_role', t.oid, 'SELECT')
           and has_table_privilege('service_role', t.oid, 'INSERT')
           and has_table_privilege('service_role', t.oid, 'UPDATE')
           and has_table_privilege('service_role', t.oid, 'DELETE') as ok_all
    from tbl t
  ) t

  -- 8. functions in public (non-extension) and who can execute them
  union all
  select '08 functions', p.oid::regprocedure::text,
         'executable by: ' || coalesce(
           (select string_agg(coalesce(g.rolname::text, 'PUBLIC'), ', '
                              order by coalesce(g.rolname::text, 'PUBLIC'))
            from aclexplode(coalesce(p.proacl, acldefault('f'::"char", p.proowner))) x
            left join pg_roles g on g.oid = x.grantee
            where x.privilege_type = 'EXECUTE'),
           'nobody'),
         not exists (
           select 1
           from aclexplode(coalesce(p.proacl, acldefault('f'::"char", p.proowner))) x
           left join pg_roles g on g.oid = x.grantee
           where x.privilege_type = 'EXECUTE'
             and (x.grantee = 0 or g.rolname in ('anon', 'authenticated'))
         )
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public'
    and not exists (
      select 1 from pg_depend d
      where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e'
    )

  -- 9. default privileges in public (postgres role): none for client roles
  union all
  select '09 default_privileges',
         pg_get_userbyid(d.defaclrole)::text || ' / objtype ' || d.defaclobjtype::text,
         coalesce(g.rolname::text, 'PUBLIC') || ' gets ' || x.privilege_type::text,
         coalesce(g.rolname::text, 'PUBLIC') not in ('anon', 'authenticated')
           or d.defaclrole <> 'postgres'::regrole
  from pg_default_acl d
  join pg_namespace n on n.oid = d.defaclnamespace
  cross join lateral aclexplode(d.defaclacl) x
  left join pg_roles g on g.oid = x.grantee
  where n.nspname = 'public'

  -- 10. key constraints present
  union all
  select '10 key_constraints', e.name::text,
         coalesce(pg_get_constraintdef(c.oid)::text, 'MISSING'),
         c.oid is not null
  from expected_constraints e
  left join pg_constraint c
    on c.conname = e.name and c.connamespace = 'public'::regnamespace
  union all
  select '10 key_constraints', 'games_one_daily_per_user_idx',
         coalesce((select indexdef from pg_indexes
                   where schemaname = 'public' and indexname = 'games_one_daily_per_user_idx'),
                  'MISSING'),
         exists (select 1 from pg_indexes
                 where schemaname = 'public' and indexname = 'games_one_daily_per_user_idx')

  -- 11. all constraints (informational)
  union all
  select '11 constraints', c.conrelid::regclass::text || '.' || c.conname::text,
         pg_get_constraintdef(c.oid), true
  from pg_constraint c
  where c.connamespace = 'public'::regnamespace
    and c.contype in ('p', 'f', 'u', 'c')

  -- 12. indexes (informational)
  union all
  select '12 indexes', i.tablename::text || '.' || i.indexname::text, i.indexdef::text, true
  from pg_indexes i
  where i.schemaname = 'public'

  -- 13. triggers (informational)
  union all
  select '13 triggers', tg.tgrelid::regclass::text || '.' || tg.tgname::text,
         'executes ' || tg.tgfoid::regprocedure::text, true
  from pg_trigger tg
  join pg_class c on c.oid = tg.tgrelid
  join pg_namespace n on n.oid = c.relnamespace
  where n.nspname = 'public' and not tg.tgisinternal

  -- 14. enums (informational)
  union all
  select '14 enums', t.typname::text,
         string_agg(e.enumlabel::text, ', ' order by e.enumsortorder), true
  from pg_type t
  join pg_enum e on e.enumtypid = t.oid
  where t.typnamespace = 'public'::regnamespace
  group by t.typname

  -- 15. lookup values (informational)
  union all
  select '15 lookups', 'eras',
         (select string_agg(id::text || case when is_active then '' else ' (inactive)' end, ', ' order by sort_order)
          from public.eras),
         true
  union all
  select '15 lookups', 'regions',
         (select string_agg(id::text || case when is_active then '' else ' (inactive)' end, ', ' order by sort_order)
          from public.regions),
         true
)
select section, item, detail, ok
from (
  select '00 SUMMARY' as section,
         'A2.1' as item,
         case when count(*) filter (where not ok) = 0
              then 'OK - all checks passed'
              else 'PROBLEM: ' || (count(*) filter (where not ok))::text || ' failing row(s), see ok = false'
         end as detail,
         count(*) filter (where not ok) = 0 as ok
  from checks
  union all
  select section, item, detail, ok from checks
) s
order by section, ok, item;
