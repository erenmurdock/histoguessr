# A10.6 – Misafir hesap temizliği: işletim

30 gündür etkinliği olmayan misafir (anonim) hesaplar, tüm verileriyle birlikte `private.cleanup_guest_accounts` ile silinir. Kalıcı hesaplar asla aday olmaz. Fonksiyon istemciden çağrılamaz; yalnızca SQL Editor (postgres) ve pg_cron çağırır.

> **Durum:** Zamanlanmış iş migration'da kurulur (A10.6b, `20261221100000_a10_6b_guest_cleanup_cron.sql`): her gün UTC 00:30 = TR 03:30, `select private.cleanup_guest_accounts(false, 500)`, iş adı `histoguessr-guest-cleanup`. Migration pg_cron uzantısını AÇMAZ; her projede (dev ve canlı) önce panelden açılmalıdır (adım 1), yoksa push anlaşılır bir hatayla durur. Dev'de A10.6 dry run onaylandı (eligible 0, not_pure_guest 0). KVKK ve Koşullar sayfasındaki "30 gün sonra silinir" cümlesi ancak iş o projede kuruluysa doğrudur.

## Kurallar (özet)

- **Son etkinlik:** şunların en geç olanı: hesabın açılması, `last_sign_in_at`, profil güncellemesi, oyun ve tur güncellemesi, tahmin, aktarma bileti. Sessiz jeton yenileme ve yalnızca sayfa açmak SAYILMAZ.
- **Silinir:** son etkinliği `now() − 30 gün`'den eski olan misafir. Süre yalnızca `private.guest_retention_days()` içinde tanımlı; değiştirmek için yeni bir migration gerekir.
- **Atlanır (sayılır, silinmez):**
  - `role`: herhangi bir `user_roles` satırı varsa
  - `merge_ticket`: geçerli (kullanılmamış, süresi dolmamış) aktarma bileti varsa
  - `not_pure_guest`: e-posta, telefon ya da kimlik sağlayıcı kaydı (identity) varsa
  - `busy`: kilit 2 sn içinde alınamazsa
  - `changed`: hesap bu arada kalıcıya dönüştüyse
  - `error`: beklenmeyen bir hata olursa
- **Çağrı başına:** en çok `p_batch_size` deneme (1–1000, varsayılan 500), en eski etkinlikten başlayarak. Tekrar çalıştırmak güvenlidir.
- **Audit:** her çağrı (dry run dahil) `private.admin_audit`'e tek satır yazar. Eylem `guest_cleanup.dry_run` ya da `guest_cleanup.run`, aktör ve hedef boş. Detay yalnızca sayılardan, eşik tarihinden ve süreden oluşur; kimlik, e-posta ya da liste içermez.

## 1. pg_cron'u aç (yalnızca bir kez)

Supabase panelinde **Integrations → Cron** (ya da **Database → Extensions → pg_cron**) bölümünden etkinleştir. Kontrol:

```sql
select name, installed_version from pg_available_extensions where name = 'pg_cron';
```

`installed_version` dolu olmalı. `a10_6_schema_check.sql` dosyasındaki `09 info` satırı da durumu gösterir.

## 2. Dry run (hiçbir şey silmez)

```sql
select private.cleanup_guest_accounts();          -- varsayılan: dry run, parti 500
select private.cleanup_guest_accounts(true, 500); -- aynısı, açık yazılmış hâli
```

Yanıttaki alanlar:

| Alan | Anlamı |
|---|---|
| `eligible` | silinmeye uygun misafir sayısı (tümü) |
| `would_delete_this_run` | bu partide silinecek olan sayı |
| `skipped.*` | atlananlar, nedenlerine göre |
| `more_remaining` | partiden sonra uygun hesap kalıp kalmadığı |
| `cutoff` | eşik zamanı |

Bir uyarı: `skipped.not_pure_guest` yüksek çıkarsa, misafir hesaplarının identity kaydı aldığı bir durum olabilir. Bu durumda cron'u açmadan önce bana bildir.

## 3. İsteğe bağlı: elle küçük bir gerçek parti

```sql
select private.cleanup_guest_accounts(false, 100);
```

Birikmiş çok sayıda hesap varsa bu çağrı `more_remaining = false` olana kadar tekrarlanabilir. Her çağrı ayrı bir işlemdir; kilitleri kısa tutar.

## 4. Zamanlama (A10.6b migration'ı)

Zamanlama artık elle kurulmaz: `supabase db push --remote` A10.6b migration'ını uygular. Ön koşullar:

