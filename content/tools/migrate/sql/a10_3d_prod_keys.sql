-- A10.3d: PRODUCTION storage keys of the published images, for
-- `r2_copy.py --verify` (checks that full/ and thumb/ exist in the
-- production bucket). READ-ONLY. Storage keys are opaque (no date, place or
-- title); no answer value. Save with "Download CSV" as
-- content/_local/out/a10_3d_prod_keys.csv.

select storage_key
from public.images
where status = 'published'
order by storage_key;
