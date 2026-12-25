-- A12.5: the credit text of our own AI images still says "HistoGuessr"
-- (author / source name / AI model); the product is called PastPin.
--
-- STATUS: already run by hand in the LIVE project, ai_model included. Result:
-- remaining 0, rows with the new name 5 (the 5 AI images, which had the old
-- name in both author and ai_model).
--
-- NOT a migration. Run by hand in Supabase Dashboard -> SQL Editor, in dev and
-- (if images were already moved there) in the live project. Run the three steps
-- ONE AT A TIME (select a step, then Run): the editor shows only the result of
-- the last statement.
--
-- * Prints counts only, never a value of an answer row.
-- * Changes only public.image_answers.author, .source_name and .ai_model, and
--   in them only the word itself; everything around it stays.
-- * Re-running is safe: with nothing left to rename it updates 0 rows.
--
-- Triggers on public.image_answers (checked in the migrations):
--   * image_answers_set_updated_at: fires, sets updated_at. Harmless.
--   * image_answers_keep_published_complete (A2.2): only on DELETE or UPDATE
--     OF image_id. Not fired, so published images and images in today's daily
--     game are updated like any other.
--   * The published / daily rules on public.images are not involved: that table
--     is not written (images.revision stays the same).
--   * CHECKs author 1-300, source_name 1-200 and ai_model 1-100 characters: the
--     new word is shorter, so a valid text stays valid.

-- ---------------------------------------------------------------------------
-- Step 1 (read only): how many rows have the old name, per column.
-- Expected: only "author", "source_name" and / or "ai_model" above 0. If
-- another column is above 0, stop: step 2 does not change it.
-- ---------------------------------------------------------------------------
select c.column_name, count(*) filter (where c.value ~* 'histoguessr') as rows_with_old_name
from public.image_answers a
cross join lateral (values
  ('author', a.author),
  ('source_name', a.source_name),
  ('ai_model', a.ai_model),
  ('license', a.license),
  ('source_url', a.source_url),
  ('story_source_url', a.story_source_url),
  ('other text columns', concat_ws(' ', a.location_label_tr, a.location_label_en,
    a.result_title_tr, a.result_title_en, a.story_tr, a.story_en, a.ai_prompt))
) as c (column_name, value)
group by c.column_name
order by 2 desc, 1;

-- ---------------------------------------------------------------------------
-- Step 2: rename. Select from "begin" to "commit".
-- ---------------------------------------------------------------------------
begin;

update public.image_answers
set author = regexp_replace(author, 'histoguessr', 'PastPin', 'gi'),
    source_name = regexp_replace(source_name, 'histoguessr', 'PastPin', 'gi'),
    ai_model = regexp_replace(ai_model, 'histoguessr', 'PastPin', 'gi')
where author ~* 'histoguessr'
   or source_name ~* 'histoguessr'
   or ai_model ~* 'histoguessr';

commit;

-- ---------------------------------------------------------------------------
-- Step 3 (read only): remaining must be 0; renamed = rows with the new name.
-- ---------------------------------------------------------------------------
select
  count(*) filter (where author ~* 'histoguessr'
    or source_name ~* 'histoguessr'
    or ai_model ~* 'histoguessr') as remaining,
  count(*) filter (where author ~ 'PastPin'
    or source_name ~ 'PastPin'
    or ai_model ~ 'PastPin') as renamed
from public.image_answers;
