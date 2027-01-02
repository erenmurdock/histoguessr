# Veritabanı kontrol betikleri

Tüm betikler Supabase Dashboard → SQL Editor'de, ilgili migration'lar `supabase db push --remote` ile gönderildikten sonra çalıştırılır. Hiçbiri veriyi kalıcı olarak değiştirmez.

| Betik | Ne kontrol eder | Ne zaman | Beklenen çıktı |
|---|---|---|---|
| `a2_1_schema_check.sql` | A2.1 sonrası şema: tablolar, RLS açık, **policy yok, istemci yetkisi yok** | Yalnızca A2.1 gönderildikten sonra, A2.2'den önce | İlk satır `00 SUMMARY … OK` |
| `a2_1_constraint_tests.sql` | Tablo içi kısıtlar (CHECK, FK, UNIQUE) | A2.1'den sonra her zaman (A2.2 sonrası da) | `A2.1 constraint tests: 63 passed, 0 failed` |
| `a2_2_schema_check.sql` | A2.2 sonrası şema: erişim matrisi (policy, tablo ve sütun yetkileri birebir), private şema, trigger'lar, profil eksiksizliği | A2.2 gönderildikten sonra, A3.2'den önce | İlk satır `00 SUMMARY … OK` (A3.2 sonrası bkz. notlar) |
| `a2_2_rls_tests.sql` | Gerçek RLS davranışı (A, B, misafir, anon), otomatik profil, yayın/günlük/dönem filtresi kuralları | A2.2 gönderildikten sonra | `A2.2 RLS tests: N passed, 0 failed, 0 skipped` |
| `a3_1_scoring_vectors.py` | Puan formülünün bağımsız Python (yalnızca stdlib) uygulaması; beklenen değerleri `a3_1_scoring_tests.sql` (77 vektör, D = 1500) ve `a3_2_scoring_scale_tests.sql` (D'li 15 vektör + 77 vektör D = 1500 ile) içindeki üretilmiş bloklara yazar | Yerelde, push'tan önce: `python supabase\tests\a3_1_scoring_vectors.py --check` | `up to date, 77 vectors + 92 scaled vectors` |
| `a3_1_scoring_tests.sql` | `private.score_round` / `private.haversine_km`: beklenen değerler, özellikler, geçersiz girdi (22023), anon/authenticated/service_role çağıramaz (42501) | A3.1 gönderildikten sonra (A3.2 sonrası da: `score_round` artık sarmalayıcı, sonuçlar aynı kalmalı; A3.5'ten beri yeni yıl eğrisini bekler) | `A3.1 scoring tests: 126 passed, 0 failed, 0 skipped` |
| `a3_2_schema_check.sql` | A3.2 sonrası şema: A2.2 kontrollerinin tamamı + 5 RPC yalnızca authenticated'a açık, `regions.scoring_scale_km`, puan fonksiyonları | A3.2 gönderildikten sonra (`a2_2_schema_check.sql` yerine) | İlk satır `00 SUMMARY … OK` |
| `a3_2_scoring_scale_tests.sql` | `private.score_round_with_scale` (D girdi): üretilmiş vektörler, `score_round` = `score_round_with_scale(…, 1500)` (768 girdi), geçersiz D (22023), bölge değerleri ve CHECK, istemci/service_role çağıramaz (42501) | A3.5 gönderildikten sonra (yeni yıl eğrisini bekler) | `A3.2 scoring scale tests: 125 passed, 0 failed, 0 skipped` |
| `a3_3_schema_check.sql` | A3.3 sonrası şema: `a3_2_schema_check` kontrollerinin tamamı + 7 RPC yalnızca authenticated'a açık, Günlük yardımcıları (İstanbul tarihi, 120 sn, tek-günlük indeksi) | A3.3 gönderildikten sonra (`a3_2_schema_check.sql` yerine) | İlk satır `00 SUMMARY … OK` |
| `a3_3_daily_rpc_tests.sql` | Günlük Meydan Okuma: tarih sınırları, set üretimi (tek kez, aynı sıra, hiç kullanılmamış öncelikli), tek deneme, ipucu yok, 120 sn + tolerans, D = 1500, serbest oyundan dışlama ve set önce oluşturma, `get_daily_status` anahtar kümesi/sızıntı, yetkiler, misafir, yayında < 5 görsel, admin'in günü, kural 4 (İstanbul) | A3.3 gönderildikten sonra | `A3.3 daily RPC tests: 99 passed, 0 failed, 0 skipped` |
| `a3_2_game_rpc_tests.sql` | 5 oyun RPC'si: iki kullanıcıyla hile denemeleri, cevap sızıntısı (yanıt alanları birebir + gizli işaretçiler), tek tahmin, sunucu süresi (tolerans, zaman aşımı, terk edilen tur), sıra, görsel seçimi, sayım ↔ oluşturma tutarlılığı, girdi doğrulama, yetkiler | A3.2 gönderildikten sonra | `A3.2 game RPC tests: 210 passed, 0 failed, 0 skipped` |
| `a5_5_schema_check.sql` | A5.5 sonrası: `get_game_summary` özellikleri/yetkileri, istemcinin gizli tablolara hâlâ erişemediği, politika/RLS sayısı, authenticated'ın çalıştırabildiği tam 8 RPC (`a3_3_schema_check` bu 8. RPC'yi "diğer fonksiyon" diye `ok = false` listeler; beklenen) | A5.5 gönderildikten sonra | İlk satır `00 SUMMARY … 0 problem(s)` |
| `a5_5_game_summary_tests.sql` | `get_game_summary`: bitmemiş/terk edilmiş oyunda `55000 game_not_finished` (veri yok), başkasının/olmayan oyun aynı `P0002`, anon/service_role reddi, serbest ve günlük oyun özeti, anahtar kümesi, sızıntı (prompt/model/iç başlık/ipucu/kaynak), puanların `guesses` ile eşitliği, ipucu cezası, yıl farkı, zaman aşımı turu | A5.5 gönderildikten sonra | `A5.5 game summary tests: N passed, 0 failed, 0 skipped` |
| `a7_2_schema_check.sql` | A7.2 sonrası: `create_merge_ticket`/`claim_merge_ticket` özellikleri ve yetkileri, `private.merge_tickets` istemciye kapalı, 9 politika, authenticated'ın çalıştırabildiği tam 10 RPC (`a3_3`/`a5_5` şema kontrolleri yeni RPC'leri "diğer fonksiyon" diye `ok = false` listeler; beklenen) | A7.2 gönderildikten sonra | İlk satır `00 SUMMARY … 0 problem(s)` |
| `a7_3_schema_check.sql` | A7.3 sonrası: `get_profile_overview`/`export_my_data`/`delete_my_account` özellikleri ve yetkileri, `private.require_permanent_uid` kapalı, ad kısıtları, silme zinciri (tüm FK'ler CASCADE/SET NULL), 9 politika, authenticated'ın çalıştırabildiği tam 13 RPC | A7.3 gönderildikten sonra | İlk satır `00 SUMMARY … 0 problem(s)` |
| `a7_3_profile_tests.sql` | Profil: misafir erişemez (tablodaki `is_anonymous` esas), genel bakış sayıları, İstanbul günleriyle seri, dönem ortalaması, ad kuralları, dışa aktarım (bitmemiş oyunda cevap yok, iç alan yok), hesap silme (yanlış onay, eski oturum, admin, başarılı silmede iz kalmaz, başka kullanıcıya dokunulmaz) | A7.3 gönderildikten sonra | `A7.3 profile tests: N passed, 0 failed, 0 skipped` |
| `a8_1_schema_check.sql` | A8.1 sonrası: `get_admin_status`/`admin_list_images` özellikleri ve yetkileri, 5 private admin yardımcısı kapalı, `private.admin_audit` kapalı (service_role dahil) ve `actor_user_id` nullable + SET NULL, `user_roles`'a istemci yazma yolu yok, 9 politika, authenticated'ın çalıştırabildiği tam 15 RPC | A8.1 gönderildikten sonra | İlk satır `00 SUMMARY … 0 problem(s)` |
| `a8_1_admin_tests.sql` | Admin: `get_admin_status` (misafir/kalıcı/aal1/aal2 admin, tablodaki `is_anonymous` esas), `admin_list_images` reddi (`admin_required` / yalnız admin için `mfa_required`, argümandan önce), aal2 admin ile sayfalama ve cevap alanları, okumanın loglanmaması, private yardımcılar kapalı, `user_roles`'a yazılamaz, `admin_audit` erişimi yok, kısıtlar, aktör silinince satır kalır (`actor_user_id` null) | A8.1 gönderildikten sonra | `A8.1 admin tests: N passed, 0 failed, 0 skipped` |
| `a8_2_schema_check.sql` | A8.2 sonrası: `admin_list_images` yeni 5 parametreli imza (eski 2 parametreli yok, tek aşırı yükleme), `admin_pool_stats` özellikleri ve yetkileri (STABLE, SECURITY DEFINER, yalnız authenticated), gövde kuralları (require_admin ilk, kaçışlı arama, denetim kaydı yok, yalnız sayaç), 9 politika, authenticated'ın çalıştırabildiği tam 16 RPC | A8.2 gönderildikten sonra | İlk satır `00 SUMMARY … 0 problem(s)` |
| `a8_2_admin_pool_tests.sql` | Görsel havuzu: yetkisiz/aal1 çağıranlar iki RPC'de de `admin_required`/`mfa_required` (geçersiz argümanlarda da aynı), durum/tür filtreleri tek tek ve birlikte, `invalid_filter`/`invalid_query`, arama (büyük/küçük harf, kırpma, Türkçe karakter, `%` `_` `\` kaçışı, 4 arama alanı), filtrelenmiş `total` ve sayfalama, öğe alanları değişmedi, `admin_pool_stats` sayaçları ve `daily_scheduled_days` | A8.2 gönderildikten sonra | `A8.2 admin pool tests: N passed, 0 failed, 0 skipped` |
| `a8_3_schema_check.sql` | A8.3 sonrası: 6 yeni admin RPC'si (özellikler, yetkiler, STABLE/VOLATILE, `require_admin` ilk deyim, yazanlar denetim kaydı yazar), `admin_list_images`/`admin_pool_stats` `archived_at`'i bilir, 23 private yardımcı kapalı, `private.image_uploads` kapalı, yeni sütun ve kısıtlar, oyuncu yolları yeni gizli alanları okumaz, lisans beyaz listesi vektörleri, 9 politika, authenticated'ın çalıştırabildiği tam 22 RPC | A8.3 gönderildikten sonra | İlk satır `00 SUMMARY … 0 problem(s)` |
| `a8_3_authoring_tests.sql` | Görsel ekleme/düzenleme: 6 RPC'de yetkisiz/aal1 reddi (geçersiz argümanda da aynı, hiçbir satır yazılmaz), rezervasyon + tamamlama (anahtar biçimi, başkasının/süresi dolmuş/iki kez, dosya kuralları, aynı dosya, oran sınırları), oluşturma (zorunlu 5 alan, yasak anahtarlar, her alan kuralı ve hata kodu, taslak/tam gerçek/AI, yükleme tek kullanım), güncelleme (revizyon, çekirdek kilidi: yayında ve turda kullanılmış, yayın sorunu eklenemez, tür değişimi, yeni dosya, arşiv), durum (yayın sorunları tek tek, günlük kilidi bugün/gelecek/geçmiş, arşiv/geri alma), gerçek oyunla sızıntı taraması (hikâye, etiket, kaynak adı, iç başlık oyuncuya gitmez; arşivlenen görsel havuzdan çıkar), denetim kaydı (satır sayısı, yalnız alan adları), liste/sayaçlarda `archived`, katalog | A8.3 gönderildikten sonra | `A8.3 authoring tests: N passed, 0 failed, 0 skipped` |
| `a7_2_merge_tests.sql` | Aktarım bileti: misafir bilet alır/kalıcı alamaz (tablodaki `is_anonymous` esas), 5 bilet sınırı, düz jeton hiçbir tabloda yok, claim → oyunlar taşınır (rounds/guesses takip eder), tekrar/süresi dolmuş/yanlış/kendi/kaynağı kalıcılaşmış hepsi AYNI `ticket_invalid`, günlük çakışması atlanır, `user_roles` taşınmaz, anon/service_role reddi | A7.2 gönderildikten sonra | `A7.2 merge tests: N passed, 0 failed, 0 skipped` |
| `a11_0a_schema_check.sql` | A11.0a sonrası: profil sütunları (`avatar_id`, `nickname_key`, `nickname_set_at`), benzersiz kısmi indeks, istemci yalnız `locale` güncelleyebilir, `profiles_update_own` ad koşulu taşımaz, 12 private ad fonksiyonu ve 3 private tablo kapalı, blok listesi (≥ 77 terim + örnek sorgular), backfill audit satırı (`updated_at` sağlaması değişmedi), 9 politika, authenticated'ın çalıştırabildiği tam 25 RPC. Ad göstermez, yalnız sayı | A11.0a gönderildikten sonra | İlk satır `00 SUMMARY … 0 problem(s)` |
| `a11_0a_profile_identity_tests.sql` | Takma ad + avatar: normalize vektörleri, biçim kuralları, Türkçe harflerle benzersizlik, blok listesi (her terim, contains/exact, parça ve sondaki rakam kuralı, 87 masum ad, kabul edilen sınırlar), 30 günde 3 değişiklik, otomatik misafir adı, yetkiler (misafir, sahte JWT, anon/service_role, doğrudan sütun yazımı), `check_nickname` şekli/sızıntı/hız sınırı, aktarma uyumu, backfill `updated_at`'i değiştirmez, silinen hesabın adı serbest kalır | A11.0a gönderildikten sonra | `A11.0a profile identity tests: N passed, 0 failed, 0 skipped` |
| `a8_5_schema_check.sql` | A8.5 sonrası: 3 yeni admin RPC'si (özellikler, yalnız authenticated), private silme adımı kapalı, `private.file_cleanup_queue` (RLS, politika ve istemci yetkisi yok, anahtar biçimi CHECK), denetim indeksi, `images` FK'leri (turlar/günlük RESTRICT, cevap CASCADE, yükleme SET NULL), 9 politika, authenticated'ın çalıştırabildiği tam 28 RPC | A8.5 gönderildikten sonra | İlk satır `00 SUMMARY … 0 problem(s)` |
| `a8_5_draft_delete_tests.sql` | Taslak silme: 3 RPC × 12 aktör reddi, temiz taslak silinir (cevap/ipucu/hikâye/yükleme kaydı gider, anahtar kuyruğa, denetim yalnız kimlik + sayı), aynı dosya/başlık yeniden yüklenebilir, reddedilenler (yayınlanmış, yayınlanıp geri alınmış, arşivli, incelemede, audit'siz, yükleme kaydı yok, turda kullanılmış), olmayan id, çift silme, toplu kısmi başarı, geçersiz dizi, değiştirilmiş dosyanın tüm anahtarları, kuyruk RPC'leri, yetkiler, kilit sırası | A8.5 gönderildikten sonra | `A8.5 draft delete tests: N passed, 0 failed, 0 skipped` |
| `api/a3_4_api_cheat_check.py` | Gerçek HTTP API (Auth + PostgREST) üzerinden hile denemesi: iki anonim kullanıcı, gizli tablolar, yazma yasağı, anon/private erişimi, serbest oyun + günlük akışı, cevap sızıntısı taraması, başkasının kimlikleri, OpenAPI, süre aşımı (~35 sn bekler), bir oda oyunu (`l)`, A13.3 gerekir). **SQL Editor'de değil, PowerShell'de** çalışır; aşağıdaki "A3.4" bölümüne bakın | A3.3 push edilip seed çalıştırıldıktan sonra | `N passed, 0 failed` |

## A3.4 API hile denemesi

Bu betik dev projesindeki gerçek API'ye istek atar (yalnızca Python standart kütüphanesi). Anahtarı dosyaya yazmaz, ekrana basmaz (en çok ilk 6 karakter). `sb_secret_…` öneki ya da JWT'de `role=service_role` görürse hemen reddeder (çıkış kodu 2). Hiçbir yerde service_role anahtarı kullanılmaz. **Yalnızca `histoguessr-dev`'e karşı çalıştırın.**

Ön koşullar:
- A13.3'e kadar tüm migration'lar dev'e gönderilmiş olmalı (`l)` bölümü oda RPC'lerini kullanır).
- Dashboard → Authentication → Sign In / Providers → **Anonymous sign-ins açık**, **CAPTCHA (Turnstile) kapalı** (dev'de; canlıda A5'te açılacak).
- Python 3 (stdlib yeterli); ek paket kurulmaz.

Sıra:

1. **Seed** (SQL Editor): `supabase/dev_seed/a3_4_dev_seed.sql` içeriğini yapıştırıp çalıştırın. Son satırdaki özet `12 | 12 | 36 | 12` olmalı. Tekrar çalıştırmak aynı kayıtları iki kez eklemez.
2. **Betik** (PowerShell, proje kökünde). Anahtarı yalnızca o oturum için verin; dosyaya yazmayın:

   ```powershell
   $env:SUPABASE_URL = 'https://<proje-ref>.supabase.co'
   $env:SUPABASE_PUBLISHABLE_KEY = '<publishable anahtar>'
   python supabase\tests\api\a3_4_api_cheat_check.py
   Remove-Item Env:SUPABASE_URL, Env:SUPABASE_PUBLISHABLE_KEY
   ```

   Anahtarı panelden kopyalayın (API Keys → Publishable). Komutu yapıştırdıktan sonra PowerShell geçmişinde kalmaması için yeni bir pencerede çalıştırıp pencereyi kapatın. Beklenen son satır: `N passed, 0 failed` (çıkış kodu 0). Süre ≈ 2–3 dk (oda oyunu ~1 dk; 30 sn'lik tur süresi dolana kadar bekler). Anonim giriş IP başına saatlik sınıra tabidir; betik her çalışmada 2 anonim kullanıcı açar.
3. **Anonim kullanıcıları temizleyin.** Betik sonunda kullanıcı, oyun ve tur kimliklerini ve yapıştırılabilir bir `delete from auth.users where id in (…)` satırını listeler. İsterseniz SQL Editor'de çalıştırın (profil, oyun, tur ve tahminler cascade ile gider). Bu adım seed temizliğinden önce ya da sonra yapılabilir.
4. **Seed temizliği** (SQL Editor): önce betiğin yazdığı `delete from private.rooms …` satırı (oda seed görsellerine bağlıdır), sonra `supabase/dev_seed/a3_4_dev_seed_cleanup.sql`. Seed görsellerini, bunları kullanan oyunları, günlük setleri ve görselleri siler; son sorgu `0 | 0 | 0 | 0` döndürmelidir. Not: betik bugünün günlük setini oluşturur; set seed görseli içeriyorsa temizlik onu da siler (sonraki ilk istekte yeniden üretilir).

Bir satır `FAIL` verirse çıktının tamamını saklayın; hile kontrol listesi: `docs/security/anti-cheat-checklist.md`.

## A3.1 kuru deneme (push öncesi, SQL Editor)

Migration'ı veritabanını değiştirmeden denemek için SQL Editor'e şunu yapıştırın:

```sql
begin;
-- 1) supabase/migrations/20261116100000_a3_1_scoring_functions.sql içeriğinin tamamı
-- 2) supabase/migrations/20261116100100_a3_1_security_assert.sql içeriğinin tamamı
select * from private.score_round(1900, 1910, 41.0082, 28.9784, 25, 1905, 41.0082, 28.9784, 0);
-- beklenen: 5000 | 5000 | 0 | 10000 | 0 | 0
rollback;
```

Hata çıkarsa işlem zaten geri alınır. Çıktıda (Messages) `A3.1 security assertion passed.` görülmelidir. Ardından `supabase db push --remote` kullanıcı tarafından çalıştırılır.

## A3.1 test sırası (push sonrası)

1. `python supabase\tests\a3_1_scoring_vectors.py --check` → `up to date, 33 vectors`
2. `supabase db push --remote` → `A3.1 security assertion passed.`
3. `a2_2_schema_check.sql` → `00 SUMMARY … OK` (yeni private fonksiyonlar da kurala uyar)
4. `a3_1_scoring_tests.sql` → `A3.1 scoring tests: 80 passed, 0 failed, 0 skipped`
5. İsteğe bağlı: `a2_2_rls_tests.sql` → değişmeden geçer

## A3.2 kuru deneme (push öncesi, SQL Editor)

Üç migration'ı veritabanını değiştirmeden denemek için SQL Editor'e şunu yapıştırın:

```sql
begin;
-- 1) supabase/migrations/20261116200000_a3_2_region_scoring_scale.sql içeriğinin tamamı
-- 2) supabase/migrations/20261116200100_a3_2_game_rpcs.sql içeriğinin tamamı
-- 3) supabase/migrations/20261116200200_a3_2_security_assert.sql içeriğinin tamamı
select * from private.score_round(1900, 1910, 41.0082, 28.9784, 25, 1905, 41.0082, 28.9784, 0);
-- beklenen: 5000 | 5000 | 0 | 10000 | 0 | 0  (score_round artık sarmalayıcı, sonuç aynı)
select id, scoring_scale_km from public.regions order by sort_order;
-- beklenen: turkey 125, europe 350, middle_east 260, asia 750, africa 600, americas 1100, oceania 400
rollback;
```

Hata çıkarsa işlem zaten geri alınır. Çıktıda (Messages) `A3.2 security assertion passed.` görülmelidir. Ardından `supabase db push --remote` kullanıcı tarafından çalıştırılır.

## A3.2 test sırası (push sonrası)

1. `python supabase\tests\a3_1_scoring_vectors.py --check` → `up to date, 33 vectors + 48 scaled vectors`
2. `supabase db push --remote` → `A3.2 security assertion passed.`
3. `a3_2_schema_check.sql` → `00 SUMMARY … OK`
4. `a2_1_constraint_tests.sql` → `A2.1 constraint tests: 63 passed, 0 failed`
5. `a2_2_rls_tests.sql` → `A2.2 RLS tests: N passed, 0 failed, 0 skipped` (değişmeden geçer)
6. `a3_1_scoring_tests.sql` → `A3.1 scoring tests: 80 passed, 0 failed, 0 skipped` (`score_round` sarmalayıcısının kanıtı)
7. `a3_2_scoring_scale_tests.sql` → `A3.2 scoring scale tests: 81 passed, 0 failed, 0 skipped`
8. `a3_2_game_rpc_tests.sql` → `A3.2 game RPC tests: 210 passed, 0 failed, 0 skipped`

## A3.3 kuru deneme (push öncesi, SQL Editor)

Üç yeni migration'ı veritabanını değiştirmeden denemek için SQL Editor'e şunu yapıştırın:

```sql
begin;
-- 1) supabase/migrations/20261117100000_a3_3_daily_helpers.sql içeriğinin tamamı
-- 2) supabase/migrations/20261117100100_a3_3_daily_rpcs.sql içeriğinin tamamı
-- 3) supabase/migrations/20261117100200_a3_3_security_assert.sql içeriğinin tamamı
select private.daily_date_at(now()), private.daily_next_start(private.daily_date_at(now()));
-- beklenen: bugünün İstanbul tarihi | ertesi günün İstanbul 00:00'ı
rollback;
```

Çıktıda (Messages) `A3.3 security assertion passed.` görülmelidir. Test betiği (`a3_3_daily_rpc_tests.sql`) migration'lar bu `begin;` içindeyken de çalışır: betiğin kendi `begin;` ve son `rollback;` satırlarını çıkarıp `do $do$ … $do$;` bloğunun öncesindeki yardımcı `create function pg_temp…` ifadeleriyle birlikte migration'lardan hemen sonra yapıştırın; betik her zaman bilinçli hatayla biter ve hepsini geri alır. Ardından `supabase db push --remote` kullanıcı tarafından çalıştırılır.

Push öncesi sıra: (1) `python supabase	ests3_1_scoring_vectors.py --check`, (2) yukarıdaki kuru deneme, (3) kuru deneme içinde sırayla `a3_1_scoring_tests`, `a3_2_scoring_scale_tests`, `a3_2_game_rpc_tests`, `a3_3_daily_rpc_tests` (A3.2 testleri A3.3 öncesi de çalışır; hepsi `N passed, 0 failed` vermeli).

## A3.3 test sırası (push sonrası)

1. `supabase db push --remote` → `A3.3 security assertion passed.`
2. `a3_3_schema_check.sql` → `00 SUMMARY … OK`
3. `a2_1_constraint_tests.sql` → `A2.1 constraint tests: 63 passed, 0 failed`
4. `a2_2_rls_tests.sql` → `A2.2 RLS tests: N passed, 0 failed, 0 skipped`
5. `a3_1_scoring_tests.sql` → `A3.1 scoring tests: 80 passed, 0 failed, 0 skipped`
6. `a3_2_scoring_scale_tests.sql` → `A3.2 scoring scale tests: 81 passed, 0 failed, 0 skipped`
7. `a3_2_game_rpc_tests.sql` → `A3.2 game RPC tests: 210 passed, 0 failed, 0 skipped`
8. `a3_3_daily_rpc_tests.sql` → `A3.3 daily RPC tests: 99 passed, 0 failed, 0 skipped`

Not: `a3_3_daily_rpc_tests.sql` işlem içinde (geri alınır) tüm günlük satırlarını siler ve mevcut görselleri `draft` yapar; kalıcı hiçbir şey değişmez.

## A5.5 kuru deneme ve test sırası

Kuru deneme (push öncesi, SQL Editor): `begin;` → `20261118100000_a5_5_game_summary_rpc.sql` → `20261118100100_a5_5_security_assert.sql` (Messages: `A5.5 security assertion passed.`) → aynı işlemde `a5_5_game_summary_tests.sql` (kendi `begin;`/`rollback;` satırlarını çıkar; bilinçli hatayla biter, hepsini geri alır) → ardından `select to_regprocedure('public.get_game_summary(uuid)')` boş dönmeli (rollback kontrolü; fonksiyon henüz yok). Sonra kullanıcı `supabase db push --remote` çalıştırır ve push sonrası sırayla: `a5_5_schema_check.sql` → `a5_5_game_summary_tests.sql` (+ isteğe bağlı eski testlerin tekrarı).

Not: `a5_5_game_summary_tests.sql` işlem içinde (geri alınır) günlük satırlarını siler ve mevcut görselleri `draft` yapar.

## A7.2 kuru deneme ve test sırası

Kuru deneme (push öncesi, SQL Editor): `begin;` → `20261119100000_a7_2_merge_tickets.sql` → `20261119100100_a7_2_security_assert.sql` (Messages: `A7.2 security assertion passed.`) → aynı işlemde `a7_2_merge_tests.sql` (kendi `begin;`/`rollback;` satırlarını çıkar; bilinçli hatayla biter, hepsini geri alır) → ardından `select to_regprocedure('public.create_merge_ticket()'), to_regprocedure('public.claim_merge_ticket(text)')` iki boş dönmeli (rollback kontrolü). Sonra kullanıcı `supabase db push --remote` çalıştırır ve push sonrası sırayla: `a7_2_schema_check.sql` → `a7_2_merge_tests.sql`.

Not: `a7_2_merge_tests.sql` işlem içinde (geri alınır) günlük satırlarını siler ve mevcut görselleri `draft` yapar. Eşzamanlılık (aynı bileti iki sekmeden aynı anda kullanmak) tek oturumlu betikte yarıştırılamaz; `FOR UPDATE` kilidi migration'da, assert migration'ı kilidin varlığını denetler. Elle deneme: iki SQL Editor sekmesinde aynı jetonla `claim_merge_ticket` (birincisi `begin;` ile açık bırakılır): ikincisi bekler, birincisi commit olunca `ticket_invalid` döner.

## A7.3 kuru deneme ve test sırası

Kuru deneme (push öncesi, SQL Editor): `begin;` → `20261120100000_a7_3_profile_rpcs.sql` (başta `auth.users` DELETE yetkisi denetlenir) → `20261120100100_a7_3_security_assert.sql` (Messages: `A7.3 security assertion passed.`) → aynı işlemde `a7_3_profile_tests.sql` (kendi `begin;`/`rollback;` satırlarını çıkar; bilinçli hatayla biter, hepsini geri alır) → ardından `select to_regprocedure('public.get_profile_overview()'), to_regprocedure('public.export_my_data()'), to_regprocedure('public.delete_my_account(text)')` üçü de boş dönmeli (rollback kontrolü). Sonra kullanıcı `supabase db push --remote` çalıştırır ve push sonrası sırayla: `a7_3_schema_check.sql` → `a7_3_profile_tests.sql`.

Not: `a7_3_profile_tests.sql` işlem içinde (geri alınır) günlük satırlarını siler, mevcut görselleri `draft` yapar ve gerçek bir `delete from auth.users` çalıştırır (yalnızca sahte test kullanıcısı; rollback ile geri döner). Silme ile eşzamanlı oyun yazması tek oturumlu betikte yarıştırılamaz: silme profil satırını `FOR NO KEY UPDATE` kilitler (oyun RPC'leriyle aynı kilit).

## A8.1 kuru deneme ve test sırası

Ön koşul: A7.2 ve A7.3 dev'e gönderilmiş olmalı (assert A7.3 durumunu bekler).

Kuru deneme (push öncesi, SQL Editor):
1. Yeni bir sorgu penceresine sırasıyla yapıştır: `begin;` satırı, `20261121100000_a8_1_admin_roles.sql` içeriği, `20261121100100_a8_1_security_assert.sql` içeriği, `a8_1_admin_tests.sql` içeriği (kendi ilk `begin;` ve son `rollback;` satırları ÇIKARILARAK).
2. Tamamını tek seferde çalıştır.
3. Beklenen: hata olarak `A8.1 admin tests: N passed, 0 failed, 0 skipped. (Intentional error: everything is rolled back.)`; Messages'da önce `A8.1 security assertion passed.` görünür. Hata işlemi iptal eder, hiçbir şey kalmaz. Başka bir hata (ör. `A8.1 needs SELECT on auth.mfa_factors…` ya da `A8.1 security assertion failed: …`) görülürse push yapılmaz, çıktı bana iletilir.
4. Rollback kontrolü (ayrı çalıştırma): `select to_regprocedure('public.get_admin_status()'), to_regprocedure('public.admin_list_images(integer, integer)'), to_regclass('private.admin_audit');` → üçü de boş (null).

Push sonrası: kullanıcı `supabase db push --remote` → `a8_1_schema_check.sql` (`00 SUMMARY … 0 problem(s)`) → `a8_1_admin_tests.sql` → (isteğe bağlı) A3.4 API betiği (`i)` bölümü).

Not: `a8_1_admin_tests.sql` mevcut satırları değiştirmez; 6 sahte kullanıcı, 4 görsel (oluşturma zamanı ileride, en yeniler onlar), 3 MFA faktörü ve audit satırları ekler, hepsi geri alınır. `auth.mfa_factors`'a doğrudan satır ekler (sahte, `secret` = `A81FACTOR`).

Rol verme (elle, SQL Editor; e-posta yer tutucudur):

```sql
insert into public.user_roles (user_id, role)
select id, 'admin' from auth.users where email = '<ADMIN_EPOSTA>' and is_anonymous = false;
```

Kaldırma: `delete from public.user_roles where user_id = '<USER_UUID>' and role = 'admin';`

MFA kurtarma (telefon kaybı): `delete from auth.mfa_factors where user_id = '<USER_UUID>';` → kullanıcının oturumu aal1'e düşer (mevcut aal2 jetonu süresi dolana kadar geçerli kalabilir), panel yeniden TOTP kaydı ister (A8.1b).

## A8.2 kuru deneme ve test sırası

Ön koşul: A8.1 dev'e gönderilmiş olmalı (assert A8.1 durumunu bekler: 15 RPC, eski 2 parametreli `admin_list_images`).

Kuru deneme (push öncesi, SQL Editor):
1. Yeni bir sorgu penceresine sırasıyla yapıştır: `begin;` satırı, `20261122100000_a8_2_admin_pool.sql` içeriği, `20261122100100_a8_2_security_assert.sql` içeriği, `a8_2_admin_pool_tests.sql` içeriği (kendi ilk `begin;` ve son `rollback;` satırları ÇIKARILARAK).
2. Tamamını tek seferde çalıştır.
3. Beklenen: hata olarak `A8.2 admin pool tests: N passed, 0 failed, 0 skipped. (Intentional error: everything is rolled back.)`; Messages'da önce `A8.2 security assertion passed.` görünür. Hata işlemi iptal eder, hiçbir şey kalmaz. Başka bir hata (ör. `A8.2 security assertion failed: …`) ya da `FAIL` satırı görülürse push yapılmaz, çıktı bana iletilir.
4. Rollback kontrolü (ayrı çalıştırma): `select to_regprocedure('public.admin_list_images(integer, integer)') as a, to_regprocedure('public.admin_list_images(integer, integer, text, text, text)') as b, to_regprocedure('public.admin_pool_stats()') as c;` → `a` DOLU (eski imza geri geldi), `b` ve `c` boş (null).

Push sonrası: kullanıcı `supabase db push --remote` → `a8_2_schema_check.sql` (`00 SUMMARY … 0 problem(s)`) → `a8_2_admin_pool_tests.sql`.

Notlar:
- `a8_1_admin_tests.sql` ve `a8_1_schema_check.sql` A8.2'den sonra bilerek kırılır (eski imza ve "15 RPC" beklerler); A8.2 dosyaları onların yerini alır.
- `a8_2_admin_pool_tests.sql` mevcut satırları değiştirmez; 6 sahte kullanıcı, 6 görsel (oluşturma zamanı ileride; hepsinin başlığında `A82TEST` işareti var), 3 MFA faktörü ve 5–7 `daily_challenges` satırı ekler (yalnız tarih, görselsiz; bugünkü ve dünkü yalnız yoksa eklenir), hepsi geri alınır. Beklenen sayılar işlemden ÖNCE mevcut satır sayısına fixture eklenerek hesaplanır, bu yüzden görselli bir veritabanında da çalışır.
- Türkçe harfler: `ILIKE` veritabanı collation'ına bağlıdır. Aynı harf büyük/küçük (Ç/ç, Ö/ö, Ü/ü, Ş/ş) katlanır; noktalı/noktasız çiftler (İ/i, I/ı) birbirini bulmayabilir. `T3.tr.fold` ve `T3.tr.label` bu katlamayı dener: FAIL verirse veritabanı collation'ı Türkçe harfleri katlamıyordur (kod hatası değil, bilinen sınır); karar bana iletilir.
- `daily_scheduled_days` "bugün ve sonrası"nı sayar (bugün DAHİL; İstanbul tarihi, `private.daily_date_at`). Bugünün seti ilk istekte otomatik üretildiği için sayıya girer.

## A8.3 kuru deneme ve test sırası

Ön koşul: A8.2 dev'e gönderilmiş olmalı (assert A8.2 durumunu bekler: 16 RPC). `extensions.gen_random_bytes` (pgcrypto, `extensions` şeması) gerekir; Supabase'de vardır, migration başında denetlenir (A7.2 ile aynı).

Kuru deneme (push öncesi, SQL Editor):
1. Yeni bir sorgu penceresine sırasıyla yapıştır: `begin;` satırı, `20261124100000_a8_3_image_authoring.sql` içeriği, `20261124100100_a8_3_security_assert.sql` içeriği, `a8_3_authoring_tests.sql` içeriği (kendi ilk `begin;` ve son `rollback;` satırları ÇIKARILARAK).
2. Tamamını tek seferde çalıştır.
3. Beklenen: hata olarak `A8.3 authoring tests: N passed, 0 failed, 0 skipped. (Intentional error: everything is rolled back.)`; Messages'da önce `A8.3 security assertion passed.` görünür. Hata işlemi iptal eder, hiçbir şey kalmaz. Başka bir hata (ör. `A8.3 needs extensions.gen_random_bytes…`, `A8.3 security assertion failed: …`) ya da `FAIL` satırı görülürse push yapılmaz, çıktı bana iletilir.
4. Rollback kontrolü (ayrı çalıştırma): `select to_regprocedure('public.admin_get_image(uuid)') as a, to_regclass('private.image_uploads') as b, (select count(*) from pg_attribute where attrelid = 'public.images'::regclass and attname = 'archived_at') as c;` → `a` ve `b` boş (null), `c` = 0.

Push sonrası: kullanıcı `supabase db push --remote` → `a8_3_schema_check.sql` (`00 SUMMARY … 0 problem(s)`) → `a8_3_authoring_tests.sql`.

Notlar:
- `a8_2_admin_pool_tests.sql` ve `a8_2_schema_check.sql` A8.3'ten sonra bilerek kırılır: "16 RPC" (`T6.08`, şema kontrolü bölüm 10), `archived` artık geçerli bir filtre (`T2.bad(unknown status)`), liste öğesi `archived_at` + `revision` (`T4.05`) ve sayaçlar `archived` (`T5.shape`) kazandı. A8.3 dosyaları onların yerini alır. `a8_1_*` zaten A8.2'den beri kırık.
- `a8_3_authoring_tests.sql` mevcut satırları değiştirmez; 7 sahte kullanıcı (+ admin satırları, MFA faktörleri), kendi dönem/bölge kayıtları (`a83_*`), bir "eski" yayındaki görsel (hikâyesiz, 1200 px, beyaz liste dışı lisans: A4.1 betiğiyle eklenmiş görselleri temsil eder), testlerde oluşturulan görseller, yükleme rezervasyonları, `games`/`rounds` (gerçek bir serbest oyun) ve denetim satırları ekler; T5 içinde bugünün/gelecek/geçmiş günlük satırının 5. pozisyonunu geçici olarak değiştirir. Hepsi geri alınır. Gerçek R2'ye hiçbir şey yüklenmez (rezervasyonlar yalnız veritabanında).
- Yerelde (PostgreSQL 18, taklit `auth`) kuru deneme ve push sonrası sıra denendi: assert geçti, `346 passed, 0 failed`, şema kontrolü `0 problem(s) in 236 checks`; önceki A3.1–A7.2 testleri değişmeden geçti.
- **Bugünkü günlükteki görseli acilen kaldırmak** (panel `image_in_daily` verir, bilinçli): SQL Editor'de o günün 5 görselinden birini yayındaki başka bir görselle değiştir, sonra görseli panelden yayından al. Örnek (yer tutucular): `update public.daily_challenge_images set image_id = '<YENİ_YAYINDAKİ_GÖRSEL>' where challenge_date = '<TARİH>' and image_id = '<KALDIRILACAK_GÖRSEL>';` (yeni görsel o günün setinde olmamalı; işlem sonunda kurallar yine denetlenir).

## A11.1 kuru deneme ve test sırası

Ön koşul: A8.3 dev'e gönderilmiş olmalı (assert 22 + 1 = 23 RPC bekler).

Kuru deneme (push öncesi, SQL Editor):
1. Yeni bir sorgu penceresine sırasıyla yapıştır: `begin;` satırı, `20261125100000_a11_1_round_result.sql` içeriği, `20261125100100_a11_1_security_assert.sql` içeriği, `a11_1_round_result_tests.sql` içeriği (kendi ilk `begin;` ve son `rollback;` satırları ÇIKARILARAK).
2. Tamamını tek seferde çalıştır.
3. Beklenen: hata olarak `A11.1 round result tests: N passed, 0 failed, 0 skipped. (Intentional error: everything is rolled back.)`; Messages'da önce `A11.1 security assertion passed.` görünür. Başka bir hata ya da `FAIL` satırı görülürse push yapılmaz, çıktı bana iletilir.
4. Rollback kontrolü (ayrı çalıştırma): `select to_regprocedure('public.resume_game(uuid)') as a, to_regprocedure('private.closed_round_extras(uuid, uuid)') as b;` → ikisi de boş (null).

Push sonrası: kullanıcı `supabase db push --remote` → `a11_1_schema_check.sql` (`00 SUMMARY … 0 problem(s)`) → `a11_1_round_result_tests.sql` → regresyon: `a3_2_game_rpc_tests.sql`, `a3_3_daily_rpc_tests.sql`, `a5_5_game_summary_tests.sql`, `a8_3_authoring_tests.sql` (dördü de A11.1 için güncellendi, aşağıda). İsteğe bağlı: A3.4 API betiği (yeni `j)` bölümü).

Notlar:
- Güncellenen eski testler (bilinçli sözleşme değişikliği): `submit_guess` yanıtına `hints` (tüm ipucu kartları) ve `story` eklendi → `a3_2` ve `a3_3` beklenen alan listeleri (`c_paths_submit`) ve `a3_2` S5 sızıntı listesinden `A32HINT` (tahminden SONRA ipucu artık serbest); `get_game_summary` turlarına `story` eklendi → `a5_5` `c_paths`; `a8_3` T6'da tahmin sonrası ve özet yanıtında hikâye artık serbest (etiket / kaynak adı / iç başlık hâlâ yasak) ve T9.02 "23 RPC". Tahminden ÖNCEKİ yanıtlar için sızıntı denetimleri değişmedi.
- A11.1'den sonra bilerek kırılan şema kontrolleri: `a8_3_schema_check.sql` "rpc count" satırı (22 bekler, artık 23). Eski `a8_1_*`/`a8_2_*` zaten önceden kırıktı (A8.3 notu).
- Test, mevcut satırları değiştirmez: 3 sahte kullanıcı, kendi dönem/bölge kayıtları (`a111_*`), 10 sahte görsel (+ cevap, ipucu, hikâye), bugünün günlük seti (görsel 6–10) ve oyunlar ekler; tüm mevcut görselleri geçici olarak `draft` yapar ve mevcut günlük oyun/setleri siler. Hepsi geri alınır.
- Yerelde (PostgreSQL 18, taklit `auth`) kuru deneme ve push sonrası sıra denendi: assert geçti, `114 passed, 0 failed`; şema kontrolü `0 problem(s) in 102 checks`; `a3_2` 210, `a3_3` 99, `a5_5` 45, `a8_3` 346, `a7_2` 54 geçti. Testlerin gerçekten yakaladığı üç bozuk varyantla (kapı kaldırılmış, `year_error` yanlış, terk edilmiş oyun kontrolü yok) doğrulandı.

## A10.6 kuru deneme ve test sırası

Ön koşul: A11.1 dev'e gönderilmiş olmalı (assert 23 RPC ve A11.1 gövde kurallarını bekler). pg_cron GEREKMEZ (migration cron'a dokunmaz).

Kuru deneme (push öncesi, SQL Editor):
1. Yeni bir sorgu penceresine sırasıyla yapıştır: `begin;` satırı, `20261126100000_a10_6_guest_cleanup.sql` içeriği, `20261126100100_a10_6_security_assert.sql` içeriği, `a10_6_guest_cleanup_tests.sql` içeriği (kendi ilk `begin;` ve son `rollback;` satırları ÇIKARILARAK).
2. Tamamını tek seferde çalıştır.
3. Beklenen: hata olarak `A10.6 guest cleanup tests: N passed, 0 failed, 0 skipped. (Intentional error: everything is rolled back.)`; Messages'da önce `A10.6 security assertion passed.` görünür. Başka bir hata (ör. `A10.6 needs SELECT and DELETE on auth.users…`, `A10.6 needs SELECT on auth.identities…`, `A10.6 security assertion failed: …`) ya da `FAIL` satırı görülürse push yapılmaz, çıktı bana iletilir.
4. Rollback kontrolü (ayrı çalıştırma): `select to_regprocedure('private.cleanup_guest_accounts(boolean, integer)') as a, to_regprocedure('private.delete_account_cascade(uuid, boolean)') as b;` → ikisi de boş (null).

Push sonrası: kullanıcı `supabase db push --remote` → `a10_6_schema_check.sql` (`00 SUMMARY … 0 problem(s)`; `09 info` satırı yalnızca pg_cron durumunu gösterir) → `a10_6_guest_cleanup_tests.sql` → regresyon: `a7_3_profile_tests.sql` (`delete_my_account` artık ortak silme adımını kullanıyor). Sonra işletim adımları: `docs/ops/a10_6_guest_cleanup.md` (dry run → onay). Zamanlama artık A10.6b migration'ında (aşağıdaki bölüm).

Notlar:
- Test GERÇEK HESAPLARA DOKUNMAZ: her temizlik çağrısı `private.cleanup_guest_accounts_run(..., p_scope => <test kimlikleri>)` ile yalnızca 16 sahte hesabı görür. Kapsamsız giriş noktası yalnızca bir kez, dry run olarak çağrılır (gerçek misafirleri sayar, silmez). Her şey geri alınır.
- Test, eski tarihli bir günlük set (`2001-01-02`) ve kendi dönem/bölge/görsel kayıtlarını (`a106_*`, taslak) ekler. Profilleri, eski zaman damgalarıyla silip yeniden ekler (INSERT, `updated_at` tetikleyicisini çalıştırmaz).
- `a7_3_schema_check.sql` "03 body" satırı, `delete_my_account` gövdesinde `delete from auth.users` YA DA `delete_account_cascade(v_uid, false)` kabul edecek biçimde güncellendi. "rpc count" satırı A8'den beri bilerek kırık (13 bekler).
- Kilit davranışı tek oturumlu betikte yarıştırılamaz. Elle deneme: bir sekmede `begin; select 1 from public.profiles where user_id = '<ESKİ_MİSAFİR>' for update;` açık bırakılır, diğer sekmede `select private.cleanup_guest_accounts(false, 10);` çalıştırılır: o hesap 2 sn sonra `skipped.busy` sayılır, diğerleri silinmeye devam eder. Yalnızca dev'de ve gerçekten silinmesi uygun bir hesapla yapılmalıdır.
- Yerelde (PostgreSQL 18, taklit `auth`) kuru deneme ve push sonrası sıra denendi: assert geçti, `86 passed, 0 failed`, şema kontrolü `0 problem(s) in 74 checks`. Regresyonlar: `a7_3` 96, `a11_1` 114, `a7_2` 54, `a5_5` 45, `a8_3` 346, `a3_2` 210, `a3_3` 99 test geçti. Testlerin gerçekten yakaladığı beş bozuk varyantla doğrulandı (DELETE koşulunda hesap türü yok, rol atlaması yok, eşik `<=`, parti sınırı yok, identity atlaması yok). Kilit davranışı iki oturumla denendi (`busy` 1, diğer hesap silindi, sonraki çalıştırmada kalan hesap da silindi).

## A11.0a kuru deneme ve test sırası

Ön koşul: A10.6 dev'e gönderilmiş olmalı (migration `private.write_system_audit`'i kullanır ve yoksa anlaşılır bir hatayla durur; assert 23 + 2 = 25 RPC bekler).

Kuru deneme (push öncesi, SQL Editor):
1. Yeni bir sorgu penceresine sırasıyla yapıştır: `begin;` satırı, `20261127100000_a11_0a_profile_identity.sql` içeriği, `20261127100100_a11_0a_security_assert.sql` içeriği, `a11_0a_profile_identity_tests.sql` içeriği (kendi ilk `begin;` ve son `rollback;` satırları ÇIKARILARAK).
2. Tamamını tek seferde çalıştır.
3. Beklenen: hata olarak `A11.0a profile identity tests: N passed, 0 failed, 0 skipped. (Intentional error: everything is rolled back.)`; Messages'da önce `A11.0a security assertion passed.` görünür. Başka bir hata (ör. `A11.0a needs the A10.6 migrations first…`, `A11.0a back-fill changed profiles.updated_at; aborting`, `A11.0a security assertion failed: …`) ya da `FAIL` satırı görülürse push yapılmaz, çıktı bana iletilir.
4. Rollback kontrolü (ayrı çalıştırma): `select to_regprocedure('public.set_profile(text, integer)') as a, to_regclass('private.nickname_blocklist') as b;` → ikisi de boş (null).

Push sonrası: kullanıcı `supabase db push --remote` → `a11_0a_schema_check.sql` (`00 SUMMARY … 0 problem(s)`; `07 back-fill` satırında `rows=` misafir sayısı ve kalıcı hesapların kaçının ad seçimi beklediği görünür) → `a11_0a_profile_identity_tests.sql` → regresyon: `a7_3_profile_tests.sql`, `a2_2_rls_tests.sql`, `a10_6_guest_cleanup_tests.sql`, `a11_1_schema_check.sql`, `a10_6_schema_check.sql`, `a8_3_authoring_tests.sql` (hepsi A11.0a için güncellendi, aşağıda). İsteğe bağlı: A3.4 API betiği (yeni `k)` bölümü, `b6` etiketi).

Blok listesine terim ekleme (SQL Editor, yalnız admin; terim normalize biçimde saklanır, CHECK bunu zorlar):
```sql
insert into private.nickname_blocklist (term, kind, match)
values (private.nickname_filter_key('kelime'), 'offensive', 'exact');   -- ya da 'reserved' / 'contains'
```
Kural: 5 harften kısa ve başka kelimelerin içinde geçebilecek kökler `exact` (ad bütün olarak, ayraçla bölünen her parça ve sondaki rakamları atılmış hali karşılaştırılır); `contains` yalnız masum kelimede geçmesi çok zor uzun terimler için. Terim eklemeden önce dene: `select private.nickname_rule_problem(private.nickname_clean('Denenecek Ad'));` (null = geçer). Ekleme yalnız yeni seçilen adları etkiler; mevcut adlar değişmez.

Notlar:
- Güncellenen eski testler (bilinçli sözleşme değişikliği): istemci `display_name`'i artık doğrudan yazamaz (sütun yetkisi kaldırıldı, tek yazıcı `set_profile`) → `a2_2_rls_tests.sql` #52 ve #54 artık `42501`, #80 ve yönetici-yolu kontrolü yeni hesabın otomatik `Kâşif####` adını bekler; `a7_3_profile_tests.sql` T5 ad kısıtlarını tablo sahibi olarak dener (istemci yazımı `42501`), T2.05/T6.08 profil alan listelerine `avatar_id` (+ genel bakışta `nickname_set_at`, `nickname`) eklendi; "25 RPC": `a10_6_schema_check` (08), `a11_1_schema_check` (09), `a8_3_authoring_tests` T9.02, `a10_6_guest_cleanup_tests` T11.04.
- A11.0a'dan sonra bilerek kırılan eski aşama şema kontrolleri (önceki RPC'lerde de böyleydi): `a2_1`/`a2_2`/`a3_2`/`a3_3_schema_check.sql` `display_name` sütun yetkisini ve iki yeni RPC'yi "beklenmeyen fonksiyon" diye `ok = false` listeler; `a5_5`/`a7_2`/`a7_3`/`a8_2`/`a8_3` "rpc count" satırları zaten önceden kırıktı. Yerelde `a2_1_constraint_tests` (3), `a8_1_*`, `a8_2_*` hataları A11.0a öncesinde de aynıydı (değişmedi).
- Test, mevcut satırları değiştirmez: 5 sahte kullanıcı ekler (trigger onlara otomatik ad verir), blok listesine geçici bir terim ekler, sayaç/günlük satırları yazar, T10'da `profiles_set_updated_at` tetikleyicisini kısa süre kapatıp bir misafiri eskitir; hepsi geri alınır.
- Eşzamanlılık: aynı kullanıcının iki `set_profile` çağrısı profil satırı kilidinde sıraya girer. Tek oturumlu betikte yarıştırılamaz; elle deneme (yalnız dev, kalıcı bir test hesabıyla, 2 değişikliği kullanılmışken): 1. sekme `begin; select set_config('request.jwt.claims', '{"sub":"<KULLANICI>","role":"authenticated"}', true); set local role authenticated; select public.set_profile('Ad Üç');` (açık bırak), 2. sekme aynı ayarlarla `select public.set_profile('Ad Dört');` → bekler; 1. sekmede `commit;` → 2. sekme `nickname_rate_limited` alır.
- Yerelde (PostgreSQL 18, taklit `auth`) kuru deneme ve push sonrası sıra denendi: assert geçti, `149 passed, 0 failed`, şema kontrolü `0 problem(s) in 69 checks`; dolu veriyle (50 misafir + eski adlı kalıcı hesap, `updated_at` 40 gün önce) backfill 50 satıra ad verdi, hiçbir `updated_at` değişmedi. Regresyonlar: `a10_6` 86, `a11_1` 114, `a7_3` 96, `a2_2` 91 (+1 atlanan, önceden de), `a3_1` 80, `a3_2` 210, `a3_2` ölçek 81, `a3_3` 99, `a5_5` 45, `a7_2` 54, `a8_3` 346. Testlerin yakaladığı altı bozuk varyantla doğrulandı (leet yok, sınır 4, sütun yetkisi kalmış, backfill'de tetikleyici açık, parça adayı yok, yazım değişikliği sayılıyor). Kilit davranışı iki oturumla denendi (2. çağrı 1.'nin commit'ini bekledi ve `nickname_rate_limited` aldı; sayılan değişiklik 3'te kaldı).

