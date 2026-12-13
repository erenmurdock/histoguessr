-- A8.5: permanent delete of draft images that were never published.
--
-- Why: a wrongly uploaded draft cannot be removed (A8.3: "no delete anywhere"),
-- and the duplicate checks (title, source_url, sha256) then block uploading the
-- same file again in a bulk import.
--
-- What is added:
--   * private.file_cleanup_queue: R2 object keys of deleted images. The delete
--     RPC queues them in the SAME transaction as the row delete (so no key is
--     lost); the admin-file-cleanup Edge Function removes the R2 objects and
--     reports back. No client access at all.
--   * private.admin_delete_one_draft(uuid): the single delete step (locks the
--     image row FIRST, then checks the rules).
--   * 3 public RPCs (admin + aal2): admin_delete_draft_images,
--     admin_list_file_removals, admin_finish_file_removals. Public RPC count
--     25 -> 28.
--
-- Deletable = status 'draft' AND not archived AND created through the admin
-- RPC (audit row 'image.create' exists) AND never published (no audit row
-- 'image.status' with status_to = 'published') AND has an upload record AND is
-- referenced by no round and no daily challenge. There is no published_at
-- column; the audit trail is the only publish history. Images added by the
-- local A4.1 script are inserted as 'published' without audit rows, so they
-- are never deletable (history unknown = safe side).
--
-- Race with publishing: admin_set_image_status / admin_update_image lock the
-- image row FOR UPDATE (private.admin_lock_image) and write the audit row in
-- the same transaction. The delete step takes the same lock BEFORE reading the
-- audit trail, so the two serialise: publish first -> delete says
-- image_not_deletable; delete first -> publish says image_not_found.
--
-- Result codes per image (message = fixed code, nothing else is returned):
--   image_not_found, image_not_deletable, image_in_use.
-- Errors: 22023 invalid_ids, invalid_keys.

-- audit lookups by target
create index admin_audit_target_idx on private.admin_audit (target_id, action);

-- ---------------------------------------------------------------------------
-- private.file_cleanup_queue (no client access at all)
-- ---------------------------------------------------------------------------
create table private.file_cleanup_queue (
  storage_key text primary key,
  queued_at timestamptz not null default now(),
  queued_by uuid references auth.users (id) on delete set null,
  constraint file_cleanup_queue_key_format check (storage_key ~ '^[0-9a-f]{32}\.webp$')
);

alter table private.file_cleanup_queue enable row level security;
revoke all on table private.file_cleanup_queue from public, anon, authenticated, service_role;

comment on table private.file_cleanup_queue is
  'A8.5: R2 keys (full/<key>, thumb/<key>) of deleted draft images waiting to be removed from R2. No client access.';

