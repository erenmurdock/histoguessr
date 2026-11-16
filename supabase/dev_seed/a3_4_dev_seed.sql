-- A3.4 DEV SEED (yalnızca histoguessr-dev; migration DEĞİLDİR, canlıda çalıştırılmaz).
--
-- 12 sentetik, yayında görsel + cevap + 3 ipucu. API hile betiği
-- (supabase/tests/api/a3_4_api_cheat_check.py) bu görsellerdeki gizli işaretlerin
-- (API_SECRET_...) tahminden önce hiçbir yanıtta görünmediğini kontrol eder.
--
-- * Tekrar çalıştırılabilir: sabit id / storage_key, "on conflict do nothing".
-- * Tek işlem: "yayındaki görselin cevabı ve 3 ipucu olmalı" kuralı commit'te denetlenir.
-- * Silmek için: a3_4_dev_seed_cleanup.sql
--
-- Yıl bandı (betikle senkron): tüm cevap yılları 1873-1949 arasındadır.
-- Gizli işaretler: API_SECRET_* (cevap, etiket, başlık, dahili başlık, prompt).
-- Ipucu metinleri API_HINT_* içerir; ipucu işareti gizli DEĞİL, yalnızca reveal_hint ile gelmelidir.
-- Görsel kimlikleri: a3400000-0000-4000-8000-0000000000NN (NN = 01..12).

begin;

create temp table a34_seed (
  n int, kind public.image_kind, era_id text, region_id text, country_code char(2),
  width int, height int, year_min int, year_max int, lat double precision, lng double precision,
  radius_km double precision, place text
) on commit drop;

insert into a34_seed values
  ( 1, 'real', 'nineteenth_century', 'europe',      'FR', 1600, 1067, 1873, 1875, 48.856614,   2.352222,  25, 'Paris'),
  ( 2, 'real', 'nineteenth_century', 'europe',      'GB', 1600, 1200, 1878, 1880, 51.507351,  -0.127758,  25, 'London'),
  ( 3, 'real', 'nineteenth_century', 'europe',      'DE', 1500,  900, 1881, 1884, 52.520008,  13.404954,  25, 'Berlin'),
  ( 4, 'real', 'nineteenth_century', 'europe',      'IT', 1600, 1100, 1888, 1890, 41.902784,  12.496366,  25, 'Roma'),
  ( 5, 'real', 'nineteenth_century', 'europe',      'ES', 1400, 1000, 1892, 1894, 40.416775,  -3.703790,  25, 'Madrid'),
  ( 6, 'ai',   'nineteenth_century', 'europe',      'AT', 1600, 1000, 1896, 1899, 48.208176,  16.373819,  30, 'Viyana'),
  ( 7, 'real', 'early_twentieth',    'turkey',      'TR', 1600, 1050, 1905, 1908, 41.008238,  28.978359,  25, 'Istanbul'),
  ( 8, 'real', 'early_twentieth',    'turkey',      'TR', 1500, 1000, 1925, 1927, 39.933363,  32.859742,  25, 'Ankara'),
  ( 9, 'real', 'early_twentieth',    'turkey',      'TR', 1600,  950, 1931, 1933, 38.423733,  27.142826,  25, 'Izmir'),
  (10, 'real', 'early_twentieth',    'asia',        'JP', 1600, 1200, 1937, 1939, 35.689487, 139.691711,  40, 'Tokyo'),
  (11, 'ai',   'early_twentieth',    'americas',    'US', 1600, 1067, 1942, 1944, 40.712776, -74.005974,  40, 'New York'),
  (12, 'real', 'early_twentieth',    'americas',    'BR', 1400, 1050, 1947, 1949, -22.906847, -43.172897, 40, 'Rio de Janeiro');

insert into public.images
  (id, kind, status, era_id, region_id, country_code, storage_key, width, height,
   internal_title, ai_check_clothing, ai_check_architecture, ai_check_objects_text)
select
  ('a3400000-0000-4000-8000-0000000000' || lpad(s.n::text, 2, '0'))::uuid,
  s.kind, 'published', s.era_id, s.region_id, s.country_code,
  md5('histoguessr-a3_4-seed-' || s.n) || '.webp',
  s.width, s.height,
  'API_SECRET_INTERNAL_' || s.n || '_' || s.place || '_' || s.year_min,
  s.kind = 'ai', s.kind = 'ai', s.kind = 'ai'
from a34_seed s
on conflict do nothing;

insert into public.image_answers
  (image_id, kind, year_min, year_max, lat, lng, acceptance_radius_km,
   location_label_tr, location_label_en, result_title_tr, result_title_en,
   source_url, author, license, ai_model, ai_prompt, ai_generated_on)
select
  ('a3400000-0000-4000-8000-0000000000' || lpad(s.n::text, 2, '0'))::uuid,
  s.kind, s.year_min, s.year_max, s.lat, s.lng, s.radius_km,
  'API_SECRET_LABEL_TR_' || s.n, 'API_SECRET_LABEL_EN_' || s.n,
  'API_SECRET_TITLE_TR_' || s.n, 'API_SECRET_TITLE_EN_' || s.n,
  case when s.kind = 'real' then 'https://example.org/a3_4-seed/' || s.n end,
  case when s.kind = 'real' then 'API_SECRET_AUTHOR_' || s.n end,
  case when s.kind = 'real' then 'CC0-1.0' end,
  case when s.kind = 'ai' then 'seed-model' end,
  case when s.kind = 'ai' then 'API_SECRET_PROMPT_' || s.n || ' ' || s.place || ' ' || s.year_min end,
  case when s.kind = 'ai' then date '2026-01-01' end
from a34_seed s
on conflict do nothing;

insert into public.image_hints (image_id, position, title_tr, title_en, body_tr, body_en)
select
  ('a3400000-0000-4000-8000-0000000000' || lpad(s.n::text, 2, '0'))::uuid,
  p.pos,
  'API_HINT_TITLE_TR_' || s.n || '_' || p.pos,
  'API_HINT_TITLE_EN_' || s.n || '_' || p.pos,
  'API_HINT_BODY_TR_' || s.n || '_' || p.pos,
  'API_HINT_BODY_EN_' || s.n || '_' || p.pos
from a34_seed s
cross join (values (1), (2), (3)) as p(pos)
on conflict do nothing;

commit;

-- Özet (beklenen: 12 | 12 | 36 | 12)
select
  (select count(*) from public.images
    where id::text like 'a3400000-0000-4000-8000-0000000000__') as seed_images,
  (select count(*) from public.image_answers
    where image_id::text like 'a3400000-0000-4000-8000-0000000000__') as seed_answers,
  (select count(*) from public.image_hints
    where image_id::text like 'a3400000-0000-4000-8000-0000000000__') as seed_hints,
  (select count(*) from public.images
    where id::text like 'a3400000-0000-4000-8000-0000000000__' and status = 'published') as seed_published;