## A12.1 kuru deneme ve test sırası (PastPin adının ayrılması)

Ön koşul: A11.0a dev'e gönderilmiş olmalı (blok listesi). Yeni migration: `20261223100000_a12_1_reserve_pastpin.sql` (yalnız `private.nickname_blocklist`'e `pastpin` [reserved, contains] ekler + içinde assert; yeni fonksiyon/tablo/yetki yok, RPC sayısı 28 kalır).

Önce (salt okunur): adında "pastpin" geçen mevcut takma adların sayısı. Migration bunları DEĞİŞTİRMEZ; yalnız bundan sonra seçilen adlar reddedilir.
```sql
select count(*) from public.profiles where private.nickname_filter_key(display_name) like '%pastpin%';
```

Kuru deneme (push öncesi, SQL Editor):
1. Yeni bir sorgu penceresine sırasıyla yapıştır: `begin;` satırı, `20261223100000_a12_1_reserve_pastpin.sql` içeriği, `a12_1_reserve_pastpin_tests.sql` içeriği (kendi ilk `begin;` ve son `rollback;` satırları ÇIKARILARAK).
2. Tamamını tek seferde çalıştır.
3. Beklenen: hata olarak `A12.1 reserve pastpin tests: 17 passed, 0 failed. (Intentional error: everything is rolled back.)`; Messages'da önce `A12.1 assertion passed.` görünür. Başka bir hata (`A12.1 needs the A11.0a migrations first…`, `A12.1 assertion failed: …`) ya da `FAIL` satırı görülürse push yapılmaz.
4. Rollback kontrolü (ayrı çalıştırma): `select count(*) from private.nickname_blocklist where term = 'pastpin';` → 0.