-- ---------------------------------------------------------------------------
-- private.admin_delete_one_draft(image id): null = deleted, else a result code
-- ---------------------------------------------------------------------------
create function private.admin_delete_one_draft(p_image_id uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v public.images%rowtype;
  v_files integer;
begin
  -- 1. lock first: everything below is read under this lock
  select * into v from public.images i where i.id = p_image_id for update;
  if not found then
    return 'image_not_found';
  end if;

  if v.status <> 'draft' or v.archived_at is not null then
    return 'image_not_deletable';
  end if;

  -- 2. played or scheduled images stay (rounds / daily FKs are RESTRICT)
  if exists (select 1 from public.rounds r where r.image_id = p_image_id)
     or exists (select 1 from public.daily_challenge_images d where d.image_id = p_image_id) then
    return 'image_in_use';
  end if;

  -- 3. publish history: created by the admin RPC, never published
  if not exists (
       select 1 from private.admin_audit a
       where a.target_id = p_image_id::text and a.action = 'image.create')
     or exists (
       select 1 from private.admin_audit a
       where a.target_id = p_image_id::text and a.action = 'image.status'
         and a.detail ->> 'status_to' = 'published')
     or not exists (
       select 1 from private.image_uploads u where u.image_id = p_image_id) then
    return 'image_not_deletable';
  end if;

  -- 4. queue every R2 key this image ever had (a replaced file leaves its old
  -- upload row with the same image_id), then delete
  insert into private.file_cleanup_queue (storage_key, queued_by)
  select k, auth.uid()
  from (
    select v.storage_key as k
    union
    select u.storage_key from private.image_uploads u where u.image_id = p_image_id
  ) keys
  on conflict (storage_key) do nothing;
  get diagnostics v_files = row_count;

  delete from private.image_uploads u where u.image_id = p_image_id;
  -- image_answers and image_hints (story, tags included) go by CASCADE
  delete from public.images i where i.id = p_image_id;

  perform private.write_admin_audit('image.draft_delete', p_image_id::text,
    jsonb_build_object('files', v_files));
  return null;
end;
$$;

-- ---------------------------------------------------------------------------
-- public.admin_delete_draft_images(ids)
-- ---------------------------------------------------------------------------
create function public.admin_delete_draft_images(p_image_ids uuid[])
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_ids uuid[];
  v_id uuid;
  v_code text;
  v_deleted jsonb := '[]'::jsonb;
  v_skipped jsonb := '[]'::jsonb;
begin
  perform private.require_admin();

  if p_image_ids is null
     or cardinality(p_image_ids) not between 1 and 100
     or exists (select 1 from unnest(p_image_ids) x where x is null) then
    perform private.raise_error('22023', 'invalid_ids');
  end if;

  -- sorted, de-duplicated: one lock order for everybody (no deadlocks)
  select array_agg(x order by x) into v_ids from (select distinct x from unnest(p_image_ids) x) d;

  foreach v_id in array v_ids
  loop
    v_code := private.admin_delete_one_draft(v_id);
    if v_code is null then
      v_deleted := v_deleted || to_jsonb(v_id::text);
    else
      v_skipped := v_skipped || jsonb_build_object('id', v_id::text, 'code', v_code);
    end if;
  end loop;

  return jsonb_build_object(
    'deleted', v_deleted,
    'skipped', v_skipped,
    'cleanup_pending', (select count(*) from private.file_cleanup_queue));
end;
$$;

comment on function public.admin_delete_draft_images(uuid[]) is
  'A8.5 RPC (admin + aal2): permanently deletes up to 100 draft images that were never published and are used by no round or daily challenge; each image is checked on its own (partial success). Queues the R2 keys for the cleanup function. Audited (image.draft_delete).';

-- ---------------------------------------------------------------------------
-- public.admin_list_file_removals() / admin_finish_file_removals(keys)
-- ---------------------------------------------------------------------------
create function public.admin_list_file_removals()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform private.require_admin();
  return jsonb_build_object('keys', coalesce((
    select jsonb_agg(q.storage_key order by q.queued_at, q.storage_key)
    from (select c.storage_key, c.queued_at from private.file_cleanup_queue c
          order by c.queued_at, c.storage_key limit 200) q), '[]'::jsonb));
end;
$$;

comment on function public.admin_list_file_removals() is
  'A8.5 RPC (admin + aal2): up to 200 R2 keys waiting for removal. Called by the admin-file-cleanup Edge Function with the admin own JWT.';

create function public.admin_finish_file_removals(p_keys text[])
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_removed integer;
begin
  perform private.require_admin();

  if p_keys is null
     or cardinality(p_keys) not between 1 and 200
     or exists (select 1 from unnest(p_keys) k where k is null or k !~ '^[0-9a-f]{32}\.webp$') then
    perform private.raise_error('22023', 'invalid_keys');
  end if;

  delete from private.file_cleanup_queue c where c.storage_key = any (p_keys);
  get diagnostics v_removed = row_count;

  if v_removed > 0 then
    perform private.write_admin_audit('image.files_cleaned', null, jsonb_build_object('count', v_removed));
  end if;

  return jsonb_build_object(
    'removed', v_removed,
    'pending', (select count(*) from private.file_cleanup_queue));
end;
$$;

comment on function public.admin_finish_file_removals(text[]) is
  'A8.5 RPC (admin + aal2): removes keys from the cleanup queue after the Edge Function deleted them from R2. Audited (count only).';

-- ---------------------------------------------------------------------------
-- Grants
-- ---------------------------------------------------------------------------
revoke all on function private.admin_delete_one_draft(uuid) from public, anon, authenticated, service_role;

revoke all on function public.admin_delete_draft_images(uuid[]) from public, anon, authenticated, service_role;
revoke all on function public.admin_list_file_removals() from public, anon, authenticated, service_role;
revoke all on function public.admin_finish_file_removals(text[]) from public, anon, authenticated, service_role;

grant execute on function public.admin_delete_draft_images(uuid[]) to authenticated;
grant execute on function public.admin_list_file_removals() to authenticated;
grant execute on function public.admin_finish_file_removals(text[]) to authenticated;
