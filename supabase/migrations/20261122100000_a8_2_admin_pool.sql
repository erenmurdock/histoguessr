-- A8.2 admin image pool: filtered list + pool counters.
--
--   * public.admin_list_images is widened to
--     (p_limit, p_offset, p_status, p_kind, p_query). The three new
--     parameters default to null = no filter. The old two-argument signature
--     is dropped (the new one answers old calls through the defaults).
--       p_status / p_kind  must be a real enum label (image_status: draft,
--                          review, published; image_kind: real, ai), else
--                          22023 invalid_filter
--       p_query            trimmed, at most 100 characters (else 22023
--                          invalid_query); case-insensitive substring search in
--                          internal_title, id (as text), country_code and
--                          location_label_tr; \, % and _ are escaped so they
--                          match themselves. Empty after trimming = no filter.
--     total = number of rows matching the filters. Order created_at desc, id.
--   * public.admin_pool_stats(): {published, in_review, draft, target,
--     daily_scheduled_days}. Numbers only: no image, answer or hint data.
--     daily_scheduled_days = number of daily_challenges rows dated today
--     (Istanbul date, private.daily_date_at) or later.
--   * Both: admin + aal2 (private.require_admin() is the FIRST statement, so
--     authorisation comes before any argument check), SECURITY DEFINER,
--     search_path '', STABLE, EXECUTE only for authenticated. Reads are not
--     audited.
-- Note: ILIKE follows the database collation; it folds case for letters such
-- as ş/Ş, ç/Ç, ö/Ö, but the Turkish dotted/dotless pairs (İ/i, I/ı) are not
-- guaranteed to match each other.

drop function public.admin_list_images(integer, integer);

-- ---------------------------------------------------------------------------
-- public.admin_list_images(limit, offset, status, kind, query)
-- ---------------------------------------------------------------------------
create function public.admin_list_images(
  p_limit integer default 50,
  p_offset integer default 0,
  p_status text default null,
  p_kind text default null,
  p_query text default null
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_total integer;
  v_items jsonb;
  v_query text;
  v_pattern text;
begin
  perform private.require_admin();

  if p_limit is null or p_limit < 1 or p_limit > 200 then
    perform private.raise_error('22023', 'invalid_limit');
  end if;
  if p_offset is null or p_offset < 0 then
    perform private.raise_error('22023', 'invalid_offset');
  end if;
  if p_status is not null and p_status <> all (enum_range(null::public.image_status)::text[]) then
    perform private.raise_error('22023', 'invalid_filter');
  end if;
  if p_kind is not null and p_kind <> all (enum_range(null::public.image_kind)::text[]) then
    perform private.raise_error('22023', 'invalid_filter');
  end if;

  v_query := btrim(p_query, E' \t\r\n');
  if char_length(v_query) > 100 then
    perform private.raise_error('22023', 'invalid_query');
  end if;
  if v_query is not null and v_query <> '' then
    -- escape the escape character first, then the two wildcards
    v_pattern := '%' || replace(replace(replace(v_query, '\', '\\'), '%', '\%'), '_', '\_') || '%';
  end if;

  with f as (
    select i.*
    from public.images i
    where (p_status is null or i.status = p_status::public.image_status)
      and (p_kind is null or i.kind = p_kind::public.image_kind)
      and (v_pattern is null
           or i.internal_title ilike v_pattern escape '\'
           or i.id::text ilike v_pattern escape '\'
           or i.country_code::text ilike v_pattern escape '\'
           or exists (
             select 1 from public.image_answers a
             where a.image_id = i.id and a.location_label_tr ilike v_pattern escape '\'))
  )
  select (select count(*) from f)::integer,
         coalesce((
           select jsonb_agg(t.j order by t.created_at desc, t.id)
           from (
             select f.id, f.created_at,
                    jsonb_build_object(
                      'id', f.id,
                      'kind', f.kind,
                      'status', f.status,
                      'era_id', f.era_id,
                      'region_id', f.region_id,
                      'country_code', f.country_code,
                      'storage_key', f.storage_key,
                      'width', f.width,
                      'height', f.height,
                      'internal_title', f.internal_title,
                      'ai_checks', jsonb_build_object(
                        'clothing', f.ai_check_clothing,
                        'architecture', f.ai_check_architecture,
                        'objects_text', f.ai_check_objects_text),
                      'created_at', f.created_at,
                      'updated_at', f.updated_at,
                      'hint_count', (select count(*)::integer from public.image_hints h where h.image_id = f.id),
                      'answer', (
                        select jsonb_build_object(
                                 'year_min', a.year_min, 'year_max', a.year_max,
                                 'lat', a.lat, 'lng', a.lng,
                                 'acceptance_radius_km', a.acceptance_radius_km,
                                 'location_label_tr', a.location_label_tr, 'location_label_en', a.location_label_en,
                                 'result_title_tr', a.result_title_tr, 'result_title_en', a.result_title_en,
                                 'source_url', a.source_url, 'author', a.author, 'license', a.license,
                                 'ai_model', a.ai_model, 'ai_prompt', a.ai_prompt, 'ai_generated_on', a.ai_generated_on)
                        from public.image_answers a where a.image_id = f.id)
                    ) as j
             from f
             order by f.created_at desc, f.id
             limit p_limit offset p_offset
           ) t), '[]'::jsonb)
  into v_total, v_items;

  return jsonb_build_object('total', v_total, 'limit', p_limit, 'offset', p_offset, 'items', v_items);
end;
$$;

comment on function public.admin_list_images(integer, integer, text, text, text) is
  'A8.2 RPC (admin + aal2): one page of images with their answers, newest first, optionally filtered by status, kind and a text query; total = filtered count. Not audited (read).';

-- ---------------------------------------------------------------------------
-- public.admin_pool_stats()
-- ---------------------------------------------------------------------------
create function public.admin_pool_stats()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform private.require_admin();

  return (
    select jsonb_build_object(
      'published', (count(*) filter (where i.status = 'published'))::integer,
      'in_review', (count(*) filter (where i.status = 'review'))::integer,
      'draft', (count(*) filter (where i.status = 'draft'))::integer,
      'target', 300,
      'daily_scheduled_days', (
        select count(*)::integer from public.daily_challenges d
        where d.challenge_date >= private.daily_date_at(now())))
    from public.images i
  );
end;
$$;

comment on function public.admin_pool_stats() is
  'A8.2 RPC (admin + aal2): image counts per status, the pool target (300) and the number of daily challenge days scheduled from today (Istanbul date) on. Numbers only. Not audited (read).';

-- ---------------------------------------------------------------------------
-- Privileges (explicit, service_role included)
-- ---------------------------------------------------------------------------
revoke all on function public.admin_list_images(integer, integer, text, text, text)
  from public, anon, authenticated, service_role;
revoke all on function public.admin_pool_stats() from public, anon, authenticated, service_role;
grant execute on function public.admin_list_images(integer, integer, text, text, text) to authenticated;
grant execute on function public.admin_pool_stats() to authenticated;