Push sonrası: kullanıcı `supabase db push --remote` → `a12_1_reserve_pastpin_tests.sql` → regresyon `a11_0a_profile_identity_tests.sql` (T4.01 artık "en az 77 terim" der; A12.1 ile 78 olur) ve `a11_0a_schema_check.sql` (zaten `>= 77`).

Yerelde (PostgreSQL 18, taklit `auth`, A12.5'te) denendi: kuru deneme `17 passed, 0 failed`, geri alma sonrası 0 satır; migration iki kez uygulandı, terim tek (toplam 78); `a11_0a_schema_check` 0 problem.

## A12.5 kaynak adı düzeltmesi (elle çalıştırılır, migration değil)

`supabase/ops/a12_5_rename_source_credit.sql`: `image_answers.author`, `source_name` ve `ai_model` içindeki "HistoGuessr" → "PastPin". Üç adım SQL Editor'de TEK TEK seçilip çalıştırılır (editör yalnız son sonucu gösterir): sütun başına sayı → `begin…commit` → kalan 0. Canlıda elle çalıştırıldı (kalan 0, yeni 5). Yayındaki görsellerde tetikleyici engeli yok (yalnız `updated_at` değişir). `ai_model` eklenmeden önceki hâli yerelde PostgreSQL 18'de yayındaki ve bugünkü günlükteki sahte görsellerle iki kez denendi: önce 4 satır, sonra 0; diğer sütunlar aynı (md5).

## A8.5 kuru deneme ve test sırası (taslak görsel silme)

Ön koşul: A11.0a dev'e gönderilmiş olmalı (assert 25 + 3 = 28 RPC bekler). Yeni migration'lar: `20261128100000_a8_5_draft_delete.sql`, `20261128100100_a8_5_security_assert.sql`.

Kuru deneme (push öncesi, SQL Editor):
1. Yeni bir sorgu penceresine sırasıyla yapıştır: `begin;` satırı, `20261128100000_a8_5_draft_delete.sql`, `20261128100100_a8_5_security_assert.sql`, `a8_5_draft_delete_tests.sql` (kendi ilk `begin;` ve son `rollback;` satırları ÇIKARILARAK). Tek seferde çalıştır.
2. Beklenen: hata olarak `A8.5 draft delete tests: N passed, 0 failed, 0 skipped. (Intentional error: everything is rolled back.)`; Messages'da önce `A8.5 security assertion passed.`.
3. Rollback kontrolü (ayrı çalıştırma): `select to_regprocedure('public.admin_delete_draft_images(uuid[])') as a, to_regclass('private.file_cleanup_queue') as b;` → ikisi de boş (null).

Push sonrası: kullanıcı `supabase db push --remote` → `a8_5_schema_check.sql` (`00 SUMMARY … 0 problem(s)`) → `a8_5_draft_delete_tests.sql` → regresyon (A8.5 için güncellendi): `a8_3_authoring_tests.sql`, `a10_6_guest_cleanup_tests.sql`, `a10_6_schema_check.sql`, `a11_1_schema_check.sql`, `a11_0a_schema_check.sql`. Sonra `supabase functions deploy admin-file-cleanup` (bkz. `docs/ops/a8_3_upload_setup.md` 4b).

Notlar:
- Güncellenen eski testler ("25 RPC" → "28 RPC", bilinçli sözleşme değişikliği): `a8_3_authoring_tests.sql` T9.02, `a10_6_guest_cleanup_tests.sql` T11.04, `a10_6_schema_check.sql` (08 public), `a11_1_schema_check.sql` (09 rpc count), `a11_0a_schema_check.sql` (08 public). Geçmiş migration ve assert dosyalarına dokunulmadı. Bilerek kırık kalanlar (önceden de kırıktı): `a8_1_*`, `a8_2_*`, `a8_3_schema_check.sql` "rpc count".
- RPC adları `..._file_removals`: `cleanup` sözcüğü `a10_6_schema_check.sql` "public'te temizlik fonksiyonu yok" kuralına takılırdı.
- Testler sahte kullanıcı + admin satırları, `a85_*` dönem/bölge ve gerçek RPC'lerle (rezerve → tamamla → oluştur) görseller yaratır; bir "betikle eklenmiş" (audit'siz) taslak ve bir tur doğrudan eklenir. Hepsi geri alınır. R2'ye hiçbir şey gitmez.
- **Eşzamanlılık (silme ↔ yayınlama), elle iki oturum (yalnız dev):** admin bir taslak oluştur. 1. oturum: `begin; select * from public.images where id = '<ID>' for update;` (açık bırak; yayınlama/düzenleme de aynı satırı kilitler). 2. oturum: admin claim'leriyle `select public.admin_delete_draft_images(array['<ID>']::uuid[]);` → bekler. 1. oturumda audit'e `image.status` + `status_to: published` yazıp `commit;` → 2. oturum `image_not_deletable` döner, görsel durur. Tersi (önce silme): yayınlama `image_not_found` alır. Yerelde iki oturumla denendi (silme ~3 sn bekledi, sonra `image_not_deletable`).
- Yerelde (PostgreSQL 18, taklit `auth`) kuru deneme ve push sonrası sıra denendi: assert geçti, `89 passed, 0 failed`, şema kontrolü `0 problem(s) in 42 checks`; regresyonlar: `a8_3` 346, `a10_6` 86 (+ şema 77), `a11_1` 114 (+ şema 102), `a11_0a` 149 (+ şema 69), `a7_3` 96, `a5_5` 45, `a7_2` 54, `a3_2` 210, `a3_3` 99, `a2_2` 91. Testlerin gerçekten yakaladığı sekiz bozuk varyantla doğrulandı (yayın geçmişi yok, arşiv kontrolü yok, durum kontrolü yok, eski anahtarlar kuyruğa girmiyor, audit kontrolü yok, yükleme kaydı kontrolü yok, tur kontrolü yok, kilit yok).

