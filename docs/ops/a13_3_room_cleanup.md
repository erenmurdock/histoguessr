# Oda temizliği (A13.3): çalışma, kapatma, izleme

Yalnız dev projesi. Kurulum ve test sırası: `supabase/tests/README.md`, "A13.3 kuru deneme ve test sırası". Aşağıdaki SQL'ler Supabase SQL Editor'de (postgres) çalıştırılır.

## 1. İş ne yapar

pg_cron işi `histoguessr-room-cleanup`, 5 dakikada bir `select private.cleanup_rooms(100)` çalıştırır. Her adımda en çok 100 oda işlenir, kalanı sonraki tura kalır.

1. Adımı ya da ömrü en az 1 dakika önce dolmuş açık odaları ilerletir (kimsenin sormadığı odalar). Süren odalara dokunmaz.
2. Bitiş anında yazılamamış kopyaları (`games.is_room`) yeniden dener.
3. Kapanalı 12 saat olmuş odaları siler (`private.room_closed_retention()`). Önce odadaki misafirin son görülme zamanı profiline yazılır; 30 gün kuralı (A10.6) bozulmaz.
4. İlerletmesi hata veren ve 30 saatten eski odayı zorla siler. Bozuk bir oda diğerlerini durdurmaz.
5. 1 günden eski kod denemesi sayaçlarını ve yalnız KENDİSİNİN 2 günden eski `cron.job_run_details` satırlarını siler.

Başka bir işlemin kilitlediği oda beklenmez, `busy` sayılır ve sonraki turda denenir.

## 2. İş kapalıysa ya da pg_cron yoksa

Oda oyunu aynen oynanır: geçişleri oyuncuların istekleri yürütür, kopyalar oyun bitince yazılır. Aksayanlar:

- Herkesin sekmesini kapattığı oyunun kopyası, biri odayı yeniden sorana kadar yazılmaz.
- Eski odalar silinmez; başarısız kopya yeniden denenmez.
- Terk edilmiş odadaki fotoğrafın cevabı panelde kilitli kalır (`image_locked`).

İş açılınca hepsi kendiliğinden düzelir.

## 3. Kapatma, açma, kaldırma

```sql
-- geçici kapat
select cron.alter_job((select jobid from cron.job where jobname = 'histoguessr-room-cleanup'), active := false);
-- yeniden aç
select cron.alter_job((select jobid from cron.job where jobname = 'histoguessr-room-cleanup'), active := true);
-- kalıcı kaldır
select cron.unschedule('histoguessr-room-cleanup');
-- kaldırılmış işi geri kur
select cron.schedule('histoguessr-room-cleanup', '*/5 * * * *', $$select private.cleanup_rooms(100)$$);
```

`cron.schedule`'ı yeniden çağırmak kapatılmış işi AÇMAZ; `alter_job(…, active := true)` gerekir.

## 4. İzleme

```sql
-- son çalışmalar
select d.status, d.return_message, d.start_time, d.end_time - d.start_time as duration
from cron.job_run_details d
where d.jobid = (select jobid from cron.job where jobname = 'histoguessr-room-cleanup')
order by d.start_time desc limit 10;

-- bakılması gereken çalışmalar (yalnız sayılar; sorun yoksa satır yazılmaz)
select created_at, detail from private.admin_audit
where action = 'room_cleanup.problem' order by id desc limit 10;

-- birikme var mı: ikisi de 0 olmalı
select count(*) filter (where closed_at < now() - interval '13 hours') as silinmemis,
       count(*) filter (where closed_at is null and created_at < now() - interval '7 hours') as kapanmamis
from private.rooms;

-- elle bir tur (sayıları gösterir)
select private.cleanup_rooms(100);
```

| Alan | Anlamı |
|---|---|
| `advanced`, `closed` | İlerletilen odalar, bunlardan kapananlar |
| `copied` | Sonradan yazılan kopyalar |
| `deleted` | Silinen odalar |
| `busy` | Kilitli olduğu için sonraki tura kalanlar (tek tük normal) |
| `error` | Hata veren odalar. Sürekli > 0 ise bakılmalı |
| `forced` | İlerletilemediği için zorla silinenler |
| `copies_lost` | Oda silinirken hâlâ yazılamamış kopyalar |

`error` için audit satırı en çok saatte bir, `forced` ve `copies_lost` için her seferinde yazılır.

## 5. Bir odayı elle silmek

```sql
delete from private.rooms where code = '<KOD>';
```

Odanın bütün satırları gider, yazılmış kopyalar (`games`) kalır. Seed görselleri silinmeden önce API betiğinin odası da böyle silinmelidir (betik satırı hazır verir).
