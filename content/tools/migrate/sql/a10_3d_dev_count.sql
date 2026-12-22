-- A10.3d: DEV count of the images the export selects. READ-ONLY, no values.
-- Run in the DEV SQL Editor before the export; give `to_move` to
-- build_import.py --expect.

select
  count(*) filter (where status = 'published' and archived_at is null
                   and id::text not like 'a3400000-0000-4000-8000-0000000000__') as to_move,
  count(*) filter (where status = 'published' and archived_at is null
                   and id::text like 'a3400000-0000-4000-8000-0000000000__')     as seed_published_skipped,
  count(*) filter (where status <> 'published' or archived_at is not null)      as not_published_skipped,
  count(*) filter (where status = 'published' and archived_at is null
                   and id::text not like 'a3400000-0000-4000-8000-0000000000__'
                   and kind = 'real')                                            as to_move_real,
  count(*) filter (where status = 'published' and archived_at is null
                   and id::text not like 'a3400000-0000-4000-8000-0000000000__'
                   and kind = 'ai')                                              as to_move_ai
from public.images;