## A8.6 kuru deneme ve test sırası (yükleme sınırı)

Ön koşul: A8.3 gönderilmiş olmalı. Yeni migration: `20261227100000_a8_6_upload_limits.sql` (yalnız `admin_reserve_upload()`: saatte 60 → 1000, açık rezervasyon 20 → 200; içinde assert; yeni fonksiyon/tablo/yetki yok, RPC sayısı 28 kalır).

Kuru deneme (push öncesi, SQL Editor):
1. Yeni bir sorgu penceresine sırasıyla yapıştır: `begin;` satırı, `20261227100000_a8_6_upload_limits.sql` içeriği, `a8_3_authoring_tests.sql` içeriği (kendi ilk `begin;` ve son `rollback;` satırları ÇIKARILARAK).
2. Tamamını tek seferde çalıştır.
3. Beklenen: hata olarak `A8.3 authoring tests: 348 passed, 0 failed, 0 skipped. (Intentional error: everything is rolled back.)`; Messages'da önce `A8.6 assertion passed.` görünür. Başka bir hata ya da `FAIL` satırı görülürse push yapılmaz.
4. Rollback kontrolü (ayrı çalıştırma): `select prosrc ~ 'v_recent >= 1000' from pg_proc where oid = 'public.admin_reserve_upload()'::regprocedure;` → `false` (push sonrası `true`).

