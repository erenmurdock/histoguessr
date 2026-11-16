-- A3.4 DEV SEED TEMİZLİĞİ (yalnızca histoguessr-dev).
--
-- a3_4_dev_seed.sql'in eklediği görselleri (id a3400000-0000-4000-8000-0000000000NN) ve onları
-- kullanan her şeyi siler. Başka veriye dokunmaz:
--   1) seed görseli içeren turu olan oyunlar  +  seed görseli içeren günlük setlerin tarihine
--      bağlı günlük oyunlar (games.daily_date FK'si on delete restrict; set başka görsel de
--      içerebilir). Oyunlarla turlar, tahminler ve dönem filtreleri de gider (cascade).
--   2) seed görseli içeren günlük setler (görsel sıraları cascade)
--   3) seed görselleri (cevap ve ipuçları cascade)
-- Anonim test kullanıcıları (auth.users) burada silinmez; betiğin sonunda listelenir.

begin;

do $do$
declare
  v_seed_ids uuid[];
  v_dates date[];
  v_games int;
  v_challenges int;
  v_images int;
begin
  select coalesce(array_agg(i.id), '{}') into v_seed_ids
  from public.images i
  where i.id::text like 'a3400000-0000-4000-8000-0000000000__';

  select coalesce(array_agg(distinct d.challenge_date), '{}') into v_dates
  from public.daily_challenge_images d
  where d.image_id = any (v_seed_ids);

  delete from public.games g
  where g.id in (select r.game_id from public.rounds r where r.image_id = any (v_seed_ids))
     or g.daily_date = any (v_dates);
  get diagnostics v_games = row_count;

  delete from public.daily_challenges c where c.challenge_date = any (v_dates);
  get diagnostics v_challenges = row_count;

  delete from public.images i where i.id = any (v_seed_ids);
  get diagnostics v_images = row_count;

  raise notice 'A3.4 cleanup: % games, % daily challenges, % images deleted',
    v_games, v_challenges, v_images;
end;
$do$;

commit;

-- Kanıt: hepsi 0 olmalı.
select
  (select count(*) from public.images
    where id::text like 'a3400000-0000-4000-8000-0000000000__') as seed_images_left,
  (select count(*) from public.image_answers
    where image_id::text like 'a3400000-0000-4000-8000-0000000000__') as seed_answers_left,
  (select count(*) from public.image_hints
    where image_id::text like 'a3400000-0000-4000-8000-0000000000__') as seed_hints_left,
  (select count(*) from public.rounds r
    where r.image_id::text like 'a3400000-0000-4000-8000-0000000000__') as seed_rounds_left;
