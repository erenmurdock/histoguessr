-- A8.6: higher upload limits for admins.
--
--   * public.admin_reserve_upload(): at most 1000 reservations per hour (was 60)
--     and 200 open ones (was 20) per admin. The body is the A8.3 body, only
--     these two numbers changed; the error is still 55000 too_many_uploads.
--   * No new function, table or privilege; the public RPC count stays 28.
--
-- Needs A8.3 (private.image_uploads, public.admin_reserve_upload).
-- Re-running is safe (create or replace).

do $pre$
begin
  if to_regprocedure('public.admin_reserve_upload()') is null
     or to_regclass('private.image_uploads') is null then
    raise exception 'A8.6 needs the A8.3 migrations first (public.admin_reserve_upload).';
  end if;
end
$pre$;

create or replace function public.admin_reserve_upload()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid;
  v_recent integer;
  v_open integer;
  v_key text;
  v_row private.image_uploads%rowtype;
begin
  v_uid := private.require_admin();

  -- one reservation at a time per admin: the counts below stay exact
  perform pg_advisory_xact_lock(hashtextextended('histoguessr:upload-reserve:' || v_uid::text, 0));
  select count(*) filter (where u.created_at > now() - interval '1 hour'),
         count(*) filter (where u.used_at is null and u.expires_at > now())
  into v_recent, v_open
  from private.image_uploads u
  where u.created_by = v_uid;
  if v_recent >= 1000 or v_open >= 200 then
    perform private.raise_error('55000', 'too_many_uploads');
  end if;

  loop
    v_key := encode(extensions.gen_random_bytes(16), 'hex') || '.webp';
    exit when not exists (select 1 from public.images i where i.storage_key = v_key)
          and not exists (select 1 from private.image_uploads u where u.storage_key = v_key);
  end loop;

  insert into private.image_uploads (storage_key, created_by, created_at, expires_at)
  values (v_key, v_uid, now(), now() + interval '24 hours')
  returning * into v_row;

  perform private.write_admin_audit('image.upload_reserve', v_row.id::text,
                                    jsonb_build_object('storage_key', v_key));

  return jsonb_build_object('upload_id', v_row.id, 'storage_key', v_key, 'expires_at', v_row.expires_at);
end;
$$;

comment on function public.admin_reserve_upload() is
  'A8.3 RPC (admin + aal2): a new random storage key for one upload (24 hours; at most 200 open and 1000 per hour per admin, A8.6). Audited.';

revoke all on function public.admin_reserve_upload() from public, anon, authenticated, service_role;
grant execute on function public.admin_reserve_upload() to authenticated;

-- Assertion: the new limits are in place and nothing else about the function
-- (security definer, empty search_path, owner, privileges) changed.
do $assert$
declare
  v_problems text[] := '{}';
  v_fn pg_proc%rowtype;
begin
  select * into strict v_fn from pg_proc
  where oid = 'public.admin_reserve_upload()'::regprocedure;

  if v_fn.prosrc !~ 'v_recent >= 1000 or v_open >= 200 then' then
    v_problems := v_problems || 'limits are not 1000 per hour / 200 open'::text;
  end if;
  if v_fn.prosrc !~ '55000'', ''too_many_uploads' then
    v_problems := v_problems || 'error too_many_uploads missing'::text;
  end if;
  if v_fn.prosrc !~ '^\s*declare[^;]*;.*begin\s+v_uid := private\.require_admin\(\);' then
    v_problems := v_problems || 'require_admin() is not the first statement'::text;
  end if;
  if not v_fn.prosecdef then
    v_problems := v_problems || 'not security definer'::text;
  end if;
  if v_fn.proconfig is distinct from array['search_path=""'] then
    v_problems := v_problems || 'search_path is not empty'::text;
  end if;
  if v_fn.proowner <> 'postgres'::regrole then
    v_problems := v_problems || 'owner is not postgres'::text;
  end if;
  if not has_function_privilege('authenticated', v_fn.oid, 'execute') then
    v_problems := v_problems || 'authenticated cannot execute'::text;
  end if;
  if has_function_privilege('anon', v_fn.oid, 'execute')
     or has_function_privilege('service_role', v_fn.oid, 'execute')
     or exists (select 1 from aclexplode(v_fn.proacl) x where x.grantee = 0) then
    v_problems := v_problems || 'anon, service_role or PUBLIC can execute'::text;
  end if;

  if cardinality(v_problems) > 0 then
    raise exception 'A8.6 assertion failed: %', array_to_string(v_problems, '; ');
  end if;
  raise notice 'A8.6 assertion passed.';
end
$assert$;
