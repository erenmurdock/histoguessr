-- A10.3d: DEV export of the images to move to production. READ-ONLY.
--
-- Run in the DEV project's SQL Editor. Returns ONE row with ONE column
-- (`export`): a JSON object {format, count, images:[{image, answer, hints}]}.
-- Save it with "Download CSV" as content/_local/out/a10_3d_export.csv
-- (git-ignored), then run content/tools/migrate/build_import.py.
--
-- SECRET: the result contains the answers. Do not copy it into a chat, an
-- issue or a log; delete the downloaded file after the import.
--
-- Selection: published, not archived, not the A3.4 dev seed
-- (a3400000-0000-4000-8000-0000000000NN). Drafts and images in review stay
-- in dev. One row (not one per image) so a result row limit cannot cut it
-- short: a truncated cell no longer parses, and `count` is checked.

select jsonb_build_object(
  'format', 'a10_3d.v1',
  'count', count(*),
  'images', coalesce(jsonb_agg(
    jsonb_build_object(
      'image', to_jsonb(i),
      'answer', to_jsonb(a),
      'hints', coalesce((
        select jsonb_agg(jsonb_build_object(
                 'position', h.position,
                 'title_tr', h.title_tr,
                 'title_en', h.title_en,
                 'body_tr', h.body_tr,
                 'body_en', h.body_en)
               order by h.position)
        from public.image_hints h
        where h.image_id = i.id
      ), '[]'::jsonb)
    )
    order by i.created_at, i.id
  ), '[]'::jsonb)
) as export
from public.images i
left join public.image_answers a on a.image_id = i.id
where i.status = 'published'
  and i.archived_at is null
  and i.id::text not like 'a3400000-0000-4000-8000-0000000000__';