- pg_cron panelden açık (adım 1). Yoksa migration şu hatayla durur ve hiçbir şey değiştirmez: `A10.6b needs the pg_cron extension. Enable it in the Supabase dashboard … This migration does not create the extension.`
- `cron.timezone` GMT/UTC (Supabase'te UTC). Ayar okunamıyorsa pg_cron varsayılanı GMT sayılır. Başka bir saat dilimi varsa migration durur, çünkü `30 0 * * *` yalnız UTC'de TR 03:30'dur (Türkiye sürekli UTC+3).
- Migration postgres olarak çalışır. pg_cron işi, `cron.schedule`'ı çağıran rolle (`cron.job.username`) çalıştırır; yani iş postgres olarak çalışır. postgres private fonksiyonların sahibi olduğu için fonksiyonu çağırabilir. Hiçbir rol için yetki verilmez.
- `cron.schedule` adlı biçimde aynı ad ve kullanıcı için yeni iş açmaz, mevcut işi günceller (jobid değişmez). Bu yüzden yeniden uygulamak ikinci bir iş oluşturmaz.

Push sonrası kontrol: `supabase/tests/a10_6b_schema_check.sql` (`00 SUMMARY … 0 problem(s)`) ve `a10_6b_cron_tests.sql`.

**Canlı proje (A10.3):** önce panelden pg_cron'u aç, sonra tüm migration'ları uygula. Push sonrası şema kontrolünü çalıştır, ertesi gün de ilk çalışmayı (adım 6) kontrol et.

## 5. Geçici kapatma, açma, kaldırma

```sql
-- geçici kapat (iş durur, tanımı kalır)
select cron.alter_job(
  (select jobid from cron.job where jobname = 'histoguessr-guest-cleanup'),
  active := false);

-- yeniden aç
select cron.alter_job(
  (select jobid from cron.job where jobname = 'histoguessr-guest-cleanup'),
  active := true);

-- durumu gör
select jobid, jobname, schedule, command, active, username, database
from cron.job
where jobname like 'histoguessr-%';
```

Not: `cron.schedule`'ı yeniden çağırmak kapatılmış bir işi AÇMAZ (`active` değişmez); açmak için `alter_job(…, active := true)` kullanılır.

Kalıcı kaldırma: `select cron.unschedule('histoguessr-guest-cleanup');`. Migration bir daha çalışmaz. Geri kurmak için aynı tanım elle çalıştırılır (SQL Editor, postgres):

```sql
select cron.schedule(
  'histoguessr-guest-cleanup',
  '30 0 * * *',
  $$select private.cleanup_guest_accounts(false, 500)$$
);
```

İş kapalıyken ya da kaldırılmışken KVKK ve Koşullar'daki 30 gün cümlesi doğru değildir. Uzun süreli kapatma metin değişikliği gerektirir.

## 6. İzleme

```sql
-- son çalıştırmalar (pg_cron); status: succeeded | failed | running …
select d.runid, d.status, d.return_message, d.start_time, d.end_time,
       d.end_time - d.start_time as duration
from cron.job_run_details d
where d.jobid = (select jobid from cron.job where jobname = 'histoguessr-guest-cleanup')
order by d.start_time desc
limit 10;

-- yalnız başarısızlar (son 30 gün)
select d.start_time, d.return_message
from cron.job_run_details d
where d.jobid = (select jobid from cron.job where jobname = 'histoguessr-guest-cleanup')
  and d.status = 'failed'
  and d.start_time > now() - interval '30 days'
order by d.start_time desc;

-- özet satırları (yalnız sayılar); cron'un yazdıkları guest_cleanup.run
select id, created_at, action,
       detail->>'deleted' as deleted, detail->>'eligible' as eligible,
       detail->'skipped' as skipped, detail->>'more_remaining' as more_remaining,
       detail->>'duration_ms' as duration_ms
from private.admin_audit
where action like 'guest_cleanup.%'
order by id desc
limit 10;

-- eşleştirme: her başarılı pg_cron çalışması için aynı dakikada bir guest_cleanup.run satırı
select d.start_time, d.status,
       (select count(*) from private.admin_audit a
        where a.action = 'guest_cleanup.run'
          and a.created_at between d.start_time and coalesce(d.end_time, d.start_time) + interval '1 minute') as audit_rows
from cron.job_run_details d
where d.jobid = (select jobid from cron.job where jobname = 'histoguessr-guest-cleanup')
order by d.start_time desc
limit 10;
```

Beklenen: her gün UTC 00:30 civarı bir `succeeded` satırı ve ona karşılık bir `guest_cleanup.run` audit satırı. `more_remaining = true` birkaç gün üst üste görülürse parti (500) birikmeye yetmiyor demektir. Bu durumda elle ek parti çalıştırılır (adım 3) ya da parti boyutu yeni bir migration'la büyütülür.

`cron.job_run_details` pg_cron tarafından kendiliğinden temizlenmez. Günde bir satırla büyümesi önemsizdir, gerekirse eski satırlar silinebilir: `delete from cron.job_run_details where end_time < now() - interval '90 days';`.

## Bilinen sınırlar

- 30 gün oynanmamış ama tarayıcısı açık kalmış bir misafirin hesabı silinir. Elindeki erişim jetonu en çok 1 saat daha geçerli görünür; bu sürede yapılan oyun çağrıları hata alır. Jeton yenilemesi başarısız olunca istemci yeni bir misafir oturumu açmalıdır (tarayıcıda denenmedi).
- Her çalıştırma tüm misafirlerin son etkinliğini hesaplar (indeks gerektirmeyen tam tarama). Misafir sayısı çok büyürse performans gözden geçirilmeli.
