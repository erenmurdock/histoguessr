-- A3.1 security assertion. Fails the migration (and therefore the push) if the
-- scoring functions are missing, misconfigured or reachable by a client role.
-- Read-only checks.
--
-- Expected state after A3.1:
--   * private.haversine_km and private.score_round exist with the exact
--     argument types, IMMUTABLE, SECURITY DEFINER, search_path = ''
--   * EXECUTE on them only for the owner: not PUBLIC, anon, authenticated,
--     service_role (A3.2 RPCs owned by postgres will call them)
--   * private schema still has no USAGE/CREATE for anon, authenticated,
--     service_role or PUBLIC
--   * PUBLIC/anon/authenticated still cannot execute non-extension functions in public
--
-- NOTE: runs only once. Later parts add their own assertion migration; do not
-- edit this file.

do $$
declare
  problems text[] := '{}';
  r record;
  v_fn regprocedure;
  v_sig text;
begin
  -- 1. Functions exist with the expected properties
  foreach v_sig in array array[
    'private.haversine_km(double precision, double precision, double precision, double precision)',
    'private.score_round(integer, integer, double precision, double precision, double precision, '
      || 'integer, double precision, double precision, integer)'
  ]
  loop
    v_fn := to_regprocedure(v_sig);
    if v_fn is null then
      problems := problems || format('missing function %s', v_sig);
      continue;
    end if;

    for r in
      select p.provolatile, p.prosecdef, p.proconfig, p.proisstrict
      from pg_proc p
      where p.oid = v_fn
    loop
      if r.provolatile <> 'i' then
        problems := problems || format('%s must be IMMUTABLE (provolatile=%s)', v_sig, r.provolatile);
      end if;
      if not r.prosecdef then
        problems := problems || format('%s must be SECURITY DEFINER', v_sig);
      end if;
      if not coalesce('search_path=""' = any (r.proconfig), false) then
        problems := problems || format('%s must have search_path = '''' (config=%s)', v_sig, r.proconfig);
      end if;
      if r.proisstrict then
        problems := problems || format('%s must not be STRICT (NULL input must raise an error)', v_sig);
      end if;
    end loop;

    -- 2. EXECUTE only for the owner (explicit ACL, defaults included)
    for r in
      select coalesce(g.rolname, 'PUBLIC') as grantee
      from pg_proc p
      cross join lateral aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) x
      left join pg_roles g on g.oid = x.grantee
      where p.oid = v_fn
        and x.privilege_type = 'EXECUTE'
        and x.grantee <> p.proowner
    loop
      problems := problems || format('%s can execute %s', r.grantee, v_sig);
    end loop;

    -- 3. Effective EXECUTE (catches inherited memberships)
    for r in
      select rolname from (values ('anon'), ('authenticated'), ('service_role')) v(rolname)
      where has_function_privilege(rolname, v_fn, 'EXECUTE')
    loop
      problems := problems || format('%s effectively has EXECUTE on %s', r.rolname, v_sig);
    end loop;
  end loop;

  -- 4. private schema: nobody else may use it
  if to_regnamespace('private') is null then
    problems := problems || 'schema private is missing'::text;
  else
    for r in
      select rolname from (values ('anon'), ('authenticated'), ('service_role')) v(rolname)
      where has_schema_privilege(rolname, 'private', 'USAGE')
         or has_schema_privilege(rolname, 'private', 'CREATE')
    loop
      problems := problems || format('%s can use schema private', r.rolname);
    end loop;

    for r in
      select x.privilege_type
      from pg_namespace n
      cross join lateral aclexplode(coalesce(n.nspacl, acldefault('n', n.nspowner))) x
      where n.nspname = 'private'
        and x.grantee = 0
    loop
      problems := problems || format('PUBLIC has %s on schema private', r.privilege_type);
    end loop;
  end if;

  -- 5. Functions in public: not executable by PUBLIC/anon/authenticated
  --    (functions owned by extensions excluded)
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

  if cardinality(problems) > 0 then
    raise exception 'A3.1 security assertion failed: %', array_to_string(problems, '; ');
  end if;

  raise notice 'A3.1 security assertion passed.';
end;
$$;
