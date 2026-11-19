-- A8.1 admin role, MFA gate and admin audit log.
--
--   * Who is an admin: a row (user_id, 'admin') in public.user_roles AND a
--     permanent account (auth.users.is_anonymous read from the TABLE). Roles
--     are granted / removed by hand in the SQL Editor; no RPC can do it and no
--     client role can write user_roles (unchanged since A2.2).
--   * Admin RPCs need an MFA-verified session: JWT claim aal = 'aal2'.
--     private.require_admin() raises one of two fixed codes:
--       42501 admin_required  no session, guest, or no admin role (all the same)
--       42501 mfa_required    admin, but the session is not aal2
--     A non-admin never sees mfa_required, so nothing reveals who is an admin.
--   * public.get_admin_status(): {is_admin, mfa_enrolled, aal} for the caller
--     only (menu / redirect on the client). No image or answer data.
--   * public.admin_list_images(limit, offset): first admin read RPC (A8.2
--     widens it). Returns answer fields; reads are NOT audited.
--   * private.admin_audit: who / when / action / target / short detail; A8.3
--     write RPCs log here through private.write_admin_audit(). No client role
--     (service_role included) has any access.

do $$
begin
  if not has_table_privilege('postgres', 'auth.mfa_factors', 'SELECT') then
    raise exception 'A8.1 needs SELECT on auth.mfa_factors for the migration owner';
  end if;
end;
$$;

-- ---------------------------------------------------------------------------
-- private.admin_audit
-- ---------------------------------------------------------------------------
create table private.admin_audit (
  id bigint generated always as identity primary key,
  -- Nullable on purpose: ON DELETE SET NULL keeps the log row when the
  -- account is deleted (a NOT NULL here would block the deletion).
  actor_user_id uuid references auth.users (id) on delete set null,
  action text not null,
  target_id text,
  detail jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  constraint admin_audit_action_format check (action ~ '^[a-z][a-z0-9_.]{2,63}$'),
  constraint admin_audit_target_length check (target_id is null or char_length(target_id) between 1 and 100),
  constraint admin_audit_detail_object check (jsonb_typeof(detail) = 'object'),
  constraint admin_audit_detail_size check (octet_length(detail::text) <= 4096)
);

comment on table private.admin_audit is
  'A8.1: log of admin WRITE operations (A8.3 onwards). Reads are not logged. No client access.';

create index admin_audit_created_at_idx on private.admin_audit (created_at desc);
create index admin_audit_actor_idx on private.admin_audit (actor_user_id);

alter table private.admin_audit enable row level security;
revoke all on table private.admin_audit from public, anon, authenticated, service_role;

-- ---------------------------------------------------------------------------
-- Helpers (private; owner only)
-- ---------------------------------------------------------------------------

-- The session's authenticator assurance level (JWT claim 'aal'; signed by
-- Supabase Auth). The only place that reads it.
create function private.session_aal()
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select auth.jwt() ->> 'aal'
$$;