Push sonrası: kullanıcı `supabase db push --remote` → `a8_3_authoring_tests.sql` (348) → `a8_3_schema_check.sql` (`1 problem(s)`: yalnız bilerek kırık "rpc count" satırı, 22 bekler, 28 var; `admin_reserve_upload` satırı `ok = true`) → regresyon `a8_5_draft_delete_tests.sql`.

- `a8_3_authoring_tests.sql` T2b/T2c yeni sınırları bekler (199/999 kayıtta bir rezervasyon daha geçer, 200/1000'de `too_many_uploads`); A8.6 gönderilmeden çalıştırılırsa `T2b.00` ve `T2c.00` FAIL verir.
- Yerelde (PostgreSQL 18, taklit `auth`, A10.6b hariç) denendi: kuru deneme ve push sonrası `348 passed, 0 failed`, geri alma sonrası eski sınır; migration iki kez uygulandı; gövde farkı yalnız sınır satırı, yetkiler aynı; `a8_5` 89, şema kontrolü yukarıdaki gibi.

## A3.5 kuru deneme ve test sırası (yıl puanı eğrisi)

Yeni migration: `20261228100000_a3_5_year_score_curve.sql` (yalnız `private.score_round_with_scale` içindeki yıl puanı: k = max(12, (2026 − orta) × 0,10), üs = x·√x; içinde assert; yeni fonksiyon/tablo/yetki yok, RPC sayısı 28 kalır). Kayıtlı `guesses`/`games` puanlarına dokunmaz.

Yerelde, push'tan önce: `python supabase\tests\a3_1_scoring_vectors.py --check` → `year curve ok: …` ve `up to date, 77 vectors + 92 scaled vectors`.

Kuru deneme (push öncesi, SQL Editor):
1. Yeni bir sorgu penceresine sırasıyla yapıştır: `begin;` satırı, `20261228100000_a3_5_year_score_curve.sql` içeriği, `a3_1_scoring_tests.sql` içeriği (kendi ilk `begin;` ve son `rollback;` satırları ÇIKARILARAK).
2. Tamamını tek seferde çalıştır.
3. Beklenen: hata olarak `A3.1 scoring tests: 126 passed, 0 failed, 0 skipped. (Intentional error: everything is rolled back.)`; Messages'da önce `A3.5 assertion passed.` görünür. Başka bir hata ya da `FAIL` satırı görülürse push yapılmaz.
4. Rollback kontrolü (ayrı çalıştırma): `select prosrc ~ 'c_k_min constant double precision := 12' from pg_proc where proname = 'score_round_with_scale' and pronamespace = 'private'::regnamespace;` → `false` (push sonrası `true`).

Push sonrası: kullanıcı `supabase db push --remote` → `a3_1_scoring_tests.sql` (126) → `a3_2_scoring_scale_tests.sql` (125) → `a3_2_game_rpc_tests.sql` (210) → `a3_3_daily_rpc_tests.sql` (99) → `a5_5_game_summary_tests.sql` (45) → `a11_1_round_result_tests.sql` (114).

- `a3_1_scoring_tests.sql` ve `a3_2_scoring_scale_tests.sql` artık yeni eğriyi bekler; A3.5 gönderilmemiş veritabanında yıl vektörleri FAIL verir. Yukarıdaki eski bölümlerdeki 80/81 ve 33/48 sayıları A3.5 öncesine aittir.
- Yıl eğrisinin özellik testleri P08 (−2999..2026 her yıl, seçilmiş hatalar) ve P09 (her 100. yıl, 0–400 hata): hata 0 → 5000, hata büyüdükçe artmaz, hep 0–5000. Python betiği aynısını ~543.000 noktada denetler.
- Yerelde (PostgreSQL 18, taklit `auth`, A10.6b hariç) denendi: kuru deneme ve push sonrası yukarıdaki sayılar; geri alma sonrası eski eğri. Şema dökümü farkı yalnız fonksiyonun iki sabiti ve üs satırı; sahip, ACL, öznitelik ve imzalar aynı. Eski/yeni 40.992 girdide karşılaştırıldı: konum, ceza, `year_error`, `distance_km` farkı 0. Saklı puan satırları migration öncesi/sonrası aynı. Assert yedi bozuk varyantı yakaladı.

## A13.1 kuru deneme ve test sırası (oda ve lobi)

Yalnız dev projesi. Ön koşul: A3.5'e kadar tüm migration'lar gönderilmiş olmalı (assert 28 + 8 RPC bekler). Yeni migration'lar: `20261229100000_a13_1_room_tables.sql`, `20261229100100_a13_1_room_rpcs.sql`, `20261229100200_a13_1_security_assert.sql`.

Kuru deneme (push öncesi, SQL Editor):
1. Yeni bir sorgu penceresine sırasıyla yapıştır: `begin;` satırı, üç migration'ın içeriği (ad sırasıyla), `a13_1_room_lobby_tests.sql` içeriği (kendi ilk `begin;` ve son `rollback;` satırları ÇIKARILARAK). Tek seferde çalıştır.
2. Beklenen: hata olarak `A13.1 room lobby tests: 291 passed, 0 failed, 0 skipped. (Intentional error: everything is rolled back.)`; Messages'da önce `A13.1 security assertion passed.`. Başka bir hata ya da `FAIL` satırı görülürse push yapılmaz.
3. Rollback kontrolü (ayrı çalıştırma): `select to_regclass('private.rooms') is null and to_regprocedure('public.join_room(text, boolean)') is null;` → `true`.

Gönderme:
1. `supabase db push --remote --dry-run` → listede YALNIZ yukarıdaki 3 A13.1 dosyası olmalı. **Başka bir dosya çıkarsa DUR, push yapma**, listeyi bana ilet.
2. `supabase db push --remote`
3. `a13_1_schema_check.sql` → ilk satır `00 SUMMARY … 0 problem(s) in 105 checks`.
4. `a13_1_room_lobby_tests.sql` → 291 passed.

Yarış testi (yalnız yerel PostgreSQL; localhost dışını reddeder, kendi satırlarını siler): `python supabase\tests\a13_1_room_race.py --port <port> --db <veritabanı>` → `A13.1 room races: 27 passed, 0 failed`.

Dev'de isteğe bağlı elle kilit denemesi (iki SQL Editor sekmesi, iki farklı misafir uuid'si; push sonrası):

