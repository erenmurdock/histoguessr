# A10.6 – Misafir hesap temizliği: işletim

30 gündür etkinliği olmayan misafir (anonim) hesaplar, tüm verileriyle birlikte `private.cleanup_guest_accounts` ile silinir. Kalıcı hesaplar asla aday olmaz. Fonksiyon istemciden çağrılamaz; yalnızca SQL Editor (postgres) ve pg_cron çağırır.

> **Durum:** Zamanlanmış iş KURULU DEĞİL. Aşağıdaki adımlar elle ve sırayla yapılır. Dry run sayıları onaylandıktan sonra, canlıdan (A10.3) önce zamanlama ayrı bir migration'a (`a10_6b`) taşınacak. Cron açık değilken KVKK ve Koşullar sayfasındaki "30 gün sonra silinir" cümlesi doğru değildir.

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

## 4. Zamanlamayı kur (onaydan sonra)

Supabase'de pg_cron UTC kullanır. Türkiye sürekli UTC+3 olduğu için TR 03:30 = UTC 00:30:

```sql
select cron.schedule(
  'histoguessr-guest-cleanup',
  '30 0 * * *',
  $$select private.cleanup_guest_accounts(false, 500)$$
);
```

İş SQL Editor'den (postgres rolüyle) kurulduğu için postgres olarak çalışır ve private fonksiyonu çağırabilir.

## 5. Kapatma

```sql
select cron.unschedule('histoguessr-guest-cleanup');
```

## 6. İzleme

```sql
-- son çalıştırmalar (pg_cron)
select jobid, status, return_message, start_time, end_time
from cron.job_run_details
where jobid = (select jobid from cron.job where jobname = 'histoguessr-guest-cleanup')
order by start_time desc
limit 10;

-- özet satırları (yalnız sayılar)
select created_at, action, detail
from private.admin_audit
where action like 'guest_cleanup.%'
order by id desc
limit 10;
```

## Bilinen sınırlar

- 30 gün oynanmamış ama tarayıcısı açık kalmış bir misafirin hesabı silinir. Elindeki erişim jetonu en çok 1 saat daha geçerli görünür; bu sürede yapılan oyun çağrıları hata alır. Jeton yenilemesi başarısız olunca istemci yeni bir misafir oturumu açmalıdır (tarayıcıda denenmedi).
- Her çalıştırma tüm misafirlerin son etkinliğini hesaplar (indeks gerektirmeyen tam tarama). Misafir sayısı çok büyürse performans gözden geçirilmeli.
