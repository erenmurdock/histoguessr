-- A2.1 security assertion. Fails the migration (and therefore the push) if any
-- object in the public schema is reachable by client roles. Read-only checks.
--
-- Expected state after A2.1:
--   * every table in public has RLS enabled
--   * no policies exist in public (they arrive in A2.2)
--   * PUBLIC, anon and authenticated hold no privilege on any table, view,
--     sequence or column in public, and cannot execute any non-extension
--     function in public
--   * default privileges of postgres in public grant nothing to anon/authenticated
--   * service_role has select/insert/update/delete on every table
--
-- NOTE for A2.2: this file only runs once. A2.2 will add policies and grants on
-- purpose; it must not be "fixed" by editing this migration.

do $$
declare
  problems text[] := '{}';
  r record;
begin
  -- 1. RLS enabled on every table
  for r in
    select c.relname
    from pg_class c
    join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public'
      and c.relkind in ('r', 'p')
      and not c.relrowsecurity
  loop
    problems := problems || format('RLS disabled on %s', r.relname);
  end loop;

  -- 2. No policies yet
  for r in
    select tablename, count(*) as n
    from pg_policies
    where schemaname = 'public'
    group by tablename
  loop
    problems := problems || format('%s policies on %s', r.n, r.tablename);
  end loop;

  -- 3. Table / view / sequence privileges of client roles
  for r in
    select c.relname, coalesce(g.rolname, 'PUBLIC') as grantee, x.privilege_type
    from pg_class c
    join pg_namespace n on n.oid = c.relnamespace
    cross join lateral aclexplode(
      coalesce(c.relacl, acldefault(case when c.relkind = 'S' then 's' else 'r' end::"char", c.relowner))
    ) x
    left join pg_roles g on g.oid = x.grantee
    where n.nspname = 'public'
      and c.relkind in ('r', 'p', 'v', 'm', 'f', 'S')
      and (x.grantee = 0 or g.rolname in ('anon', 'authenticated'))
  loop
    problems := problems || format('%s has %s on %s', r.grantee, r.privilege_type, r.relname);
  end loop;

  -- 4. Column-level privileges of client roles
  for r in
    select c.relname, a.attname, coalesce(g.rolname, 'PUBLIC') as grantee, x.privilege_type
    from pg_attribute a
    join pg_class c on c.oid = a.attrelid
    join pg_namespace n on n.oid = c.relnamespace
    cross join lateral aclexplode(a.attacl) x
    left join pg_roles g on g.oid = x.grantee
    where n.nspname = 'public'
      and a.attacl is not null
      and (x.grantee = 0 or g.rolname in ('anon', 'authenticated'))
  loop
    problems := problems
      || format('%s has %s on column %s.%s', r.grantee, r.privilege_type, r.relname, r.attname);
  end loop;

  -- 5. Function execute privileges (functions owned by extensions excluded)
  for r in
    select p.oid::regprocedure::text as fn, coalesce(g.rolname, 'PUBLIC') as grantee
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    cross join lateral aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) x
    left join pg_roles g on g.oid = x.grantee
    where n.nspname = 'public'
      and x.privilege_type = 'EXECUTE'
      and (x.grantee = 0 or g.rolname in ('anon', 'authenticated'))
      and not exists (
        select 1 from pg_depend d
        where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e'
      )
  loop
    problems := problems || format('%s can execute %s', r.grantee, r.fn);
  end loop;

  -- 6. Default privileges of postgres in public
  for r in
    select d.defaclobjtype, g.rolname as grantee, x.privilege_type
    from pg_default_acl d
    join pg_namespace n on n.oid = d.defaclnamespace
    cross join lateral aclexplode(d.defaclacl) x
    join pg_roles g on g.oid = x.grantee
    where n.nspname = 'public'
      and d.defaclrole = 'postgres'::regrole
      and g.rolname in ('anon', 'authenticated')
  loop
    problems := problems || format(
      'default privilege %s for %s on new objects of type %s',
      r.privilege_type, r.grantee, r.defaclobjtype
    );
  end loop;

  -- 7. service_role can work with every table
  for r in
    select c.relname
    from pg_class c
    join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public'
      and c.relkind in ('r', 'p')
      and not (
        has_table_privilege('service_role', c.oid, 'SELECT')
        and has_table_privilege('service_role', c.oid, 'INSERT')
        and has_table_privilege('service_role', c.oid, 'UPDATE')
        and has_table_privilege('service_role', c.oid, 'DELETE')
      )
  loop
    problems := problems || format('service_role lacks DML on %s', r.relname);
  end loop;

  if cardinality(problems) > 0 then
    raise exception 'A2.1 security assertion failed: %', array_to_string(problems, '; ');
  end if;

  raise notice 'A2.1 security assertion passed.';
end;
$$;