```sql
-- Sekme 1: önce oda kurar, sonra oda kilidini 15 sn tutar.
begin;
select set_config('request.jwt.claims', '{"sub":"<kullanıcı-1-uuid>","role":"authenticated"}', true);
set local role authenticated;
select public.create_room();          -- yanıttaki room.code'u not et
commit;
-- sonra yine sekme 1:
begin;
select 1 from private.rooms where code = '<KOD>' and closed_at is null for update;
select pg_sleep(15);
commit;
-- Sekme 2 (sekme 1 beklerken): ~15 sn bekler, sonra {"status": "ok", ...} döner:
begin;
select set_config('request.jwt.claims', '{"sub":"<kullanıcı-2-uuid>","role":"authenticated"}', true);
set local role authenticated;
select public.join_room('<KOD>');
commit;
-- Temizlik: delete from private.rooms where code = '<KOD>';
```

BİLEREK kırılan eski satırlar (dosyalara dokunulmadı; 28 yerine 36 RPC):
- Şema kontrolleri: `a8_5_schema_check` "11 rpc count" ve "07 fk" (`images`'a beşinci yabancı anahtar: `room_rounds`, RESTRICT); `a10_6b_schema_check` "04 public … 28"; `a10_6_schema_check` "08 public … 28"; `a11_0a_schema_check` "08 public … 28"; `a11_1_schema_check` "09 rpc count".
- Testler: `a8_3_authoring_tests` T9.02, `a8_5_draft_delete_tests` T8.01, `a10_6_guest_cleanup_tests` T11.04.
- Daha önce de kırık olan eski kontroller (`a2_1`, `a2_2`, `a3_2`, `a3_3` şema kontrolleri) 8 yeni RPC için 8'er satır daha gösterir; `a5_5`, `a7_2`, `a7_3`, `a8_1`, `a8_2`, `a8_3` şema kontrollerinin zaten kırık sayı satırı 28 yerine 36 der. Bunların dışında kırılan satır HATADIR.

Notlar:
- Test başta tüm oda satırlarını işlem İÇİNDE siler, sondaki hata geri getirir. O birkaç saniyede dev'de açık odaların istekleri bekler.
- Yerelde (PostgreSQL 18, taklit `auth`, A10.6b hariç) denendi: yukarıdaki sayılar; A13.1 öncesi 114 fonksiyonun gövdesi ve yetkisi ile eski tabloların sütunları birebir aynı.
- 23 bozuk varyant ve yakalayan testler (S = lobi testi, R = yarış, A = assert, Ş = şema kontrolü): istemciye tablo yetkisi S T1.table, A, Ş · anon'a RPC S T1.create_room.anon, A, Ş · RLS kapalı S T1.rls, A, Ş · oda kilidi yok (join) R1.2, R1.4, R3.1, A · (eylemler) R5.2, R5.3, A · kişi sınırı yok S T4.02, T4.08, R1.2 · sahiplik yok S T7.07, T8.01, T9.09 · üyelik yok (okuma) S T1.get_room_state.* · (eylem) S T1.set_room_ready.* vb. · `not_found` yerine hata S T3.06–T3.09, A · çıkarılan dönüyor S T8.09–T8.12 · `now()` S T2.05, T11.11, R5.2, R5.3, A · hızlı yolda kilit R4.1, A · yanıtta `user_id` S T2.01, T13.01, A · tek oda indeksi yok S T4.12, A, Ş · `join_no` yok S T8.05 · eski oda kapanmıyor (create) S T12.01, T12.02, A · (join) S T12.03, T12.04, A · çıkarılma her odada geçerli S T8.11 · damga kilit bekliyor R4.4, A · odalar id sırasıyla kilitlenmiyor R3.1 · profil kilidi yok R2.2 · ad indeksi yok S T6.06, T6.07, R6.2, A, Ş.

## A13.2 kuru deneme ve test sırası (oda oyun akışı)

Yalnız dev projesi. `<DEV_REF>` = dev projesinin kimliği (Project Settings → General → Reference ID); komutlarda her zaman açık yazılır. Ön koşul: A13.1 dev'e gönderilmiş olmalı (assert 36 + 4 RPC bekler). Yeni migration'lar: `20261229110000_a13_2_room_engine.sql`, `20261229110100_a13_2_room_game_rpcs.sql`, `20261229110200_a13_2_security_assert.sql`.

Kuru deneme (push öncesi, SQL Editor):
1. Yeni bir sorgu penceresine sırasıyla yapıştır: `begin;` satırı, üç migration'ın içeriği (ad sırasıyla), `a13_2_room_game_tests.sql` içeriği (kendi ilk `begin;` ve son `rollback;` satırları ÇIKARILARAK). Tek seferde çalıştır (yerelde ~30 sn sürer).
2. Beklenen: hata olarak `A13.2 room game tests: 218 passed, 0 failed, 0 skipped. (Intentional error: everything is rolled back.)`; Messages'da önce `A13.2 security assertion passed.`. Başka bir hata ya da `FAIL` satırı görülürse push yapılmaz.
3. Rollback kontrolü (ayrı çalıştırma): `select to_regclass('private.room_game_players') is null and to_regprocedure('public.start_room(uuid)') is null;` → `true`.

Gönderme:
1. `supabase db push --remote=<DEV_REF> --dry-run` → listede YALNIZ yukarıdaki 3 A13.2 dosyası olmalı. **Başka bir dosya çıkarsa DUR, push yapma**, listeyi bana ilet.
2. `supabase db push --remote=<DEV_REF>`
3. `a13_2_schema_check.sql` → ilk satır `00 SUMMARY … 0 problem(s) in 136 checks`.
4. `a13_2_room_game_tests.sql` → 218 passed. `a13_1_room_lobby_tests.sql` → 290 passed, 1 failed (yalnız T13.05, aşağıda).

Yarış testi (yalnız yerel, boş bir PostgreSQL test veritabanı; localhost dışını ve kendi günlük seti olan veritabanını reddeder, kendi satırlarını siler): `python supabase\tests\a13_2_room_race.py --port <port> --db <veritabanı>` → `A13.2 room game races: 82 passed, 0 failed`.

BİLEREK kırılan eski satırlar (dosyalara dokunulmadı; 36 yerine 40 RPC):
- `a13_1_room_lobby_tests` T13.05; `a13_1_schema_check` "exactly 36 public functions…" ve "27 room helpers" (şimdi 48).
- A13.1 bölümünde listelenen sayı satırları artık 36 yerine 40 der. Bunların dışında kırılan satır HATADIR.

Notlar:
- Test başta tüm oda satırlarını işlem İÇİNDE siler, sondaki hata geri getirir. O sürede dev'de açık odaların istekleri bekler.
- Dev'de bugünün günlük seti varsa test onu kullanır, yoksa kendi fotoğraflarından kurar (geri alınır).
- Yerelde (PostgreSQL 18, taklit `auth`, A10.6b hariç) denendi: yukarıdaki sayılar. Eski 149 fonksiyondan yalnız 5'i değişti (`private.room_expires_at`, `room_is_due`, `room_advance`, `room_state_view`, `room_remove_player`), 25 yeni fonksiyon; eski tablolarda tek fark `room_guesses_distance_with_score` kısıtı. Eski SQL testlerinin sonucu sayı satırları dışında aynı; A13.1 yarışları 27/27.
- Yanıt süresi (yerel, 10 kişilik oda, ortanca): açık turda değişmemiş sorgu ~3 ms, tam yanıt ~8 ms, sonuç ~14 ms, bitiş ~37 ms (bitiş yanıtı sürüm başına bir kez okunur).
- Yarış testi 9 durum dener: son iki tahmin, çift başlatma, çift "Şimdi geç", son tahmin ile süre dolumu, ayrılma ile son tahmin, kilitliyken okuma (O15), hesap silme ile kapanış, günlük set ile başlatma, temizlik.
- 45 bozuk varyant denendi (depoda değil), hepsi yakalandı (A = assert, Ş = şema kontrolü, T = oyun testi, G = yarış):
  - Sızıntı: puan gönderimde yazılıyor A T3.15 · `accepted` dışında alan A Ş T3.13 · geri sayımda fotoğraf A T2.03 · sonuçta sonraki fotoğraf A T3.29 · sonuçta hikâye A Ş T3.36 · açık turda cevap A Ş T3.01
  - Zaman: geçiş zamanı = fark edilen an T2.21 · tolerans yok Ş T2.18 · 5 sn kuralı yok T5.02 · atlamada tur numarası yok T5.05 · damga önce yazılıyor T7.20 · `now()` A T2.02 · bitiş ekranı kapanmıyor T7.24 · 6 saat denetimi yok T2.19 · süre üst sınırı yok T8.09 · vadesi gelen adım aranmıyor G1, G3–G7 ve oyun testi hata verir
  - Kim bekleniyor: ayrılan bekleniyor T3.28 · kimse göndermeden kapanıyor (K3) T4.11 · kopan hep bekleniyor T7.13 · kopan ilk turda beklenmiyor T7.11 · 25 sn sayılmıyor T7.14 · ayrılma turu kapatmıyor T7.04 · geri sayımda ayrılan oyunda kalıyor T2.15 · bitişte ayrılan işaretleniyor T7.09 · silinen hesap fark edilmiyor T8.02
  - Kilit: oda kilidi yok A G1.3 G2.2 G5.3 · puanlamadan önce oyuncu kilidi yok A G7.3
  - Puan ve sıra: bölge ölçeği yok T6.01 · formül kopyası A · eşitlikte süre yok T8.07 · `previous_rank` son turu da sayıyor T8.10 · cevap yoksa hata T8.06
  - Tahmin: boş tahmin erken kabul T3.04 · ikinci tahmin denetimi yok T3.14
  - Fotoğraf: görülmüş önemsiz T6.17 · odada kullanılmış önemsiz T6.22 · günlük set dışlanmıyor T6.20 · günün seti sabitlenmiyor G8.1 T6.21
  - Yetki: sahip denetimi yok T1.owner.skip · tek kişiyle başlıyor T2.01 · sahip olmayan tekrar oynatıyor T6.11 · lobiye dönüşte hazır kalıyor T6.12 · anon çağırabiliyor A Ş T1 · tablo istemciye açık A Ş T1 · RLS kapalı A Ş T1.rls

## A13.3 kuru deneme ve test sırası (oda: mevcut koda bağlantılar ve temizlik)

Yalnız dev projesi. Ön koşullar: A13.2 dev'e gönderilmiş; pg_cron panelden açık (A10.6b'den beri açık olmalı; yoksa yalnız son dosya `A13.3 needs the pg_cron extension…` hatasıyla durur). Yeni migration'lar:
- `20261229120000_a13_3_room_links.sql`
- `20261229120100_a13_3_room_cleanup.sql`
- `20261229120200_a13_3_security_assert.sql`
- `20261229120300_a13_3_room_cleanup_cron.sql`