-- Admin = admin role row AND a permanent account (table, not JWT claim).
create function private.is_admin(p_uid uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select p_uid is not null
     and exists (select 1 from public.user_roles ur where ur.user_id = p_uid and ur.role = 'admin')
     and exists (select 1 from auth.users u where u.id = p_uid and u.is_anonymous = false)
$$;

-- A verified TOTP factor exists for the user.
create function private.mfa_enrolled(p_uid uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select p_uid is not null
     and exists (
       select 1 from auth.mfa_factors f
       where f.user_id = p_uid and f.factor_type = 'totp' and f.status = 'verified'
     )
$$;

-- The calling admin's id, or 42501 admin_required / mfa_required.
create function private.require_admin()
returns uuid
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
begin
  if not private.is_admin(v_uid) then
    perform private.raise_error('42501', 'admin_required');
  end if;
  if private.session_aal() is distinct from 'aal2' then
    perform private.raise_error('42501', 'mfa_required');
  end if;
  return v_uid;
end;
$$;

-- Appends one audit row for the calling user (A8.3 write RPCs call it after
-- require_admin()).
create function private.write_admin_audit(p_action text, p_target_id text, p_detail jsonb)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    perform private.raise_error('42501', 'not_authenticated');
  end if;
  insert into private.admin_audit (actor_user_id, action, target_id, detail)
  values (v_uid, p_action, p_target_id, coalesce(p_detail, '{}'::jsonb));
end;
$$;

revoke all on function private.session_aal() from public, anon, authenticated, service_role;
revoke all on function private.is_admin(uuid) from public, anon, authenticated, service_role;
revoke all on function private.mfa_enrolled(uuid) from public, anon, authenticated, service_role;
revoke all on function private.require_admin() from public, anon, authenticated, service_role;
revoke all on function private.write_admin_audit(text, text, jsonb) from public, anon, authenticated, service_role;

-- ---------------------------------------------------------------------------
-- public.get_admin_status()
-- ---------------------------------------------------------------------------
create function public.get_admin_status()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_admin boolean := private.is_admin(v_uid);
begin
  return jsonb_build_object(
    'is_admin', v_admin,
    -- Only meaningful (and only told) for admins.
    'mfa_enrolled', v_admin and private.mfa_enrolled(v_uid),
    'aal', private.session_aal()
  );
end;
$$;

comment on function public.get_admin_status() is
  'A8.1 RPC: is the caller an admin, has a verified TOTP factor, current aal. No image or answer data; never raises for a signed-in caller.';

-- ---------------------------------------------------------------------------
-- public.admin_list_images(limit, offset)
-- ---------------------------------------------------------------------------
create function public.admin_list_images(p_limit integer default 50, p_offset integer default 0)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_total integer;
  v_items jsonb;
begin
  perform private.require_admin();

  if p_limit is null or p_limit < 1 or p_limit > 200 then
    perform private.raise_error('22023', 'invalid_limit');
  end if;
  if p_offset is null or p_offset < 0 then
    perform private.raise_error('22023', 'invalid_offset');
  end if;

  select count(*)::integer into v_total from public.images;

  select coalesce(jsonb_agg(t.j order by t.created_at desc, t.id), '[]'::jsonb)
  into v_items
  from (
    select i.id, i.created_at,
           jsonb_build_object(
             'id', i.id,
             'kind', i.kind,
             'status', i.status,
             'era_id', i.era_id,
             'region_id', i.region_id,
             'country_code', i.country_code,
             'storage_key', i.storage_key,
             'width', i.width,
             'height', i.height,
             'internal_title', i.internal_title,
             'ai_checks', jsonb_build_object(
               'clothing', i.ai_check_clothing,
               'architecture', i.ai_check_architecture,
               'objects_text', i.ai_check_objects_text),
             'created_at', i.created_at,
             'updated_at', i.updated_at,
             'hint_count', (select count(*)::integer from public.image_hints h where h.image_id = i.id),
             'answer', (
               select jsonb_build_object(
                        'year_min', a.year_min, 'year_max', a.year_max,
                        'lat', a.lat, 'lng', a.lng,
                        'acceptance_radius_km', a.acceptance_radius_km,
                        'location_label_tr', a.location_label_tr, 'location_label_en', a.location_label_en,
                        'result_title_tr', a.result_title_tr, 'result_title_en', a.result_title_en,
                        'source_url', a.source_url, 'author', a.author, 'license', a.license,
                        'ai_model', a.ai_model, 'ai_prompt', a.ai_prompt, 'ai_generated_on', a.ai_generated_on)
               from public.image_answers a where a.image_id = i.id)
           ) as j
    from public.images i
    order by i.created_at desc, i.id
    limit p_limit offset p_offset
  ) t;

  return jsonb_build_object('total', v_total, 'limit', p_limit, 'offset', p_offset, 'items', v_items);
end;
$$;

comment on function public.admin_list_images(integer, integer) is
  'A8.1 RPC (admin + aal2): one page of images with their answers, newest first. Not audited (read).';

-- ---------------------------------------------------------------------------
-- Privileges (explicit, service_role included)
-- ---------------------------------------------------------------------------
revoke all on function public.get_admin_status() from public, anon, authenticated, service_role;
revoke all on function public.admin_list_images(integer, integer) from public, anon, authenticated, service_role;
grant execute on function public.get_admin_status() to authenticated;
grant execute on function public.admin_list_images(integer, integer) to authenticated;
