-- A10.3d: PRODUCTION check after the import. READ-ONLY, counts only (no
-- answer value, no id). Run in the PRODUCTION SQL Editor.
--
-- Expected after a first import of N images into an empty production:
-- images_total = N, published = N, published_complete = N,
-- published_incomplete = 0, last_import.images = N.

with pub as (
  select i.id,
         exists (select 1 from public.image_answers a where a.image_id = i.id) as has_answer,
         (select count(*) from public.image_hints h
          where h.image_id = i.id and h.position between 1 and 3) as hints
  from public.images i
  where i.status = 'published'
)
select
  (select count(*) from public.images)                                         as images_total,
  (select count(*) from public.images where status = 'published')              as published,
  (select count(*) from public.images where status = 'draft' and archived_at is null) as draft,
  (select count(*) from public.images where status = 'review')                 as review,
  (select count(*) from public.images where archived_at is not null)           as archived,
  (select count(*) from pub where has_answer and hints = 3)                    as published_complete,
  (select count(*) from pub where not has_answer or hints <> 3)                as published_incomplete,
  (select count(distinct storage_key) from public.images)                      as distinct_storage_keys,
  (select count(*) from public.image_answers)                                  as answer_rows,
  (select count(*) from public.image_hints)                                    as hint_rows,
  (select detail from private.admin_audit
   where action = 'image.import' order by id desc limit 1)                     as last_import,
  (select created_at from private.admin_audit
   where action = 'image.import' order by id desc limit 1)                     as last_import_at;