Kuru deneme (push öncesi, SQL Editor), iki ayrı çalıştırma:
1. Yeni pencereye sırasıyla: `begin;` satırı, dört migration'ın içeriği (ad sırasıyla), `a13_3_room_links_tests.sql` içeriği (kendi ilk `begin;` ve son `rollback;` satırları ÇIKARILARAK). Yerelde ~13 sn sürer. Beklenen: Messages'da `A13.3 security assertion passed.`, sonra hata olarak `A13.3 room links tests: 102 passed, 0 failed, 0 skipped. (Intentional error: everything is rolled back.)`.
2. Aynısı `a13_3_cron_tests.sql` ile: `A13.3 cron tests: 11 passed, 0 failed.`.
3. Rollback kontrolü (ayrı çalıştırma): `select to_regprocedure('private.cleanup_rooms(integer, uuid[])') is null and not exists (select 1 from cron.job where jobname = 'histoguessr-room-cleanup');` → `true`.

Başka bir hata ya da `FAIL` satırı görülürse push yapılmaz.

Gönderme (`<DEV_REF>` = dev projesinin kimliği):
1. `supabase db push --remote=<DEV_REF> --dry-run` → listede YALNIZ yukarıdaki 4 A13.3 dosyası olmalı. **Başka bir dosya çıkarsa DUR, push yapma**, listeyi bana ilet.
2. `supabase db push --remote=<DEV_REF>`
3. `a13_3_schema_check.sql` → ilk satır `00 SUMMARY … 0 problem(s) in 162 checks`.
4. `a13_3_room_links_tests.sql` → 102 passed; `a13_3_cron_tests.sql` → 11 passed.
5. Regresyon: `a13_2_room_game_tests` 218 passed; `a13_1_room_lobby_tests` 290 passed, 1 failed (T13.05); `a7_2` 54 passed; `a7_3` 94 passed, 2 failed (aşağıda); `a11_1` 114 passed.
6. API betiği (seed ile, "A3.4 API hile denemesi"): yeni `l)` bölümü iki misafirle bir oda oyununu baştan sona oynar (130 kontrol, betiğe ~1 dk ekler). Seed temizliğinden ÖNCE betiğin yazdığı `delete from private.rooms …` satırını çalıştır, yoksa temizlik oda turları yüzünden durur.
7. 10 dakika sonra `docs/ops/a13_3_room_cleanup.md` 4: son çalışmalar `succeeded`.

Yarış testi (yalnız yerel, boş veritabanı): `python supabase\tests\a13_3_room_race.py --port <port> --db <veritabanı>` → `A13.3 room link races: 96 passed, 0 failed`.

BİLEREK kırılan eski satırlar (dosyalara dokunulmadı):
- `a7_3_profile_tests` T2.12 ve T6.09: yanıtta yeni `is_room` alanı.
- `a10_6b_cron_tests` T1.08 ve `a10_6b_schema_check` "no other histoguessr-% job": artık iki iş var.
- `a13_1_schema_check` "27 room helpers" ve `a13_2_schema_check` "48 room helpers": şimdi 52.
- RPC sayısı 40 kaldığı için A13.2 listesindeki sayı satırları değişmedi. Bunların dışında kırılan satır HATADIR.

Notlar:
- Testler başta tüm oda satırlarını işlem İÇİNDE siler, sondaki hata geri getirir. O sürede dev'de açık odaların istekleri bekler.
- Dev'de bitmiş ama silinmemiş oda oyunları varsa kopyaları ilk temizlik turunda yazılır.
- Yerelde (PostgreSQL 18, taklit `auth`, taklit `pg_cron`) denendi. pg_cron'suz kurulumda ilk üç migration uygulandı, yalnız cron dosyası durdu, `cleanup_rooms()` çalıştı. Gerçek pg_cron'un tetiklemesi ve API betiğinin gerçek HTTP üzerinden `l)` bölümü denenmedi; bölüm yerelde veritabanına bağlı sahte bir HTTP katmanıyla 130/130 geçti, bilerek sızdıran bir sürümde 11 satır kırıldı.
- Değişen 9 eski fonksiyonda yalnız A13.3 satırları eklendi (diff ile bakıldı): `room_start_game`, `room_step`, `room_close`, `get_profile_overview`, `export_my_data`, `guest_last_activity`, `delete_account_cascade`, `cleanup_guest_accounts_run`, `image_in_use`.
- 47 bozuk varyant denendi (depoda değil), hepsi yakalandı (T = bağlantı testi, C = cron testi, H = yarış, Ş = şema kontrolü):
  - Kopya: `copied_at` yazılmıyor T1.16 · `copied_at`'e bakılmıyor T1.16 · 5. turu kapatan ayrılan kopya alıyor T3.06 · her ayrılan alıyor T3.02 · tahminsiz alıyor T3.02 · kopya hatası odayı durduruyor T2 (betik yarıda kalır) · ayar başlangıçta saklanmıyor T2.04 · ayar odadan okunuyor T2.10 · bitişte kopya yok T1.03 · herkes ayrılınca kopya yok T3.08 · yarım oyun da bitiyor T3.09 · mesafesiz tahmin aynen T3.12 · tarih taze T1.04 · dönem filtresi yok T1.08 · `is_room` yok T1.03 · başarısız kopya yeniden denenmiyor T2.09
  - Yanıtlar: profilde `is_room` yok T1.08 · dışa aktarmada yok T1.02 T1.14 · `is_room` her oyunda olabiliyor T9.01 Ş
  - Hesap silme: tür koşulu geç T5.02 · odadan çıkmıyor T5.04 · oda ilerletilmiyor T5.11 · oda kilidi yok H1.5
  - Etkinlik: oda sayılmıyor T6.01 · silinen odadan iz kalmıyor T6.04 · dönen misafir siliniyor H8.2
  - Görsel: açık odada serbest T7.02 · hep kilitli T7.05
  - Temizlik: süren oda ilerletiliyor T8.04 · erken siliyor T8.07 Ş · geç siliyor T8.08 Ş · bozuk oda hemen siliniyor T8.14 · hiç silinmiyor T8.16 · bozuk oda turu durduruyor T8 (betik yarıda kalır) · her turda audit T8.10 · aynı hata her turda T8.15 · kaybolan kopya sayılmıyor T8.12 · etkin sayaçlar siliniyor T8.18 · kapsam yok sayılıyor T8.11 · parti sınırı yok T8.11 · kilitli odayı bekliyor H5.1 H7.1 · oyuncuyu bekliyor H6.1 · kilitsiz kopya H7.1
  - Yetki ve cron: oyuncu çağırabiliyor Ş · iş kapalı C T1.01 Ş · başka işin geçmişi siliniyor C T3.03

## A13.4 gerçek oda yanıtları (yalnız yerel)

Yeni migration yok; dev'de çalıştırılacak bir şey yok. `a13_4_room_samples.py` yerel, boş bir veritabanında (tüm migration'lar uygulanmış) 2 ve 10 kişilik oda oynatır ve 12 oda RPC'sinin ham yanıtlarını `app/test/fixtures/room/` klasörüne yazar (36 dosya, ~10 sn). Dart testleri modelleri ve sahte sunucuyu bunlarla denetler; dosyalar elle düzenlenmez.

- Üret: `python supabase\tests\a13_4_room_samples.py --port <port> --db <veritabanı>`
- Karşılaştır (dosya yazmaz): sonuna `--check` → `36 compared, 0 differ`. Alan adı ya da tip değiştiyse `FAIL <dosya>` yazar; o zaman önce Dart modelleri gözden geçirilir, sonra örnekler yeniden üretilir.
- Kimlik, kod, ad ve zamanlar her üretimde değişir; bu yüzden gereksiz yere yeniden üretme.
- Betik yalnız bu bilgisayara bağlanır ve kendi satırlarını siler. `room_unavailable` hatası üretilemez (20 oda kodunun art arda dolu çıkması gerekir).

## A13.7 kuru deneme ve test sırası (oda: canlı zil, 1. aşama)

Yalnız dev projesi. Ön koşul: A13.3 gönderilmiş. Yeni migration'lar:
- `20270102100000_a13_7_room_bell.sql`
- `20270102100100_a13_7_security_assert.sql`

Mevcut site etkilenmez: eski RPC'lerin imzası ve yanıtı aynıdır, zil kapalı başlar. Panel ayarı, açma/kapama ve sorun giderme: `docs/ops/a13_7_realtime.md`.

Kuru deneme (push öncesi, SQL Editor):
1. Yeni pencereye sırasıyla: `begin;` satırı, iki migration'ın içeriği (ad sırasıyla), `a13_7_room_bell_tests.sql` içeriği (kendi ilk `begin;` ve son `rollback;` satırları ÇIKARILARAK). Tek seferde çalıştır.
2. Beklenen: Messages'da `A13.7 security assertion passed.`, sonra hata olarak `A13.7 room bell tests: 87 passed, 0 failed, 3 skipped. (Intentional error: everything is rolled back.)`. Atlanan 3 kontrol (T6) `realtime.send`'i bozar; gerçek Supabase'de yapılmaz, yerelde geçti.
3. Rollback kontrolü (ayrı çalıştırma): `select to_regclass('private.room_bell_config') is null and not exists (select 1 from pg_policies where policyname = 'room_bell_listen');` → `true`.

Olası duruşlar (hiçbirinde bir şey değişmez; çıktıyı bana ilet):
- `A13.7 needs a channel first: today's partition of realtime.messages does not exist yet…`: Supabase o günün bölümünü ilk bağlanan istemciyle açar. Panel → Realtime → Inspector'da herhangi bir kanala katıl, birkaç saniye sonra yeniden çalıştır.
- `A13.7: postgres can not send…` ya da `must be owner of table messages`: bu projede `postgres` rolünün yetkisi beklenenden az. Push YAPILMAZ.
- `unexpected policy … on realtime.messages`: tabloda bizim olmayan bir politika var. Push YAPILMAZ.

Gönderme (`<DEV_REF>` = dev projesinin kimliği):
1. `supabase db push --remote=<DEV_REF> --dry-run` → listede YALNIZ yukarıdaki 2 dosya olmalı. **Başka bir dosya çıkarsa DUR, push yapma**, listeyi bana ilet.
2. `supabase db push --remote=<DEV_REF>`
3. `a13_7_schema_check.sql` → ilk satır `00 SUMMARY … 0 problem(s) in 178 checks`; `14 info` → `the bell is OFF`.
4. `a13_7_room_bell_tests.sql` → 87 passed, 0 failed, 3 skipped.
5. Regresyon: `a13_1_room_lobby_tests` 290 passed, 1 failed; `a13_2_room_game_tests` 216 passed, 2 failed; `a13_3_room_links_tests` 101 passed, 1 failed; `a13_3_cron_tests` 11 passed; `a7_3_profile_tests` 94 passed, 2 failed (kırılanlar aşağıda).

Gerçek kanal denemesi (yalnız dev; canlıda çalışmayı reddeder):
1. Panelde "Allow public access to channels" kapalı, zil açık (`update private.room_bell_config set enabled = true;`), CAPTCHA kapalı, anonim giriş açık.
2. `python supabase\tests\api\a13_7_channel_check.py` (~35 sn; adresi ve publishable anahtarı `app/config/dev.local.json`'dan okur, anahtar yazdırmaz) → `30 passed, 0 failed`.
3. Bitince CAPTCHA'yı eski hâline getir. Betik 4 misafir bırakır; kimlikleri sondaki satırdadır, misafir temizliği siler.
4. Mevcut uygulamayla (değişmemiş) bir oda oyunu: bugünkü gibi bitmeli.

Yarış testi (yalnız yerel, boş veritabanı, taklit `realtime`): `python supabase\tests\a13_7_room_bell_race.py --port <port> --db <veritabanı>` → `A13.7 room bell races: 35 passed, 0 failed`.

BİLEREK kırılan eski satırlar (dosyalara dokunulmadı; güncel durumu `a13_7_schema_check.sql` denetler):
- Fonksiyon sayısı 40 → 41: `a13_1_room_lobby_tests` T13.05, `a13_2_room_game_tests` T3.21 ve T11.05, `a13_3_room_links_tests` T9.05 ve bütün eski şema kontrollerinin "exactly N public functions" satırları. Daha eski testlerin zaten kırık olan sayı satırları artık 41 yazar.
- Oda yardımcısı sayısı 52 → 55: `a13_1`, `a13_2`, `a13_3_schema_check` "room helpers".
- `authenticated` bir private fonksiyonu (`room_can_listen`) çalıştırabilir: aynı üç dosyada "every private function … EXECUTE only for the owner", `a10_6b_schema_check` "no EXECUTE grant on any private function except the owner", A10.6b öncesi dosyalarda aynı anlamdaki satırlar.
- Bunların dışında kırılan satır HATADIR.

Notlar:
- Yerelde (PostgreSQL 18, taklit `auth`, `pg_cron` ve `realtime`; `postgres` süper kullanıcı DEĞİL) denendi: kuru deneme ve sonrası 90 passed (T6 dahil), yarışlar 35, şema 0 sorun/178. A13.1–A13.3 testleri ve yarışları zil açıkken de koşuldu: yalnız yukarıdaki sayı satırları kırık, yarışlar 27, 82, 96.
- Taklit `realtime`, kaynak kodundaki tablo, yetki ve fonksiyonlardan kuruldu: `supabase_realtime_admin`'e ait bölümlü `messages` (RLS açık), `topic()`, hatasını WARNING'e çeviren `send()`. Testler T6'yı yalnız şemanın açıklaması `A13.7 local stand-in` ise çalıştırır.
- Kanal betiği yerelde veritabanına bağlı sahte bir HTTP + WebSocket sunucusuyla 30/30 geçti. Bilerek bozulan dört sunucu yakalandı: herkes girebiliyor (8 satır), herkese açık kanal açık (2), ziller herkese gidiyor (2), istemci gönderebiliyor (2).
- Yerelde KANITLANAMAYAN: gerçek projede `postgres`'in yetkileri, Realtime'ın politikayı kanala girişte uygulaması, mesajın dış biçimi, commit sonrası gecikme.
- Değişen tek eski fonksiyon `private.room_remove_player`; tek fark `channel_key` satırı.
- 33 bozuk varyant denendi (depoda değil), hepsi yakalandı (T = zil testi, A = assert, Ş = şema kontrolü):
  - Kanal ve sürüm: zil yeni anahtara A Ş T4.02 · eski sürümle A Ş T3.14 · işaret yok A T3.14 · işaret gönderimden sonra A T6.01 · anahtar koşulda yok A · commit'i beklemiyor A Ş T3.01 · her güncellemede çalıyor A (sonsuz döngü, test bitmez) · ayrılma turu kapatmıyor T4.09
  - Mesaj: oda kodu ekli A Ş T7.01 · herkese açık kanal A Ş T7.01
  - Hata: yutulmuyor A (test yarıda kalır) · `lock_timeout` yok A
  - Dinleme: ayrılan A T5.07 · kapalı oda A T2.14 · yabancı A T5.01 · `anon` A Ş T5.01 · presence A Ş T5.04 · ad biçimine bakılmıyor A · politikanın yetkisi yok A Ş T1.06 · `anon` fonksiyonu çalıştırıyor A Ş
  - Gönderme politikası var A Ş T5.12
  - Anahtar: ayrılınca değişmiyor A Ş T4.01 · adı yabancıya veriyor A T2.13 · ayrılana ve kapalı odada veriyor A T2.13 T2.14 · `bell` her durumda T2.09 · `p_bell` yok sayılıyor T2.04 · `p_bell` varsayılanlı A T2.02 · `anon` RPC'yi çağırıyor A Ş
  - Ayar: kapalıyken çalıyor A T1.01 · dinleniyor A T1.04 · kanal adı veriliyor A T1.03 · açık başlıyor A · tablosunda RLS yok A Ş

## A10.6b kuru deneme ve test sırası (temizlik zamanlaması, pg_cron)

Ön koşullar: A8.5 dev'e gönderilmiş olmalı (assert 28 RPC bekler). pg_cron uzantısı panelden açık olmalı (Integrations → Cron ya da Database → Extensions → pg_cron). Migration uzantıyı kendisi AÇMAZ, uzantı yoksa `A10.6b needs the pg_cron extension. Enable it in the Supabase dashboard …` hatasıyla durur. Yeni migration'lar: `20261221100000_a10_6b_guest_cleanup_cron.sql`, `20261221100100_a10_6b_security_assert.sql`.

Kuru deneme (push öncesi, SQL Editor):
1. Yeni bir sorgu penceresine sırasıyla yapıştır: `begin;` satırı, `20261221100000_a10_6b_guest_cleanup_cron.sql`, `20261221100100_a10_6b_security_assert.sql`, `a10_6b_cron_tests.sql` (kendi ilk `begin;` ve son `rollback;` satırları ÇIKARILARAK). Tek seferde çalıştır.
2. Beklenen: hata olarak `A10.6b cron tests: N passed, 0 failed, 0 skipped. (Intentional error: everything is rolled back.)`; Messages'da önce `A10.6b security assertion passed.`. Başka bir hata (ör. `A10.6b needs the pg_cron extension…`, `A10.6b needs cron.timezone = GMT/UTC…`, `A10.6b security assertion failed: …`) ya da `FAIL` satırı görülürse push yapılmaz, çıktı bana iletilir.
3. Rollback kontrolü (ayrı çalıştırma): test dosyası `cron.schedule`/`cron.alter_job`/`cron.unschedule`'ı işlem içinde çağırır ve rollback ile geri alır. Kuru denemeden sonra (push öncesi) şu sorgu **0** dönmeli:
   ```sql
   select count(*) from cron.job where jobname like 'histoguessr-%';
   ```

Push sonrası: kullanıcı `supabase db push --remote` → `a10_6b_schema_check.sql` (`00 SUMMARY … 0 problem(s)`; `09 info` son çalışmaları gösterir, ilk gün "no run yet") → `a10_6b_cron_tests.sql` (test gerçek işi değiştirmez; T6.01 bunu denetler). Ertesi gün: `docs/ops/a10_6_guest_cleanup.md` adım 6 (`cron.job_run_details` + `guest_cleanup.run` audit satırı).

Notlar:
- Test gerçek hesaplara DOKUNMAZ: işin komutu çalıştırılmaz, yalnızca dry run biçimi (`cleanup_guest_accounts(true, 500)`) işin rolüyle (postgres) çalıştırılır.
- "pg_cron yok" yolu Supabase'te test edilemez, çünkü uzantı test içinde kaldırılamaz (postgres sahibi değil, kaldırmak işleri de siler). Bu yol yerelde gösterildi (aşağıda).
- `cron.job` satırı RLS ile yalnızca kendi kullanıcısına görünür. Migration'daki "aynı ad başka rolde" denetimi bu yüzden yalnızca BYPASSRLS'li rolde etkilidir. Asıl güvence, assert'in "tam 1 iş, postgres" denetimidir.
- Yerelde (PostgreSQL 18, taklit `auth`): gerçek pg_cron YOK. Önce uzantısız denendi: migration beklenen hatayla durdu, `cron` şeması oluşmadı. Sonra yalnızca SQL'den oluşan taklit bir `pg_cron` ile denendi (`cron.job` + `(jobname, username)` unique + upsert'li `schedule`, `unschedule`, `alter_job`, boş `job_run_details`; pg_cron kaynak koduyla aynı ON CONFLICT davranışı): assert geçti, `27 passed, 0 failed`, şema kontrolü `0 problem(s) in 49 checks`. Migration ikinci kez uygulandı, yine tek iş (aynı jobid) kaldı. Kuru deneme sonrasında iş sayısı 0 oldu. Saat dilimi kuralı: `Europe/Istanbul` durdurur, boş değer ve `UTC` geçer. Aynı ad başka rolde olunca migration durdu. Assert'in yakaladığı on bozuk varyant: zamanlama, dry run komutu, parti 1000, kapalı iş, başka kullanıcı, fazladan `histoguessr-x` işi, private fonksiyona grant, private şema yetkisi, 29. RPC, saat dilimi. Test de bozuk komutu yakaladı (T1.04). Regresyonlar: `a10_6` 86 (+ şema 77), `a8_5` 89 (+ şema 42). Gerçek pg_cron'un zamanında tetiklenmesi ve `job_run_details` kaydı yerelde denenmedi; dev'de ilk gece kontrol edilmeli.

## A8.3b yükleme fonksiyonu (Edge Function)

Yeni migration yok. Kurulum, dağıtım, uçtan uca deneme, takılan rezervasyonların temizliği ve öksüz R2 dosyaları: `docs/ops/a8_3_upload_setup.md`.
- Fonksiyon testleri (ağsız, isteğe bağlı; Deno kurulu değil – K9): `deno test supabase/functions/admin-upload/` (`webp_test.ts`, `handler_test.ts`). Aynı WebP vektörleri (`supabase/functions/_shared/testdata/webp_vectors.json`, üretici `make_webp_vectors.py`) Dart'ta `app/test/core/upload/webp_inspector_test.dart` ile zorunlu olarak çalışır.
- Gerçek fonksiyon `admin_reserve_upload` ve `admin_complete_upload`'ı çağıranın JWT'siyle çağırır; bu RPC'lerin SQL testleri A8.3'te (`a8_3_authoring_tests.sql` T2).

## A3.3 isteğe bağlı elle eşzamanlılık denemesi (günün seti)

Günün seti yokken iki kullanıcının aynı anda başlatması tek set üretmelidir. İki SQL Editor sekmesinde (bugün için set olmamalı; farklı iki kullanıcı uuid'si):

```sql
-- Sekme 1 (önce):
begin;
select set_config('request.jwt.claims', '{"sub":"<kullanıcı-1-uuid>","role":"authenticated"}', true);
set local role authenticated;
select public.start_daily_game();
reset role;
select pg_sleep(15);
commit;
-- Sekme 2 (sekme 1 beklerken, aynı üç satır kullanıcı-2 ile): ~15 sn bekler, sonra
-- sekme 1'in setini görür ('existing' false, kendi oyunu); sonuçta yalnızca 1 set ve 5 görsel olur:
-- select count(*) from daily_challenges where challenge_date = private.daily_date_at(now());
```

(Yerelde aynı deneme PostgreSQL 18 ile yapıldı: 1 set, 5 görsel, 2 oyun.)

## A3.2 isteğe bağlı elle kilit denemesi

Tek oturumluk test betiği iki eşzamanlı tahmini gerçekten yarıştıramaz (ikinci tahminin reddi ve `guesses` birincil anahtarı betikte test edilir; `FOR UPDATE`'in varlığını security assert doğrular). Gerçek kilidi görmek için, uygulamada (A5) açık bir turu olan bir kullanıcıyla iki SQL Editor sekmesinde:

```sql
-- Sekme 1 (önce çalıştırın):
begin;
select set_config('request.jwt.claims', '{"sub":"<kullanıcı-uuid>","role":"authenticated"}', true);
set local role authenticated;
select public.submit_guess('<tur-uuid>', 1900, 41, 29);
select pg_sleep(15);
rollback;
-- Sekme 2 (sekme 1 beklerken aynı üç satır, pg_sleep olmadan): ~15 sn bekler,
-- sekme 1 geri alınınca tahmini kendisi kaydeder. Sekme 1 commit etseydi
-- sekme 2 '55000 round_already_guessed' alırdı.
```

## Önemli notlar

- **`a2_1_schema_check.sql` A2.2'den sonra beklenen şekilde hata verir**: policy sayısının 0 olmasını ve istemciye hiç yetki verilmemiş olmasını bekler. A2.2'den sonra bunun yerine `a2_2_schema_check.sql` kullanılır. Eski betik değiştirilmez.
- **`a3_2_schema_check.sql` A3.3'ten sonra beklenen şekilde 2 satırda `ok = false` verir** (bölüm 08: `start_daily_game`, `get_daily_status` authenticated tarafından çalıştırılabilir). A3.3'ten sonra bunun yerine `a3_3_schema_check.sql` kullanılır. Eski betik değiştirilmez.
- **`a2_2_schema_check.sql` A3.2'den sonra beklenen şekilde 5 satırda `ok = false` verir** (bölüm 08: `count_free_game_images`, `create_free_game`, `start_round`, `reveal_hint`, `submit_guess` authenticated tarafından çalıştırılabilir). A3.2'den sonra bunun yerine `a3_2_schema_check.sql` kullanılır. Eski betik değiştirilmez.
- `a3_2_game_rpc_tests.sql` kendi dönem/bölge kayıtlarını (`a32_*`) oluşturur; böylece görsel havuzları dev veritabanında başka görseller olsa da tam bilinir. Filtresiz sayımlar (S1.16–S1.18) bağımsız bir sorguyla karşılaştırılır.
- Şema kontrolleri yalnızca SELECT içerir; sonuç tek tablodur (SQL Editor yalnızca son sonucu gösterir). `ok = false` olan satırlar sorundur.
- Test betikleri (`*_tests.sql`) tek bir işlem içinde test verisi oluşturur ve **her zaman bilinçli bir hatayla biter**; böylece her şey geri alınır. Hata mesajı rapordur: `FAIL` satırı varsa bir kural eksik ya da yanlıştır.
- `a2_2_rls_tests.sql` raporu `UYARI: gerçek kayıt yolu test edilemedi` ile başlıyorsa, SQL Editor rolü `supabase_auth_admin` rolüne geçemedi demektir. Bu test SKIP sayılır, PASS sayılmaz. Kayıt yolu o durumda `api/a3_4_api_cheat_check.py` (bölüm a: gerçek anonim kayıt sonrası profil satırı) ile doğrulanır; uygulamadan elle denemeye gerek yoktur.
- Deferred (commit anında çalışan) kurallar testlerde `SET CONSTRAINTS ALL IMMEDIATE` ile hemen tetiklenir. A2.1 kısıt testleri bu komutu kullanmadığı ve hiç commit etmediği için A2.2 kurallarından etkilenmez.
