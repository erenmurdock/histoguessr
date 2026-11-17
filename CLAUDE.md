# HistoGuessr – Proje Kuralları (Claude Code için)

Bu dosyayı her oturumun başında oku. Buradaki kurallar, kullanıcının o anki promptuyla çelişmediği sürece her zaman geçerlidir.

## Proje

HistoGuessr yalnızca web sitesi olarak çalışan bir tahmin oyunudur. Oyuncu tarihi bir görsel görür (gerçek arşiv fotoğrafı ya da AI canlandırması), görselin yılını ve haritaya iğne bırakarak konumunu tahmin eder. Puanı sunucudaki bir algoritma hesaplar.

İlk sürümün kapsamı: giriş ve profil, Günlük Meydan Okuma, Serbest Oyun (dönem, bölge, görsel türü, süre filtreleri), yönetici paneli.
İlk sürümde OLMAYACAKLAR: Anakronizm Avcısı modu, abonelik ve ödeme, Düello, Sınıf Modu.

## Kesinleşmiş kararlar

- Arayüz: Flutter Web (`app/` klasörü). Flutter 3.47.9 stable.
- Backend: Supabase (Postgres, Auth, Edge Functions). Geliştirme projesi: `histoguessr-dev` (Frankfurt). Canlı proje yayına yakın açılacak.
- Oyun mantığı Postgres içinde çalışır (Edge Function değil): `private` şemasında saf yardımcı fonksiyonlar + istemcinin çağırdığı SECURITY DEFINER RPC'ler (A3.2'den itibaren). Edge Function yalnızca dış servis gereken yerde kullanılır. Görsel yükleme şimdilik yerel Python betiğidir (A4.1); admin paneli (A8) düzenleme/onay için gelecek.
- Görsel depolama: Cloudflare R2.
- Harita: MapLibre (`maplibre_gl`); varsayılan kaynak OpenFreeMap "Liberty" (herkese açık sunucu), yedek Protomaps PMTiles (R2'de barındırılır, `MAP_SOURCE=pmtiles`). Ayrıntı: "Harita" bölümü.
- Yayınlama: Cloudflare Pages.
- Yerel Supabase/Docker kullanılmıyor; geliştirme buluttaki dev projesine karşı yapılır.
- Site ileride ticari olacak (abonelik). Seçilen tüm servis ve paketlerin lisansı ticari kullanıma uygun olmalı.

## Klasör yapısı

- `app/` – Flutter web uygulaması
- `supabase/` – migration dosyaları ve Edge Functions
- `landing/` – statik tanıtım sayfası (HTML)
- `content/` – görsel listesi, lisans kayıtları, yükleme betiği
  - `content/tools/` – yardımcı betikler (ör. `make_test_images.py`); `content/_local/` git'e girmez
  - `content/tools/upload/` – görsel yükleme betiği (A4.1): `histo_upload.py`, testler, `requirements.txt`, `images.template.csv`, README. Python bağımlılıkları proje kökündeki `.venv` içinde (git dışı)
- `supabase/dev_seed/` – YALNIZCA dev projesi için geliştirme verisi (migration değildir, canlıda çalıştırılmaz): `a3_4_dev_seed.sql` (12 sentetik görsel) ve `a3_4_dev_seed_cleanup.sql`
- `supabase/tests/api/` – gerçek HTTP API üzerinden hile denemesi (`a3_4_api_cheat_check.py`, yalnızca Python stdlib; publishable anahtar ortam değişkeniyle, service_role asla)
- `docs/security/` – hile kontrol listesi (`anti-cheat-checklist.md`)
- `app/config/` – `dev.example.json` (boş şablon); `dev.local.json` git dışı (A5.3a)

## Mimari ve güvenlik kuralları

1. Puan YALNIZCA sunucuda hesaplanır. Doğru cevap (yıl aralığı, koordinat) tahmin gönderilmeden istemciye hiçbir yanıtta gitmez.
2. Doğru cevaplar ayrı bir tabloda tutulur; istemcinin bu tabloya hiçbir erişimi yoktur.
3. Her tabloda RLS açıktır. Yeni bir tablo için RLS kuralı yazılmadan iş bitmiş sayılmaz.
4. Görsel dosyalarının adında ve EXIF verisinde tarih ya da konum bilgisi bulunmaz.
5. Her tura yalnızca bir tahmin kabul edilir; tur süresi sunucuda kontrol edilir.
6. public şemasına eklenen her yeni tablo ve fonksiyon için yetkiler (service_role dahil) migration'da açıkça verilir.

## Görsel deposu (R2)

- Dev bucket: `histoguessr-dev-images` (EEUR, Standard), herkese açık okuma; dev adresi `https://pub-16f7d0829b544d59a6f5720eb9faf6ae.r2.dev` (r2.dev YALNIZCA dev; canlıda kendi alan adı bağlanır). Canlı bucket ayrı olacak (A10). İmzalı link yok.
- Adresleme: `<R2_PUBLIC_BASE_URL>/<varyant>/<storage_key>`; varyantlar `full/` (uzun kenar en çok 1600 px, WebP) ve `thumb/` (480 px, aynı oran, WebP). Aynı anahtar ve aynı uzantı, yalnızca önek değişir. `images.width/height` tam boy boyutlardır.
- `storage_key` = 32 küçük harf hex + `.webp|jpg|jpeg|png|avif` (DB: `images_storage_key_format`). Nesne adından ya da metadata'sından yer/tarih/başlık çıkarılamaz; adlar rastgele ve opaktır.
- Yüklemede EXIF/GPS dahil tüm metadata silinir (yeniden kodlama). Yükleme hattı: `content/tools/upload/` betiği (A4.1, aşağıdaki "İçerik hattı").
- CORS: tüm origin'lere yalnızca GET/HEAD; PUT yok.
- Flutter: `lib/core/storage/ImageUrlBuilder` adresi üretir ve anahtarı DB kuralıyla doğrular. Taban adres koda gömülmez: `--dart-define=R2_PUBLIC_BASE_URL=...` (gizli değil). Dev kontrol sayfası: `--dart-define=DEV_PAGE=storage` (lib/dev/storage).
- Test görselleri: `python content/tools/make_test_images.py` → `content/_local/r2-test/` (elle yüklenir).

## İçerik hattı (A4.1)

`content/tools/upload/histo_upload.py` (kullanım: README). Girdi `content/_local/inbox/` (görseller + `images.csv`, şablon `images.template.csv`), işlenen orijinaller `originals/`, kayıt ve SQL `out/` (hepsi git dışı).
- CSV doğrulaması DB kısıtlarıyla aynı (yıl, enlem/boylam, yarıçap > 0 ve ≤ 5000, dönem/bölge, TR → `turkey`, real/ai zorunlu alanları, 3 ipucu, AI için 3 kontrol bayrağı). Lisans beyaz listesi: Public Domain, CC0, CC BY *, CC BY-SA *; NC/ND ve tanınmayan lisans red.
- Görsel: EXIF yönü uygulanır; sRGB olmayan ICC profili sRGB'ye dönüştürülür, sonra tüm metadata (EXIF/GPS/ICC/XMP) atılır ve çıktıda doğrulanır; gri tonlama RGB'ye çevrilir. Uzun kenar < 1000 px red, 1000–1600 uyarı, büyütme yok. full ≤ 1600 px, thumb ≤ 480 px, WebP.
- `storage_key` = rastgele 32 hex + `.webp`. R2 kimlik bilgileri yalnızca ortam değişkenlerinden (`R2_ACCOUNT_ID`, `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY`, `R2_BUCKET`), asla yazdırılmaz/saklanmaz. Yükleme `Content-Type: image/webp` + uzun önbellek başlığı.
- Çıktı SQL'i (tek `begin/commit`, durum `published`) GİZLİ cevapları içerir; betik veritabanına bağlanmaz, SQL'i kullanıcı SQL Editor'de çalıştırır. Manifest (SHA-256) aynı görselin ikinci kez yüklenmesini önler.
- Testler (ağsız): `cd content/tools/upload; ..\..\..\.venv\Scripts\python -m unittest -v`.

## Veri modeli

Migration'lar: `supabase/migrations/`. Kontrol betikleri: `supabase/tests/`. Tüm tablolar `public` şemasında.

- `profiles` – auth kullanıcısı başına görünen ad ve dil tercihi (kullanıcı silinince silinir).
- `user_roles` – yönetici gibi yetkiler; profiles'tan ayrı, kullanıcı kendine yetki veremez.
- `eras` – dönem listesi (görsel sınıflandırma ve serbest oyun filtresi); adlar dil dosyalarında.
- `regions` – bölge listesi; Türkiye'deki görseller her zaman `turkey`. `scoring_scale_km` = bölge filtreli serbest oyunda konum puanı ölçeği D (A3.2).
- `images` – oyunda gösterilen görsel: tür, durum, dönem, bölge, ülke, anonim depolama anahtarı, AI kontrol bayrakları.
- `image_answers` – GİZLİ: yıl aralığı, koordinat, kabul yarıçapı, etiketler, kaynak/lisans, AI model/prompt.
- `image_hints` – GİZLİ: görsel başına 1–3 numaralı ipucu kartı (tr/en).
- `daily_challenges` – tarih başına bir Günlük Meydan Okuma.
- `daily_challenge_images` – günün sıralı 5 görseli.
- `games` – bir oyuncunun 5 turluk oyunu (günlük ya da serbest), filtreler, durum ve toplam puan.
- `game_era_filters` – serbest oyunda seçilen dönemler (satır yoksa tüm dönemler).
- `rounds` – oyunun turları; görsel, başlangıç, son tahmin zamanı, sunucunun verdiği ipucu sayısı.
- `guesses` – tur başına tek tahmin ve sunucuda hesaplanan puanlar.
- public.rls_auto_enable() Supabase'in otomatik RLS fonksiyonudur (event trigger); EXECUTE yetkisi foundation migration'da kapatıldı.

### Erişim matrisi (A2.2)

Oyuncular her zaman `authenticated` (misafir = anonim oturum). `anon` hiçbir tabloya erişemez. İstemci hiçbir oyun tablosuna doğrudan yazmaz; yazma işlemini sunucu tarafı veritabanı fonksiyonları (SECURITY DEFINER RPC, A3.2) yapar.

- `profiles` → yalnızca kendi satırını okur; yalnızca `display_name` ve `locale` sütunlarını günceller (misafir display_name koyamaz).
- `user_roles` → yalnızca kendi satırlarını okur.
- `eras`, `regions` → tümünü okur.
- `games`, `game_era_filters`, `rounds`, `guesses` → yalnızca kendi oyunlarına ait satırları okur.
- `images`, `image_answers`, `image_hints`, `daily_challenges`, `daily_challenge_images` → erişim yok (42501).
- `private` şeması: trigger/yardımcı fonksiyonlar (security definer, search_path ''), kimsede USAGE/EXECUTE yok. Profil satırı `auth.users` trigger'ıyla otomatik oluşur.
- Deferred (commit anında) kurallar: yayındaki görselin cevabı ve 1–3 ipucu olmalı; günlükte tam 5 ve yalnızca yayındaki görsel; bugünkü/gelecek günlükteki görsel yayından kaldırılamaz ("bugün" = İstanbul tarihi, A3.3); dönem filtresi yalnızca serbest oyunda.
- RPC'ler (A3.2, A3.3): `public` şemasındaki yalnızca 8 oyun RPC'si (5 oyun akışı + 2 günlük + A5.5 `get_game_summary`, aşağıda) authenticated tarafından çalıştırılabilir; anon, PUBLIC ve service_role'den açıkça kaldırıldı. A3.2 istemciye yeni tablo yetkisi vermedi.

## Oyun akışı RPC'leri (A3.2)

Migration: `20261116200100_a3_2_game_rpcs.sql` (+ `..._a3_2_security_assert.sql`). Hepsi `public`, plpgsql, SECURITY DEFINER, `search_path = ''`, sahibi postgres, `returns jsonb`, STRICT değil. Çağıran her zaman `auth.uid()` (misafir = anonim oturum, o da authenticated). Yardımcılar `private` şemasında (A2.2 kuralları).

| RPC | Girdi | Dönüş |
|---|---|---|
| `count_free_game_images` | `p_era_ids text[]`, `p_region_id text`, `p_kind text` (hepsi varsayılan null) | `{count, enough}` (`enough = count >= 5`); görsel verisi yok |
| `create_free_game` | aynı filtreler + `p_round_time_limit_seconds integer` (null, 30, 60, 120) | `{game_id, mode, status, round_count, round_time_limit_seconds, filters:{era_ids, region_id, kind}, total_score}` |
| `start_round` | `p_game_id uuid` | `{game:{game_id, status, total_score, rounds_played, round_count}, round:{round_id, round_number, started_at, deadline_at, server_now, resumed, hints_revealed, hints_available, hints:[…], image:{storage_key, kind, width, height}}}`; oyun bu çağrıda biterse `round: null` |
| `reveal_hint` | `p_round_id uuid` | `{round_id, hints_revealed, hint:{position, title_tr, title_en, body_tr, body_en}}` |
| `submit_guess` | `p_round_id uuid`, `p_year integer`, `p_lat`, `p_lng double precision` | `{round_id, round_number, timed_out, guess:{year, lat, lng}, score:{year_score, location_score, hint_penalty, round_score, year_error, distance_km, distance_scale_km}, answer:{year_min, year_max, lat, lng, acceptance_radius_km, location_label_tr/en, result_title_tr/en, source_url, author, license, ai_model, ai_generated_on}, game:{…}}` |

Kurallar:
- Filtre: dönemler null/boş = hepsi, aksi halde var olan, aktif, tekrarsız id'ler (sıralı saklanır); bölge null = dünya, aksi halde var olan ve aktif; tür `real|ai`. Doğrulama `private.validate_free_filters`, eşleşen görseller `private.free_filter_images` (yalnızca `published`): sayım, oluşturma ve görsel seçimi aynı tanımı kullanır.
- Oluşturma: eşleşen yayındaki görsel < 5 → `not_enough_images`, oyun oluşmaz. Oyuncunun önceki `in_progress` serbest oyunları `abandoned` olur (profil satırı kilidiyle tek açık serbest oyun).
- Tur: açık tur varsa (süresiz ya da `now() <= deadline_at + 3 sn`) `start_round` aynı turu döndürür (`resumed: true`, açılmış ipuçlarıyla). Süresi dolmuş açık tur önce 0 puanla kapatılır (timed_out). 5 tur bitince oyun `completed`. Görsel: filtreye uyan, bu oyunda kullanılmamış; oyuncunun hiç görmediği görseller önce, sonra rastgele. Aday kalmazsa `not_enough_images`. Günlük mod A3.3'te eklendi (aşağıdaki bölüm); `mode_not_supported` yalnızca bilinmeyen mod için kalır.
- İpucu: sıra sunucuda (1→2→3), konum parametresi yok; yalnızca açılan ipucu döner. Tahminli, süresi dolmuş ya da bitmiş turda açılamaz.
- Tahmin: tur başına bir tahmin (oyun ve tur satırı `FOR UPDATE`, `guesses` PK yedek). Üç alan dolu ve aralıkta olmalı; üçü boş = "süre doldu" bildirimi, yalnızca `deadline_at`'ten sonra kabul. `deadline_at + 3 sn`'den sonra gelen ya da boş tahmin: timed_out, değerler atılır, 0 puan, cevap döner. Puan yalnızca `private.score_round_with_scale` ile, ipucu sayısı `rounds.hints_revealed`'dan, D oyunun bölgesinden. `games.total_score` tahminlerin toplamından yeniden hesaplanır.
- Cevap ve `image_answers` yalnızca `submit_guess` içinde, tahmin satırı yazıldıktan sonra okunur; `ai_prompt` ve `internal_title` hiçbir yanıtta yok.
- Zaman yalnızca sunucu `now()`; hiçbir RPC istemciden zaman, puan, ipucu sayısı ya da D almaz.
- Hatalar: `message` = sabit kod (istemci dil dosyasına eşler), detail/hint boş, id ya da iç değer yok.
  - `42501` `not_authenticated` (EXECUTE yoksa Postgres'in kendi 42501'i)
  - `P0002` `game_not_found`, `round_not_found` (yok ve başkasının aynı yanıt)
  - `22023` `invalid_era`, `invalid_region`, `invalid_kind`, `invalid_time_limit`, `invalid_year`, `invalid_latitude`, `invalid_longitude`, `guess_incomplete`
  - `55000` `game_finished`, `round_already_guessed`, `round_closed`, `no_more_hints`, `not_enough_images`, `mode_not_supported`, `round_unavailable` (oyun sırasında cevap satırı silinmişse), `hints_disabled` (A3.3: günlük oyunda ipucu istenirse)
- Testler: `supabase/tests/a3_2_game_rpc_tests.sql`, şema: `a3_2_schema_check.sql` (bkz. `supabase/tests/README.md`).

## Günlük Meydan Okuma RPC'leri (A3.3)

Migration'lar: `20261117100000_a3_3_daily_helpers.sql` (private yardımcılar + A3.2 fonksiyonlarının `create or replace` ile güncellenmesi), `20261117100100_a3_3_daily_rpcs.sql` (2 public RPC), `20261117100200_a3_3_security_assert.sql`. Günlük oyun, A3.2'nin `start_round` / `submit_guess` akışıyla oynanır; yeni RPC'ler yalnızca oyunu açar ve durumu verir.

| RPC | Girdi | Dönüş |
|---|---|---|
| `start_daily_game` | yok | `{game_id, mode:'daily', status, daily_date, round_count, round_time_limit_seconds (120), total_score, rounds_played, existing}`; bugünkü oyun varsa onu döndürür (`existing: true`; devam eden ya da bitmiş), yoksa oyunu açar (günün seti yoksa onu da oluşturur) |
| `get_daily_status` | yok | `{daily_date, status: not_started\|in_progress\|completed, total_score, round_count, rounds:[{round_number, year_score, location_score, round_score, timed_out}] (yalnızca tahmin edilmiş turlar), next_daily_starts_at, server_now}`; salt okunur, seti oluşturmaz; `game_id`, görsel, cevap, depolama anahtarı YOK |

Kurallar:
- Gün: Europe/Istanbul tarihi, herkes için aynı. Zaman damgasından tarihe çeviren tek yer `private.daily_date_at(timestamptz)`; RPC'ler `now()` ile çağırır. `private.daily_next_start(date)` ertesi günün İstanbul 00:00'ı. Kural 4 (bugünkü/gelecek günlük görseli yayından kalkamaz) da bu tarihi kullanır.
- Herkese aynı 5 görsel, sıra sabit. Set, günün ilk isteğinde (günlük `start_daily_game` ya da serbest `count_free_game_images` / `create_free_game` / serbest `start_round`'un tur seçimi) `private.build_daily_challenge(date)` ile TEK işlemde oluşturulur (tarih başına `pg_advisory_xact_lock` + `daily_challenges` PK; eşzamanlı isteklerde tek set). Seçim: yayındaki görseller; önce hiçbir günlükte kullanılmamışlar, sonra en uzun süredir kullanılmayanlar, rastgele; 5 görsel rastgele sıralanıp 1–5 verilir. Önceden (admin) oluşturulmuş güne dokunulmaz. Yayında toplam < 5 görsel: `start_daily_game` → `55000 not_enough_images`; serbest akışta set oluşamazsa (`try_ensure_daily_challenge`) HATA OLMAZ, serbest oyun yalnızca kendi filtresi < 5 ise `not_enough_images` verir. Böylece serbest oyunda gösterilen görsel sonradan o günün setine giremez.
- Tek deneme: kullanıcı başına gün başına bir günlük oyun (`games_one_daily_per_user_idx` + `start_daily_game` mevcut oyunu döndürür). Günlük oyun hiçbir yerde `abandoned` olmaz; serbest oyun açmak günlüğü etkilemez. Dünden kalan devam eden günlük oyun kendi günündeki setle bitirilebilir (`pick_image` oyunun `daily_date`'ini kullanır).
- Tur süresi 120 sn (oyunun `round_time_limit_seconds`'ı); 3 sn tolerans, zaman aşımı ve boş tahmin kuralları A3.2'deki gibi. Puan ölçeği dünya (D = 1500, `private.world_scoring_scale_km()`); ipucu yok: `reveal_hint` günlük turda `55000 hints_disabled`, `round_view.hints_available` günlükte 0.
- Bugünün günlük görselleri serbest oyunda seçilmez ve `count_free_game_images` sayımına girmez (`private.free_filter_images` içinde, sayım/oluşturma/seçim aynı tanım); dünün ve öncesinin görselleri serbest oyunda çıkabilir.
- Misafir (anonim oturum) günlük oynayabilir. anon ve service_role iki RPC'yi de çağıramaz.
- Testler: `supabase/tests/a3_3_daily_rpc_tests.sql`, şema: `a3_3_schema_check.sql` (bkz. `supabase/tests/README.md`).

## Puanlama (değiştirmeden önce kullanıcıya sor)

- Tur başına en fazla 10.000 puan: 5.000 yıl + 5.000 konum.
- Yıl: hata = tahminin [yearMin, yearMax] aralığına uzaklığı (aralık içindeyse 0). k = max(5, (2026 − aralığın ortası) × 0,05). Puan = round(5000 × e^(−hata / k)).
- Konum: haversine mesafesi (km). Etkili hata = max(0, mesafe − kabul yarıçapı). Puan = round(5000 × e^(−etkili hata / D)). D (puanlama ölçeği, km): bölge seçilmemişse (dünya, Günlük) 1500; Serbest Oyun'da bölge seçilmişse `regions.scoring_scale_km` (A3.2): turkey 125, europe 350, middle_east 260, asia 750, africa 600, americas 1100, oceania 400 (bölgenin en uzak iç mesafesi × ~0,075; beta'da A10.4'te ayarlanacak, değişiklik yeni migration'la). İstemci D gönderemez.
- İpucu başına 500 puan düşülür; toplam puan 0'ın altına inmez.
- Yıllar astronomik numaralandırmayla saklanır (MÖ 1 = 0, MÖ 500 = −499); arayüzde "MÖ 500" olarak gösterilir.

### Uygulama (A3.1)

- Migration: `20261116100000_a3_1_scoring_functions.sql` (+ `..._a3_1_security_assert.sql`). Fonksiyonlar saf (IMMUTABLE), tabloya bakmaz; private şema kuralları geçerli (SECURITY DEFINER, search_path '', EXECUTE yalnızca sahipte; anon/authenticated/service_role çağıramaz). A3.2 RPC'leri bunları çağırır.
- `private.haversine_km(lat1, lng1, lat2, lng2)` → km. Dünya yarıçapı R = 6371.0088 km (IUGG ortalama).
- `private.score_round(year_min, year_max, answer_lat, answer_lng, acceptance_radius_km, guess_year, guess_lat, guess_lng, hints_used)` → `year_score, location_score, hint_penalty, total_score, year_error, distance_km`.
- Orta yıl kesirlidir ((min+max)/2, tam sayı bölmesi değil); 2026 sabittir. D = 1500 fonksiyonda sabit (başka mod gelirse yeni migration).
- Yuvarlama: `round((double)::numeric)` — Postgres float→numeric 15 anlamlı basamak, yarımlar sıfırdan uzağa. `round(double)` kullanılmaz. Ara hesaplar double precision.
- `exp` alt taşmasına karşı: üs 50'yi aşarsa parça puanı doğrudan 0.
- İpucu cezası nominal 500 × ipucu (guesses.round_score ile aynı); toplam = max(0, yıl + konum − ceza).
- Geçersiz girdi → SQLSTATE 22023: her null, enlem ∉ [−90, 90], boylam ∉ [−180, 180] (NaN/∞ dahil), yarıçap < 0 ya da sonsuz (0 geçerli), ipucu ∉ [0, 3], year_min > year_max, yıl ∉ [−9999, 2100]. Zaman aşımındaki boş tahmin bu fonksiyona gönderilmez (A3.2).
- Testler: `supabase/tests/a3_1_scoring_vectors.py` (yalnızca stdlib; bağımsız beklenen değerleri `a3_1_scoring_tests.sql` ve `a3_2_scoring_scale_tests.sql` içindeki üretilmiş bloklara yazar, `--check` ile doğrular) ve `supabase/tests/a3_1_scoring_tests.sql`. Puanlama değişirse önce Python betiği, sonra yeni migration.

### Bölgesel ölçek (A3.2)

- Migration: `20261116200000_a3_2_region_scoring_scale.sql`. `regions.scoring_scale_km` NOT NULL, 10–1500 (`regions_scoring_scale_km_range`), varsayılan yok (yeni bölgeye bilinçli değer verilir); gizli değil (authenticated regions'ı zaten okur).
- Formül artık tek yerde: `private.score_round_with_scale(<A3.1'in 9 argümanı>, p_distance_scale_km)` (D null, ≤ 0, NaN, ∞ → 22023). `private.score_round` (A3.1 imzası) bunu `private.world_scoring_scale_km()` (= 1500) ile çağıran sarmalayıcıdır; sonuçları değişmedi. Üçü de A3.1 private kurallarında (IMMUTABLE, SECURITY DEFINER, search_path '', yalnızca sahip).
- Testler: `a3_2_scoring_scale_tests.sql` (D'li 15 vektör + 33 A3.1 vektörü D = 1500 ile, 768 girdide sarmalayıcı eşitliği, geçersiz D, bölge CHECK'i, yetkiler).

## Harita (A5.2a deneme, A5.2b nihai bileşen)

**Karar: varsayılan harita OpenFreeMap (herkese açık sunucu, hazır "Liberty" stili); kendi Protomaps PMTiles + R2 yolu yedek olarak kodda duruyor.** Amaç: GeoGuessr gibi mahalle düzeyine yakınlaşma ve Google Haritalar'a benzer açık görünüm. Paket: `maplibre_gl` 0.28.0 (tam sürüm sabit). `flutter_map`/`vector_map_tiles_pmtiles` kullanılmıyor.
- Yol seçimi tek ayarla: `--dart-define=MAP_SOURCE=openfreemap` (varsayılan) ya da `=pmtiles` (`lib/core/map/map_config.dart`).
- OpenFreeMap yolu: `--dart-define=MAP_STYLE_URL=https://tiles.openfreemap.org/styles/liberty` (kodda sabit değil; yoksa sayfa anlaşılır hata gösterir). Stil yüklenince `setMapLanguage('tr')` (maplibre_gl belgesindeki yol) yer adı katmanlarını `name:tr` → `name:latin` → `name` sırasına çevirir. Şemada `name:tr` var (OpenMapTiles: place, poi, transportation_name, water_name, waterway, aerodrome_label, mountain_peak).
- Atıf ZORUNLU: "OpenFreeMap © OpenMapTiles Data from OpenStreetMap" (OpenFreeMap kısmını göstermek zorunlu değil ama iyi olur). MapLibre'nin yerleşik atıf denetimi KAPALI (`attributionEnabled: false`, iki kez görünüp üst üste biniyordu); tek atıf `MapLibreGuessMap`'in sol altta her zaman gösterdiği sabit etiket: OpenFreeMap yolunda "OpenFreeMap © OpenMapTiles Data from OpenStreetMap", PMTiles yolunda "© OpenStreetMap contributors · Protomaps". Ticari kullanım serbest (OpenFreeMap SSS). Ek CORS ayarı gerekmez (stil, TileJSON ve tile yanıtlarında `access-control-allow-origin: *`).
- Yedek yol (PMTiles): `content/_local/maps/protomaps-world-z7-20261116.pmtiles` (Protomaps build 20261116, v4.15.2, `--maxzoom=7`, ~190 MB; gzip), araç `content/_local/tools/go-pmtiles/` (1.31.2); ikisi git dışı. Kendi stilimiz `app/assets/map/style.json` (renkler `lib/core/map/map_style.dart` içinde `AppColors`'tan: mapSea, mapLand, mapLandStroke), `pmtiles://` protokolü Dart'ta kaydedilir (`pmtiles_protocol_web.dart`), `web/index.html`'de yalnızca `pmtiles.js` (4.4.0, unpkg) etiketi var. Dosyayı R2'ye kullanıcı yükler; `MAP_PMTILES_URL` ile verilir.
- Web: MapLibre GL JS'yi eklenti kendisi yükler (index.html'e maplibre etiketi KONMAZ).
- Harita üstündeki Flutter denetimleri `pointer_interceptor` 0.10.1+3 ile sarılır (web'de platform view'a sızan tıklamayı çözer; maplibre_gl belgesi bu konuda bir yol önermiyor).

### "Nerede?" kartı (A5.2b)

- Bileşen: `lib/core/widgets/where_card.dart` → `WhereCard` (kontrollü: `selected` + `onChanged`; `regionId`, `result`, `labels` = `WhereLabels` [l10n: `AppLocalizations.whereLabels`], `languageCode`, `mapBuilder`, isteğe bağlı `controller`). Düzen: `AppCard` standart, boşluk 12 (`AppSpacing.s10` yeni: bilgi satırı dikey iç boşluk); başlık "Nerede?" + "5.000 puan", açıklama, 2:1 harita kutusu (r10, `borderStrong`) + sağ üstte dikey +/− (`AppIconButton` small36 overlay, `PointerInterceptor`), altta bilgi satırı (Lucide `mapPin` accent + yer metni, sağda koordinat).
- Harita bir soyutlama arkasında (platform view): `lib/core/map/guess_map.dart` (`GuessMapConfig`, `GuessMapDelegate`, `GuessMapController`, `GuessMapBuilder`). Gerçek: `lib/core/map/maplibre_guess_map.dart` (`MapLibreGuessMap.builder`, yalnızca bu dosya `maplibre_gl` import eder); testlerde `test/helpers/fake_guess_map.dart` (`FakeMapProbe`). Oyun ekranı testlerinde de sahte harita kullanılmalı; gerçek harita golden'a girmez.
- Saf mantık (`lib/core/map/`, Flutter'sız, birim testli): `geo_point.dart` (`GeoPoint`, `MapBounds`, `haversineKm`), `coordinate_format.dart` (`formatCoordinate`: 2 ondalık + yön harfi, tr "41.05° K, 29.01° D", en "41.05° N, 29.01° E"; G/B = S/W, mutlak değer), `map_regions.dart` (`regionBounds`: 7 DB bölge kimliği → sınır kutusu; İLK TAHMİN, beta'da `scoring_scale_km` ile birlikte ayarlanır; `boundsForRegion`), `nearest_place.dart` (`PlaceCandidate`, `pickNearestPlace`; eşikler "civarı" için: mahalle/köy/ilçe ≤ 5 km, şehir ≤ 30 km, eyalet ≤ 300 km, ülke ≤ 1500 km, değilse "En yakın: …"; aday yoksa yalnızca koordinat), `map_overlay.dart` (`buildMapOverlay`, `WhereResult`: iğne / doğru nokta / çizgi / kabul halkası / kamera kutusu), `geo_circle.dart` (halka poligonu).
- En yakın yer ağ servisi olmadan: tıklamada haritadaki yer etiketi katmanlarından (`label_*` Liberty, `places-*` yedek stil) `queryRenderedFeaturesInRect` (96 px kutu). Ad dile göre: `name:<dil>` → `name`.
- Görünüm: Liberty açık stil; `poi_*` katmanları gizlenir (ülke/şehir/ilçe/mahalle/sokak adları kalır); harita dili uygulama diline (`setMapLanguage`).
- Sonuç modu (A5.4): `result` verilince tahmin iğnesi (açık renk, `PinKind.guessResult`: text rengi dolgu, koyu kontur) + doğru konum (accent, halkalı simge, `PinKind.correct`) + düz ekran çizgisi (A5.4 bölümü) + isteğe bağlı kabul yarıçapı halkası (accent; YEŞİL KULLANILMAZ); kamera hepsini sığdırır; tıklama iğneyi değiştirmez (pan/zoom serbest). Oyun sırasındaki iğne (`PinKind.guess`, accent + koyu nokta) değişmedi.
- Erişilebilirlik: harita kutusu Semantics (etiket, değer = yer + koordinat, tıklama eylemi "iğneyi merkeze bırak"), Tab durağı, odak halkası yalnızca klavyede (`InputModality`); odaktayken Enter/Boşluk = iğne harita merkezine, oklar = kaydırma, `+`/`-` = zoom. +/− düğmeleri Tab ile ulaşılır.
- Dev sayfası: `lib/dev/map/map_page.dart` (l10n muaf kendi kontrolleri): bölge seçici (World + 7 kimlik), Guess / Result (Ankara, 100 km) düğmesi, iğneyi temizle, TR/EN. `flutter run -d chrome --dart-define-from-file=config/dev.local.json --dart-define=DEV_PAGE=map` (`MAP_STYLE_URL` dev.local.json'dan gelir)
- Testler: `test/core/map/*` (birim), `test/core/widgets/where_card_test.dart` (sahte haritayla), golden: `test/goldens/where_card_golden_test.dart` (`where_card_empty|pin|result`, sahte harita; güncelleme YALNIZCA `flutter test --update-goldens test/goldens/where_card_golden_test.dart`).

## Supabase bağlantı katmanı (A5.3a)

Ekran yok; oyun ekranları (A5.3b) bunun üstüne kurulur. Paketler (tam sürüm): `supabase_flutter` 2.18.3, `flutter_riverpod` 3.5.0 (kod üretimi yok). `go_router` A5.3b'de.

- Yapılandırma: `lib/core/config/supabase_config.dart` (`SupabaseConfig`). `SUPABASE_URL` ve `SUPABASE_PUBLISHABLE_KEY` yalnızca `--dart-define` ile gelir. Eksik ya da bozuk URL → `SupabaseConfigException`; anahtar `sb_secret_` ile başlıyorsa ya da JWT içinde `role=service_role` varsa → `ForbiddenKeyException` (uygulama BAŞLAMAZ, anahtar değeri mesaja yazılmaz). Gizli anahtar asla istemciye girmez.
- Çalıştırma ayarları: `app/config/dev.local.json` (git'e GİRMEZ, `.gitignore`'da; kullanıcı doldurur; anahtarlar `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`, `R2_PUBLIC_BASE_URL`, `MAP_STYLE_URL`). Repoda yalnızca boş `app/config/dev.example.json` var. Komut (app/ içinde): `flutter run -d chrome --dart-define-from-file=config/dev.local.json --dart-define=DEV_PAGE=api`.
- Kimlik: `lib/core/auth/auth_gateway.dart`. `AuthGateway` soyutlaması (testte sahte), `ensureSession`: oturum yoksa `signInAnonymously`, varsa çağrılmaz; hata `AuthFailure`. `SupabaseAuthGateway` supabase_flutter'ın varsayılan saklamasını kullanır. `SessionInfo.shortId` = kullanıcı kimliğinin ilk 8 karakteri.
- API: `lib/core/api/` `GameApi` (arayüz) + `SupabaseGameApi` (8 RPC, `RpcInvoker` tek giriş noktası; tablo okumaları: A5.3b'deki `getGameMeta` [kendi `games` satırından yalnızca `mode, daily_date, filter_region_id, total_score`, `games_select_own`] ve A6.1'deki `getFilterOptions` [`eras`/`regions` `id`, `*_select_all`]; yazma yok). `submitGuess(year: null, point: null)` = "süre doldu" bildirimi. İstemci zaman/puan/ipucu sayısı/D göndermez.
- Modeller (`api/models/`, değişmez, `JsonReader` ile katı ayrıştırma; eksik/yanlış alan → `ApiParseException(yol)`): `game_models.dart` (filtre, sayım, oyun özeti, günlük), `round_models.dart` (`RoundView`, `RoundStart` [oyun bitince `round: null`], `HintCard`, `RoundImage.urlFor(ImageUrlBuilder, variant)`), `guess_models.dart` (`GuessResult`; cevap `RoundAnswer` YALNIZCA burada; zaman aşımında `guess` null). Yıllar astronomik int, koordinatlar `GeoPoint`. Yanıt şekilleri A3.2/A3.3 migration SQL'inden doğrulandı.
- Hata eşleme (`api/game_error.dart`, `sealed GameError`): PostgREST `message` = sabit kod → tip: not_authenticated (ayrıca Postgres'in kendi 42501'i), game_not_found, round_not_found, invalid_era/region/kind/time_limit/year/latitude/longitude, guess_incomplete, game_finished, game_not_finished, round_already_guessed, round_closed, no_more_hints, hints_disabled, not_enough_images, round_unavailable, mode_not_supported; bilinmeyen → `UnknownGameError(code, sqlState)`. Ağ (SocketException/ClientException/Timeout) → `NetworkError`; sözleşme dışı yanıt → `ParseError`; `AuthException`/`AuthFailure` → `NotAuthenticated`. Kullanıcı metni: `AppLocalizations.messageFor(GameError)` (`lib/l10n/game_error_l10n.dart`, TR/EN, `errorXxx` anahtarları).
- Riverpod (`lib/core/providers.dart`): `supabaseConfigProvider`, `supabaseClientProvider`, `authGatewayProvider`, `sessionProvider` (anonim girişi tetikler), `gameApiProvider`, `imageUrlBuilderProvider`; testlerde `overrideWithValue` ile sahte. `main.dart` `ProviderScope` ile sarılır; `Supabase.initialize` yalnızca `DEV_PAGE=api` yolunda (`lib/dev/api/api_bootstrap.dart`) çağrılır, diğer sayfalar Supabase istemez.
- Dev sayfası: `DEV_PAGE=api` (`lib/dev/api/api_page.dart`, l10n muaf): oturum (kimlik ilk 8 karakter, anonim mi), sayım, serbest oyun, tur, ipucu, örnek tahmin (1900, Ankara), günlük başlat/durum; yanıt okunur biçimde, görsel varsa thumb önizleme, hata olursa tür + kod.
- Testler: `test/core/api/*`, `test/core/config/*`, `test/core/auth/*`, `test/core/providers_test.dart`, `test/dev/api_page_test.dart` (hepsi ağsız).

## Tahmin ekranı (A5.3b)

- Router: `go_router` 18.1.4 (tam sürüm), `lib/app/app_router.dart` (`buildRouter`, `AppRoutes`). `/` → mevcut DEV_PAGE seçici/galeri; `/oyun/:gameId` → `GuessScreen` (`SupabaseGate` ile sarılı). `main.dart`: `usePathUrlStrategy()` (adres çubuğundan `/oyun/<id>` açılır; hash yok) + `MaterialApp.router`. Canlıda Cloudflare Pages'te SPA yönlendirmesi (`/* /index.html 200`) gerekir (A10).
- Supabase açılışı: `lib/app/supabase_init.dart` (`ensureSupabaseInitialized`, tek seferlik, başarısızlıkta yeniden denenir) ve `supabase_gate.dart` (`SupabaseGate`: yapılandırma yok/yasak anahtar → anlaşılır hata sayfası, uygulama o yolda başlamaz). `storage|map|year` dev sayfaları ve galeri Supabase istemez. `ApiBootstrap` aynı ortak başlatmayı kullanır. DEV_PAGE=api sayfasında "Ekranda aç" düğmesi `/oyun/<game_id>` açar.
- Ekran: `lib/features/guess/` → `guess_screen.dart` (düzen), `guess_controller.dart` (`guessControllerProvider(gameId)`, Riverpod `Notifier`), `guess_state.dart` (`GuessPhase`: loading/playing/submitting/result/finished/failed), `guess_providers.dart` (`clockProvider`, `tickSchedulerProvider`, `guessMapBuilderProvider`, `guessImageProviderProvider`: testte sahte), `round_result_fallback.dart` (yalnızca cevapsız kapanmış tur), `result_animation.dart`; tur sonucu A5.4 bölümünde.
- Mod/bölge: ekran yalnızca `gameId` alır; `mode`, `daily_date`, `filter_region_id` `getGameMeta` ile kendi `games` satırından okunur (doğrudan URL ve yenilemede alt başlık/bölge doğru). Satır yoksa `GameNotFound` → hata kartı.
- Açılış: oturum (`sessionProvider`) → meta → `start_round` (açık tur varsa aynı tur, ipuçlarıyla); `round: null` → oyun sonu ekranı (A5.5, aşağıdaki bölüm). Yıl başlangıcı 1900 (dönem filtresi bilgisi API'den gelmediği için dönem ortası uygulanmadı), harita iğnesi boş.
- Süre: kalan = `deadline_at − (istemci saati + (server_now − istemci saati))`; fark HER `start_round` yanıtında (ilk açılış, resume, sonraki tur) yeniden hesaplanır. Sayaç 250 ms'lik tick (`tickSchedulerProvider`), ekranda tam saniye; sonuç/bitti/hata durumlarında durur. Kalan 0 olunca bir kez otomatik gönderim: iğne varsa yıl + iğne, yoksa boş "süre doldu" bildirimi. Süresiz turda sayaç yok.
- Gönderim hataları (süre dolumunda hata ekranı YOK): `guess_incomplete` (boş bildirim sunucu süresinden biraz erken ulaştı) → 1 sn arayla en çok 3 kez tekrar, sonra satır içi hata; `round_already_guessed` / `round_closed` / `game_finished` → tur sunucuda kapanmıştır: `start_round` ile durum okunur, tur "Süre doldu" ara sonucu (0 puan, cevap yok) olur, dönen sonraki tur saklanır ve "Sonraki tur" onu kullanır; ağ hatası (otomatik) → 2 sn sonra tekrar; diğer hatalar satır içi `messageFor` metni. Çift gönderim: `submitting` fazı (RPC'den önce set edilir) + otomatik gönderim yalnızca `playing` fazında; tur başına en fazla bir cevaplanmış gönderim (`_answeredRounds`). Elle gönderimden sonra ticker durur; ticker sızsa bile `_onTick` yalnızca `playing` fazında çalışır. Testler: gerçek `Timer` ile (ekran) ve iptali yok sayan sahte ticker ile (controller), son tur ve ara tur: sonuçtan sonra deadline + grace geçse de ek RPC/hata yok, süre hapı gizli. Son turda `submit_guess` oyunu zaten `completed` yapar (`apply_round_result`), sonraki `start_round` `55000 game_finished` döner: bu yüzden "Oyunu bitir" `start_round` ÇAĞIRMADAN (`game.status == completed`) bitti görünümüne geçer; `nextRound`/süre dolumu yolunda gelen `game_finished` kullanıcıya hata olarak gösterilmez (bitti sayılır).
- İpucu: düğme yalnızca `hints_available > 0` iken görünür (günlükte yok); açılanlar SAĞ sütunda düğme satırının altında (A5.5 sapması, aşağıda); 3'ten sonra düğme devre dışı. Gönder: iğne yokken devre dışı.
- Yeni ortak bileşenler/değişiklikler: `ZoomablePhoto` (fotoğraf yakınlaştırma +/−, tam ekran, iskelet/hata), `HintCardTile`, `SkeletonBox`, `lib/core/format/score_format.dart` (`formatScore`: puanlarda binlik ayırıcı, YILLARA uygulanmaz); `InfoPill.semanticLabel` (boş etiket = yalnızca değer; süre hapı `highlighted`), `AppButton.suffixLabel/leadingIconColor`, `WhereCard.onPlaceChanged` (özet satırı için yer metni); token `AppSizes.guessSidebarWidth` (380), `guessStackBreakpoint` (900). `intl` 0.20.3 ve `flutter_web_plugins` (sdk) doğrudan bağımlılık. ZoomablePhoto dönüşüm kuralı (A5.5 sonrası düzeltme): her ölçek değişiminde (düğme, tekerlek, kıstırma; tam ekran dahil) kaydırma `clampZoomTransform` ile çerçeveye sınırlanır (fotoğraf kenardan içeri çekilemez), ölçek 1'e inince dönüşüm tam birim matris (ortalı); +/− düğmeleri `zoomAround` ile görünür alanın merkezine göre yakınlaştırır. Test: `test/core/widgets/zoomable_photo_test.dart`.
- Düzen: ≥ 900 px iki sütun (sol esnek: fotoğraf 3:2 + fotoğraf ipucu metni; sağ 380: YearSliderCard, WhereCard, İpucu/Gönder satırı, açılan ipuçları listesi), < 900 px tek sütun (ipuçları düğme satırının altında, normal akışta). "Seçimin: …" özet satırı A5.5'te kaldırıldı.
- Üst bar: `leading` bir `Wrap` (dar ekranda alt başlık logonun altına iner, taşma yok); yatay sayfa boşluğu < 600 px'te `pagePaddingMobile`. 360 ve 400 px'te tahmin ve ara sonuç taşmasız (gerçek fontlarla test; varsayılan test fontu Ahem çok geniştir).
- Süre hapı yalnızca `playing`/`submitting` fazında görünür (sonuç ve bitti görünümlerinde gizli). 
- Pencereye sığma (≥ 900 px): sayfa kaydırması gerekmez; ayrıntı ve yoğunluk kademeleri "Yoğunluk kademeleri (A5.4)" bölümünde (`GuessLayout`, eski `_Metrics` kalktı). Fotoğraf 3:2 korunur ve kalan yüksekliğe göre küçülür (sol sütunda üstten hizalı); sağ sütun 380 sabit. Açılan ipuçları sağ sütundadır, fotoğrafı etkilemez (A5.5; bkz. Yoğunluk kademeleri).
- Testler (ağsız): `test/features/guess/guess_controller_test.dart` (sahte `GameApi`/saat/ticker: `test/helpers/fake_game_api.dart`), `guess_screen_test.dart` (sahte harita/görsel), `test/app/app_router_test.dart`, `test/core/api/game_meta_test.dart`, `test/core/widgets/guess_widgets_test.dart`, `test/core/format/score_format_test.dart`; golden: `test/goldens/guess_screen_golden_test.dart` (`guess_screen_desktop|result`, 1440×900; güncelleme YALNIZCA `flutter test --update-goldens test/goldens/guess_screen_golden_test.dart`).
- Çalıştırma (app/ içinde): `flutter run -d chrome --dart-define-from-file=config/dev.local.json --dart-define=DEV_PAGE=api` (oyun oluştur → "Ekranda aç"); doğrudan: `flutter run -d chrome --dart-define-from-file=config/dev.local.json --web-port=5000` sonra `http://localhost:5000/oyun/<game_id>` (DEV_PAGE gerekmez).

## Büyüyen harita paneli (A5.3c)

Tahmin ekranında harita, fotoğrafın üstünde sağ alt köşeye sabitlenmiş bir panel olarak büyür (kullanıcı onaylı tasarım sapması).
- Bileşenler: `lib/core/widgets/where_map_box.dart` (`WhereMapBox`: harita + +/− + klavye + odak halkası + Semantics; verilen alanı doldurur), `expanded_map_panel.dart` (`ExpandedMapPanel`: kabuk, üst kenar düğme grubu büyüt ↖ / küçült ↘ / kapat ✕, Esc kapatır, açılışta odak panele, boyut animasyonu 200 ms [`MediaQuery.disableAnimationsOf` ise yok]), `WhereCard` (yeni: `mapKey`, `mapExpanded`, `onExpand`, `expandFocusNode`; `WhereLabels.expand/expandedPlaceholder` null ise düğme yok), `buildWhereMapConfig` (kart ve panel aynı yapılandırmayı kullanır). "Haritayı büyüt" düğmesi (maximize-2) haritanın SOL ÜST köşesinde ayrı durur (+/− sütununa eklenmedi). `AppIconButton`/`InteractiveSurface` yeni isteğe bağlı `focusNode`; `PhotoFrame.bottomLeft`; `ZoomablePhoto.controlsAtLeft`.
- Tek harita örneği: ekran bir `GlobalKey` + tek `GuessMapController` tutar; `WhereMapBox` aynı anahtarla kapalıyken kartta, açıkken panelde durur (aynı karede ebeveyn değişimi State'i korur, ikinci MapLibre örneği yok). Kartta harita yerine "Harita büyütüldü" yer tutucusu (aynı en-boy oranı). Yedek: platform view yine de yeniden oluşursa `GuessMapController.savedCamera` (merkez + zoom; `MapLibreGuessMap.dispose` yazar, stil yüklenince geri yüklenir; sonuç/yeni tur başında ekran sıfırlar). Resize: yalnızca MapLibre GL JS'in kendi ResizeObserver'ına güvenilir; kamera "dürtme" hilesi YOK.
- Boyut: fotoğraf alanının %50 / %65 / %85'i (genişlik ve yükseklik; `AppSizes.guessMapPanelFractions`, başlangıç %65 = `guessMapPanelDefaultLevel`), köşeye boşluk `guessMapPanelInset` 12. Seçilen kademe ekran State'inde (bellekte, oyun boyunca, kalıcı depolama yok); uç kademede ilgili düğme devre dışı. Gölge/saydamlık token'ları: `AppColors.shadow`, `AppOpacity.panelShadow`.
- Kapanma: Esc / ✕ (odak "Haritayı büyüt" düğmesine döner); gönderim (elle ya da süre bitince otomatik), ara sonuç, yeni tur ve oyun bitti paneli kapatır (`ref.listen`: faz `playing` dışına geçince). Gönderim sırasında ve oyun bitti görünümünde büyütme düğmesi yok; tur sonucunda (A5.4) Konum kartındaki harita büyütülebilir. Panel açıkken yıl kartı, Gönder, süre hapı, özet satırı çalışır; fotoğrafın yakınlaştır/uzaklaştır/tam ekran düğmeleri fotoğrafın SOL ALTINA (dikey sütun) taşınır.
- Dar düzen (< 900): düğme haritayı gövdeyi kaplayan tam ekran panel olarak açar (üst bar ve süre hapı görünür kalır; yalnızca ✕ ve Esc, kademe düğmesi yok).
- Düzen düzeltmesi: ≥ 900 px'te fotoğraf + sağ sütun bloğu 24 aralıkla bitişik ve yatayda ortalı (`Row` `mainAxisAlignment.center`).
- l10n anahtarları: `whereExpand`, `whereLarger`, `whereSmaller`, `whereClose`, `whereExpandedPlaceholder`, `whereExpandedPanelSemantic`.
- Testler: `test/features/guess/guess_map_panel_test.dart` (sahte harita), golden `test/goldens/guess_screen_map_expanded_golden_test.dart` (`guess_screen_map_expanded`, orta kademe; güncelleme YALNIZCA bu dosya).


## Tur sonucu ekranı (A5.4)

Tahmin ekranı `result` fazında aynı rota/controller ile bu düzene geçer (geçici `RoundResultPanel` silindi). Veri yalnızca `GuessResult`'tan (A3.2 `submit_guess` yanıtı: cevap başlığı, yıl aralığı, konum, `location_label_*`, kaynak/lisans, puan kırılımı, uzaklık, `guess` echo) ve `GuessState.hints`'ten (tur sırasında açılan ipuçları) gelir; yeni RPC/migration yok.
- Üst bar: "Tur n / 5 tamamlandı" hapı (süre hapı yok); Puan hapı toplam + `InfoPill.delta` ile bu turun artışı ("+6.969", `AppColors.success`); `roundScore == 0` ise artış gizli (test var).
- Sol sütun: `ZoomablePhoto(caption: AnswerCaption)` (PhotoFrame'in koyu geçişi; "DOĞRU CEVAP" l10n'da hazır büyük harf, başlık · yıl/aralık Fraunces 26, kaynak satırı yalnızca yazar/lisans varsa; zoom düğmeleri sonuçta fotoğrafın SAĞ ÜSTÜNDE (`ZoomablePhoto.controlsAtTop`, `PhotoFrame.topRight`; panel açık ya da kapalı), başlıkla çakışmaz; oyun fazındaki A5.3c yerleşimi aynı) + `ResultHintsCard` (`core/widgets/answer_caption.dart`; yalnızca açılan ipuçları, ≥ 560 px'te 3 sütun, dar = 1 sütun; hiç yoksa kart yok). Oyun sırasındaki ipucu listesi/ipucu metni sonuçta yok.
- Sağ sütun (`core/widgets/round_result_cards.dart`): `RoundScoreCard` (puan 0'dan sayar), `TimeResultCard` (`ResultCardHeader` + 8 px çubuk + `TimelineBar` 54 px + açıklama), `LocationResultCard` (çubuk + 11:6 `WhereMapBox` sonuç modu + uzaklık cümlesi + büyüt düğmesi), "Sonraki tur" / son turda "Sonuçları gör" (finished görünümüne `nextRound` yolu; `start_round` çağrılmaz). Cevaplı sonuçta tüm bloğa Semantics özeti ("Bu tur 7.000 puan; zaman …, konum …; tahminin 321 km uzakta. 5 yıl fark.").
- Zaman çizgisi mantığı Flutter'sız: `lib/core/year/timeline_layout.dart` (`TimelineLayout.compute`: eksen uçları iki yılı kapsayan, fark ≥ %30 dolgulu, yuvarlak yıllar [1/5/10/25/50/100/250/500/1000/2500], tahmin yoksa yalnızca gerçek; her işaret/bant eksenin iki ucundan en az %12 içeride kalır [`minEdgeShare`, gerekirse dolgu büyütülür], dolgu en az 5 yıl / fark %30 / işaretlerin kapladığı genişliğin %20'si; `exact` = tek yıllı cevap tam bulundu). `placeMarkerLabels` iki işaret etiketini ölçülen genişliklerle sınırlar içinde birbirinden uzağa iter (işaret noktaları yerinde kalır); `TimelineBar` (TextPainter ölçümü) eksen uç yılını bir işaret yılıyla çakışıyorsa gizler, tam isabette tek etiket çizer (tahmin işareti gerçeğin altında); `YearVerdict`: exact / inRange / off(n yıl) / none, `recentPeriod` gerçek yıl (aralık ortası) ≥ 1800). Yıl biçimi `formatYear` (MÖ/MS, binlik ayırıcı yok).
- Harita soyutlaması: `GuessMapDelegate.setResultProgress({line, reveal})` + `GuessMapController.setResultProgress` (son değerler `resultLineProgress/resultReveal`, geç bağlanan harita bunlarla başlar, varsayılan 1/1). `WhereResult` ve `GuessMapOverlay` yeni alanlar: `guessLabel`, `correctLabel`, `distanceLabel`, `linePath`. `fitBounds` antimeridyen geçişinde şişmez.
- ÇİZGİ DÜZ (karar): tahmin → gerçek arası büyük daire yayı DEĞİL, ekranda (Web Mercator) düz çizgi. `lib/core/map/mercator_line.dart`: `straightLine(from, to)` iki noktalı çizgi, gerçek noktanın boylamı ±360 kaydırılır (kısa yön; çizgi tarih çizgisini geçer, kopmaz: 179° → 181°), `pointOnLine(line, t)`/`partialLine` (boylamda ve Mercator y'de doğrusal; animasyon ilerlemesi), `lineMidpoint` (uzaklık hapının yeri = çizginin EKRAN ortası). Uzaklık sayısı sunucudan gelir, değişmedi. Eski `great_circle.dart` silindi.
- Çizgi görünürlüğü: koyu çekirdek (`AppColors.resultLine` = background, 2.5 px, tire [4,3]) + altında açık hale (`AppColors.resultLineHalo` beyaz, `AppOpacity.resultLineHalo` 0.65, 5 px, `AppSizes.resultLineHaloWidth`); açık Liberty stilinde okunur.
- Katman sırası (`lib/core/map/map_layering.dart`): çizgi katmanları (hale + çekirdek) ve kabul halkası, iğne/etiket SEMBOL katmanının ALTINA eklenir (`addLineLayer(belowLayerId: symbolManager.layerIds.first)`); sembol katmanında `iconAllowOverlap` + `iconIgnorePlacement` açık, sıra `zIndex`: iğneler 0 < iğne etiketleri 1 < uzaklık hapı 2. Etiket hapları opak zeminli (`buildPillPng`), çizgi etiketlerin içinden geçmez.
- Yer adı etiketi ("Tahminin · İstanbul civarı" / "En yakın: …"): WhereCard'ın A5.2b mantığı (`placesNear` + `pickNearestPlace`, `whereLabels.nearPlace/nearestPlace`). Eski hata nedeni: kamera animasyonu bitmeden sorgulanıyordu (sorgu eski görünümü görüyor, tahmin noktası ekran dışı/etiketler çizilmemiş). Çözüm: `MapLibreGuessMap.placesNear` kamera durana kadar (`onMapIdle`, en çok 3 sn) bekler; ayrıca ekran sonuç bulunmazsa 1,2 sn arayla en çok 2 kez yeniden dener (`placeLookupRetriesProvider`, testte 0). Gerçek iğne etiketi sunucunun `location_label_*` metniyle kalır. Tarayıcıda denenmedi.
- Animasyon (`result_animation.dart`, tek `AnimationController` 1350 ms): puan sayacı ve çubuklar 0–600 ms, çizgi 300–1100 ms (easeOutCubic), gerçek iğne + etiketler 1100–1350 ms. `MediaQuery.disableAnimationsOf` ise hepsi anında son değerde. Animasyon bitince iki iğnenin yer adı haritadan çözülür (A5.2b `placesNear` + `pickNearestPlace`): "Tahminin · <yer>" / "Gerçek · <yer>"; gerçek iğnede önce sunucunun `location_label_*` metni kullanılır (çözülemezse yalnızca "Tahminin"/"Gerçek").
- Büyütme: sonuçta Konum kartındaki harita `_mapKey` ile aynı tek örnektir; panel açıkken kartta yer tutucu, panelde aynı sonuç çizimi. Faz değişince (`prev.phase != next.phase`) panel kapanır.
- Odak: sonuç açılınca "Sonraki tur" düğmesine (`AppButton.focusNode`; halka yalnızca klavye modunda).
- `result == null` (tur sunucuda başka yolla kapanmış: `round_already_guessed`/`round_closed`/`game_finished`, cevap alınamadı): `RoundResultFallback` ("Süre doldu", 0 puan, sonraki tur düğmesi); tam sonuç gösterilmez.
- Sayfa yenilenirse (result fazında): `start_round`, guess satırı olan son turu atlayıp SONRAKİ turu açar. Son turda `game_finished` gelir; `load()` bunu `games.total_score` ile (`getGameMeta` artık dördüncü sütunu okur, `games_select_own` ile) "Oyun bitti" görünümüne çevirir, toplam okunamazsa hata kartı kalır. Tamamlanmış turun sonucu yeniden gösterilemez (sonuç RPC'si yok).
- Yeni l10n anahtarları: `guessCorrectAnswer`, `guessRoundCompleted`, `guessScoreGain*`, `guessResult*` (ThisRound, OutOf, HintPenaltyLine, TimeTitle, PlaceTitle, PartOf, Semantic*), `guessTimeline*`, `guessYearsOff` (ICU plural, ilk kullanım), `guessExactHit`, `guessInRange`, `guessRecentTolerance`, `guessMap*Caption`, `guessDistance*`, `guessNoGuess`, `guessSeeResults`, `guessResultHintsTitle`, `guessSourceCredit`. Eski `guessResultTitle/RoundScore/Year/Location/HintPenalty/CorrectYear/Distance` ve `guessFinish` kaldırıldı.
- Testler: `test/features/guess/round_result_test.dart` (içerik, animasyon, reduce-motion, odak, semantics, yerleşim 360/400/800/1440×900/1920×900), `test/core/widgets/round_result_cards_test.dart`, `test/core/year/timeline_layout_test.dart`, `test/core/map/mercator_line_test.dart`, `pin_and_layering_test.dart`, `test/features/guess/guess_layout_test.dart`, `map_overlay_test.dart`; golden: `test/goldens/guess_round_result_golden_test.dart` (`guess_round_result`, 1440×900, animasyon bitmiş; güncelleme YALNIZCA bu dosya). `guess_screen_golden_test.dart`'taki sonuç görüntüsü artık animasyon bitmiş yeni ekrandır.


## Yoğunluk kademeleri (A5.4 tarayıcı düzeltmesi)

Geniş düzende (≥ 900 px) hem oyun hem sonuç fazında, pencere yüksekliği ≥ 650 px ise sayfa ASLA dikey kaydırma gerektirmez ve "Tahmini gönder" / "Sonraki tur" görünür kalır. Yükseklik azaldıkça kademeler (`CardDensity`, `lib/core/theme/card_density.dart`; seçim `GuessLayout.levelFor`, `lib/features/guess/guess_layout.dart`) sırayla devreye girer, her biri öncekinin üstüne eklenir:
- `normal`: tasarım (açıklama metinleri, 20 px kart iç boşluğu, 16 aralık, alt boşluk 32).
- `compact`: açıklamalar gizli (yıl kaydırıcı etiketi, "Haritaya tıkla…", sonuçta "Yakın dönemlerde tolerans…" ve "Tahminin … km uzakta"), alt boşluk 16, ("Seçimin" satırı A5.5'te kaldırıldı). Oyun fazında bu, A5.3b'den beri 1440×900 golden'ındaki görünümdür (golden DEĞİŞMEDİ). Not: kullanıcı sırası "boşluklar sonra açıklamalar" idi; 1440×900 golden'ı zaten açıklamasız (compact) olduğundan açıklamaları gizleyen kademe önce, boşluk kademesi sonra geldi.
- `tight`: boşluklar küçülür (sayfa üst/alt 12, kart iç boşluğu 14, aralıklar 12, üst bar `AppHeader.dense` 10 px dikey), fotoğraf altı ipucu metni gizlenir (fotoğrafın Semantics'ine eklenir), sonuç ipucu kartı tek satır 3 sütun ve gövde en çok 2 satır.
- `tiny`: boyutlar küçülür: yıl sayısı `AppTextStyles.yearDisplayCompact` (32), yıl adım düğmeleri 40 px (`AppButton.dense`), kart haritası 160 px (`AppSizes.whereMapTinyHeight`; büyütme paneli çalışma alanı), Gönder/Sonraki tur `medium` (48), sonuçta puan kartı tek satır ("Bu tur 6.969 / 10.000", `AppTextStyles.scoreCompact`).
- Gizlenen metinler Semantics'te kalır: kaydırıcı `hint`, harita etiketi, fotoğraf etiketi, sonuç bloğunun özet etiketi (tam yıl cümlesi + uzaklık).
- Seçim: `GuessLayout._rightColumn` tablosu (kademe × faz sağ sütun yüksekliği, GERÇEK fontlarla ölçülmüş + 4 px pay) + üst bar (81 / dense 61) + sayfa boşlukları; pencere yüksekliği ilk sığan kademeyi seçer. Ölçülen eşikler: oyun 918 / 833 / 749 / 643, sonuç 944 / 876 / 795 / 638 (normal / compact / tight / tiny). Kartlar değişirse `test/features/guess/guess_layout_test.dart` ("drift guard") kırılır ve tablo güncellenmelidir. Fotoğraf: `photoMaxHeight` = gövde − sayfa boşlukları − `photoExtras` (oyunda ipucu metni 52, sonuçta ipucu kartı 3 satır gövdeyle 182 / tight 143). A5.5: oyun fazı sütun değerleri düğme satırına kadar (ipucu listesi hariç) yeniden ölçüldü: normal 755 / compact 686 / tight 638 / tiny 532 (özet satırı kalktı); `levelFor` oyun fazında tiny dışında ek olarak `sectionGap + hintsReserve` ister, bu yüzden pencere eşikleri yükseldi (normal ≈ 1024, compact ≈ 939, tight ≈ 855; 1440×900 artık tight).
- Testler: 1920×910, 1536×730, 1440×800, 1366×650'de oyun ve sonuç fazı: kaydırma 0, taşma yok, düğme görünür; 1366×600'de kaydırma serbest ama taşma hatası yok. Ölçüm testleri gerçek fontları yükler (`loadGoldenFonts`). Test kancası: `GuessScreen.debugDensity`.
- Oyun sırasında açılan ipuçları (A5.5, `lib/features/guess/hints_block.dart` → `GuessHintsList`): fotoğrafın altında DEĞİL, sağ sütunda İpucu/Gönder satırının ALTINDA (kullanıcı onaylı tasarım sapması). Kompakt kart: `HintCardTile(compact: true)` = numara rozeti + başlık (13/600) + metin (12, KESİLMEZ), aralık 8; liste başlığı görünmez (yalnızca Semantics etiketi `guessHintsTitle`). Fotoğraf ipucu açılınca KÜÇÜLMEZ (yüksekliği ipuçlarından bağımsız; `_sizeForOpenHints` yalnızca tur sonucundaki ipucu kartı için). Geniş düzende sağ sütun sayfa içeriği yüksekliğinde sabit bir `SizedBox` (`GuessLayout.guessingColumnHeight`, `contentHeight` = pencere − üst bar − sayfa boşlukları); üst kısım (kartlar + düğme satırı) doğal yükseklikte, liste kalan yüksekliği `Expanded` ile alır ve YALNIZCA kendi içinde dikey kaydırılır (görünür kaydırma çubuğu: `Scrollbar` thumbVisibility taşma varken; klavye: liste taşıyorsa Tab durağı, ok/PageUp/PageDown/Home/End, odak halkası yalnızca klavyede; yeni ipucu açılınca en alta kayar). Sayfa kaymaz; düğme satırı ipucu sayısından bağımsız aynı yerde. Yoğunluk seçimi (`levelFor`) normal/compact/tight için ipucu alanına `GuessLayout.hintsReserve` = 120 px + kart aralığı bırakır (ipucu açık olsun ya da olmasın, böylece ipucu açınca kademe/kart boyutu değişmez); tiny kalan neyse onu alır (`hintsMinArea` 24; 650 px pencerede ipucu alanı yalnızca ≈ 24 px, içeride kaydırılır). Satır içi hata (`actionError`) için `errorExtra` 64 px pay. Eski "sol sütun yüksekliğine dahil / foto küçülür / `hints-scroll` foto altında" davranışı kalktı. Testler: `guess_layout_test.dart` 'hints opened while guessing (A5.5…)' (1920×910, 1440×800, 1366×650'de 0/1/3 uzun ipucu: sayfa kaydırması 0, aynı foto, aynı düğme konumu, metin kesilmiyor; ≥ 120 px alan; iç kaydırma + çubuk; klavye; yeni ipucu en alta; özet satırı yok; dar ekranda akışta, taşma yok). Düzeltme (A5.5 sonrası): (a) liste kayarken son kartın altında 12 px iç boşluk (yalnızca kayma varken; sığıyorsa yok); (b) yeni ipucu açılınca `Scrollable.ensureVisible` ile YENİ kartın tamamı görünür (kart alandan uzunsa üstü; sondaysa alt boşluk da); (c) ipucu listesi alanına sığmazsa (`GuessHintsList.onOverflow`) yer açılır, ekran State'inde `_squeeze` (tur boyunca kalıcı, tur değişince/ipucu yokken sıfırlanır): 1 = yıl ve harita kartları + düğme boyutu/aralık tiny boyutlarına iner (harita 160, kompakt yıl; fotoğraf ve sayfa DEĞİŞMEZ), 2 = yalnızca zaten tiny kademedeki pencerelerde ayrıca yıl adım düğmeleri (−10/−1/+1/+10; `YearSliderCard.showSteps`) ve harita bilgi satırı (`WhereCard.showInfo`; harita Semantics değeri kalır) gizlenir. 1920×910'da 3 orta uzunlukta ipucu kaydırmasız sığar; yalnızca uzun metin ya da alçak pencerede liste içeride kayar. Bu yüzden ipucu açılınca düğme satırı yukarı kayabilir (fotoğraf kaymaz).

## Oyun sonu ekranı (A5.5)

`/oyun/:gameId` finished fazında `GameOverView` (`lib/features/game_over/game_over_view.dart`; `GuessScreen._body` çağırır, üst bar/kaydırma/iç boşluk tahmin ekranınındır; hap yok, alt başlık mevcut `guessSubtitle*`). Eski sade "Oyun bitti" kutusu ve `guessFinishedTitle/Body` kalktı.
- Veri tek kaynaktan: `get_game_summary` RPC'si (aşağıda). İstemcide birikim/AccumulatedSummarySource YOK. `GameApi.getGameSummary` → `FinishedGame`/`FinishedRound` (`core/api/models/summary_models.dart`, `titleFor(dil)`); `gameSummaryProvider` (`game_over_providers.dart`, `FutureProvider.autoDispose.family`, `retry: null` — Riverpod 3 varsayılan olarak başarısız sağlayıcıyı kendiliğinden yeniden dener; burada oyuncu "Tekrar dene" der). Yüklenirken iskelet; hata `messageFor` + "Tekrar dene" (`ref.invalidate`); `game_not_finished` (`GameNotFinished`, 55000) gelirse (yarış) `onNotFinished` = controller `load()` ile tura dönülür (bir kez).
- Düzen: ≥ 900 iki sütun (sol esnek, sağ 380 = `guessSidebarWidth`, aralık 24), dar tek sütun (skor kartı altta). Sol: `GameSummaryCard` ("Oyun bitti" `AppTextStyles.gameOverTitle` 36, cümle, toplam + "/ 50.000"), `RoundsTable` (min 720 yatay kaydırma, thumb 88×58 `ImageVariant.thumb` + iskelet, satır başına Semantics özeti), "Serbest oyna" (`AppButton` large; `createFreeGame(FreeGameFilters())`, süre sınırı yok → `context.go(AppRoutes.game(id))`; hata `messageFor`; yaratırken "Oyun hazırlanıyor", çift tık yok). Sağ: "Skor kartın", `ScoreCard` (1:1, `RepaintBoundary` + tek Semantics etiketi, 10 `ScoreSquare` size 40, `AppColors.scoreLevelColor`), `ShareButtons` (2 sütun, 4 eylem), not. Yeni core bileşenler: `game_summary_card.dart`, `rounds_table.dart`, `score_card.dart`, `share_buttons.dart`; yeni renk token'ı eklenmedi (surfaceRaised #2A2116, borderStrong #5A4527, textSecondary #CFC4AE, score* zaten vardı).
- Özet cümlesi: `pickBestAndHardest` (`round_picks.dart`; tur puanına göre, eşitlikte ilk tur, hepsi eşitse yalnızca "En iyi turun: …").
- Tablo satırı: "Doğru cevap" = başlık · yıl/aralık (`formatYear`, MÖ/MS), altında tür; "Tahminin" = YALNIZCA yıl ("MS 1900"), altında "5 yıl · 303 km" (yer adı YOK — veritabanında tahmin yeri metni yok); tahmin yoksa "Tahmin yok"; Yıl/Konum/Toplam sağa yaslı `formatScore`; ipucu cezası varsa Toplam altında "−500".
- Paylaşım (`share_text.dart` saf: `buildShareText`, `squareEmoji` 🟧≥4000 🟨≥2500 🟫≥1000 ⬛; cevap içermez): "Metni kopyala" (pano + SnackBar), "Görseli indir" (`RepaintBoundary.toImage` pixelRatio 2 → PNG, `histoguessr-<yyyy-MM-dd>.png`), WhatsApp (`https://wa.me/?text=`), X (`https://x.com/intent/post?text=`) yeni sekmede. Dış dünya `ShareActions` arayüzü arkasında (`share_actions.dart`, `shareActionsProvider`; testte sahte): `url_launcher` 6.3.3 (`webOnlyWindowName: '_blank'`) ve web'de `package:web` 1.1.2 ile Blob + anchor indirme (`file_download_web.dart`, koşullu import; web dışında false).
- Alan adı: `APP_PUBLIC_URL` (dart-define; `AppConfig.siteName` = URL'nin host'u, yoksa "histoguessr"; `siteNameProvider`); `dev.example.json`'a örnek anahtar eklendi, `dev.local.json`'a dokunulmadı.
- Tarih: günlükte `daily_date`, serbestte `games.finished_at` (yerel). Mod adı: "Günlük meydan okuma" / "Serbest oyun".
- Odak: sayfa `Focus(autofocus: true)` ile başlar (düğmeye değil).
- l10n: `gameOver*` anahtarları (TR/EN), `errorGameNotFinished`.
- Testler: `test/core/api/game_summary_test.dart` (model, RPC adı/parametre), `test/features/game_over/share_text_test.dart` (emoji eşikleri, paylaşım metni, en iyi/en zor, `AppConfig`), `game_over_view_test.dart` (içerik, satır türleri, kareler, kopyala/indir/WhatsApp/X, iskelet, hata + yeniden dene, `game_not_finished`, Serbest oyna, 360/400/800 + geniş düzen; sahte `GameApi` + sahte `ShareActions`, yardımcı `game_over_test_env.dart`); golden: `test/goldens/game_over_golden_test.dart` (`game_over.png`, 1440×1000; güncelleme YALNIZCA bu dosya).

### `get_game_summary` RPC'si (A5.5)

Migration'lar: `20261118100000_a5_5_game_summary_rpc.sql`, `20261118100100_a5_5_security_assert.sql`. `public.get_game_summary(p_game_id uuid) returns jsonb`: plpgsql, STABLE, SECURITY DEFINER, `search_path = ''`, sahibi postgres, STRICT değil, EXECUTE yalnızca authenticated (anon/PUBLIC/service_role revoke). Çağıran `auth.uid()`.
- Yalnızca kendi oyunu (yok ve başkasınınki aynı yanıt `P0002 game_not_found`); `games.status = 'completed'` değilse (`game_status` enum: in_progress | completed | abandoned) `55000 game_not_finished` — kontrol cevap verisi okunmadan ÖNCE, dönüşte hiç veri yok. Günlük ve serbest oyunlar aynı.
- Yanıt: `{game:{game_id, mode, daily_date, filter_region_id, filter_kind, total_score, round_count, finished_at}, rounds:[{round_number, image:{storage_key, kind, width, height}, answer:{year_min, year_max, lat, lng, location_label_tr/en, result_title_tr/en}, guess:{year,lat,lng}|null, timed_out, score:{year_score, location_score, hint_penalty (=500×hints_used), round_score, year_error (aralığa uzaklık, aralıkta 0, tahmin yoksa null), distance_km}}]}`. `ai_prompt`, `internal_title`, kaynak/lisans, ipucu metni, kabul yarıçapı YOK.
- Testler: `supabase/tests/a5_5_game_summary_tests.sql` (begin…rollback; bitmemiş/terk edilmiş oyun, başkasının/olmayan oyun, anon/service_role, serbest + günlük özet, anahtar kümesi, sızıntı işaretçileri, puanların `guesses` ile eşitliği, ipucu cezası, yıl farkı, zaman aşımı turu), şema: `a5_5_schema_check.sql` (bkz. `supabase/tests/README.md`, "A5.5 kuru deneme ve test sırası"). Migration dev'e push edilip testler çalıştırılınca tamamlanmış sayılır (henüz çalıştırılmadı).

## Serbest oyun kurma ekranı (A6.1)

`/oyna` → `PlaySetupScreen` (`lib/features/play_setup/`, `SupabaseGate` içinde). DEV_PAGE boşken `/` → `/oyna` yönlenir (`buildRouter(redirectHomeToPlay)`, `main.dart`; ana sayfa A9.2); DEV_PAGE doluyken `/` eski galeri/dev sayfası. Yeni RPC/migration yok.
- Veri: dönem ve bölge listesi `GameApi.getFilterOptions` ile `eras`/`regions` tablolarından (A2.2 `*_select_all`, yalnızca `id`, `is_active = true`, `sort_order` sıralı; ikinci tablo okuması, `getGameMeta` gibi RPC dışı). DB'de ad/aralık YOK: adlar ve aralıklar l10n'da (`era*`, `region*`; `lib/l10n/play_setup_l10n.dart`: `eraName/eraRange/regionName/kindName/timeName`; bilinmeyen id → id metni). Gerçek liste tasarımla birebir (6 dönem, 7 bölge). Son iki dönemin adı zaten aralık olduğu için alt metni yok.
- Durum: `PlaySetup` (`play_setup_state.dart`, saf; boş dönem listesi = tüm dönemler, son dönemi kaldırınca "Tüm dönemler"e döner, hepsini seçmek "Tüm dönemler" olmaz; `toFilters()`, `encode/tryDecode`, `sanitized(options)` DB'de olmayan id'leri atar). `PlaySetupController` (`play_setup_controller.dart`, `NotifierProvider.autoDispose`): yükleme (liste + kayıtlı seçim), seçimler, havuz sayımı (`count_free_game_images`; ilk sayım hemen, değişimde 300 ms debounce [`countDebounceProvider`], istek numarasıyla eski yanıt yok sayılır; yalnızca dönem/bölge/tür sayımı etkiler, süre etkilemez), `start()` (`create_free_game` + `p_round_time_limit_seconds`; başarıda busy kalır, ekran hemen yönlenir: çift tık yok), Günlük sekmesi ve üst bar bağlantısı `/gunluk`'a gider (A6.2).
- Başlatma kuralı: `count.enough` değilse (N < 5), sayım yüklenirken ya da hata varken "Oyunu başlat" devre dışı (sunucu filtreyi genişletmez; tasarımdan onaylı sapma). Uyarı rengi `AppColors.danger` (yeni renk yok). Hatalar `messageFor`.
- Kayıt: `PlaySetupStorage` (`shared_preferences` 2.5.6, anahtar `histoguessr.play_setup.v1`, JSON; okuma/yazma/bozuk kayıt sessizce varsayılan: tüm dönemler, Dünya, Hepsi, Süresiz). Testte `playSetupStorageProvider` override.
- Bileşenler: `SelectChip` genişletildi (`multi` = toggle Semantics, `role` = radio), `InteractiveSurface.toggled`; yeni `core/widgets/play_filter_card.dart` (`PlayFilterCard`, `PlayCardHeading`) ve `definition_row.dart` (`DefinitionRow`). Sekme grubu `SegmentedTabs`, üst bar `AppHeader` + `NavLink` (profil simgesi yok, A7).
- Düzen: ≥ 900 px iki sütun (sol esnek, sağ 380 özet kartı), dar tek sütun (özet altta); tür + süre kartları < 560 px'te alt alta. 1440×900'de kaydırmasız (test var). Oyun sonu "Serbest oyna" artık `/oyna`'ya gider (oyun açmaz; `gameOverCreating` l10n anahtarı kalktı).
- Testler: `test/features/play_setup/*` (state, storage, controller, screen; ortak `play_setup_test_env.dart`), `game_over_view_test.dart` ("Serbest oyna" → `/oyna`); golden: `test/goldens/play_setup_golden_test.dart` (`play_setup.png`, 1440×900; güncelleme YALNIZCA bu dosya).

## Günlük Meydan Okuma ekranı (A6.2)

`/gunluk` → `DailyScreen` (`lib/features/daily/`, `SupabaseGate` içinde). Yeni RPC/migration yok. Üst bar: "Günlük" etkin, "Oyna" → `/oyna` (profil yok, A7). `/oyna`'daki "Günlük" sekmesi ve üst bar bağlantısı artık `/gunluk`'a gider (A6.1'deki doğrudan başlatma ve `PlaySetupController.startDaily`/`PlayBusy.daily` kalktı).
- Veri: yalnızca `get_daily_status` (tarih, durum, tur başına yıl/konum puanı, `next_daily_starts_at`, `server_now`; `game_id` YOK) ve düğmeye basınca `start_daily_game`. Tamamlanmış günlükte skor kareleri ve paylaşım metni status'tan gelir; `get_game_summary` ekranda çağrılmaz. `start_daily_game` bugünkü oyun TAMAMLANMIŞ olsa da mevcut `game_id`'yi döndürür (`existing: true`; hata yok, migration'dan doğrulandı), bu yüzden "Cevapları gör" `start_daily_game` → `/oyun/<id>` (oyun sonu ekranı). Başlamadı durumunda aynı çağrı oyunu açar.
- Durum: `DailyController` (`daily_controller.dart`, `NotifierProvider.autoDispose`): fazlar loading / notStarted / inProgress / completed / failed. Geri sayım: `next_daily_starts_at − (clock() + (server_now − istemci saati))` (`clockProvider` + `tickSchedulerProvider`, saniye değişince state yazar; `daily_format.dart`: `formatCountdown` SS:DD:ss, `secondsUntil` yukarı yuvarlar). Sıfıra ulaşınca durum yeniden yüklenir (yeni gün → "başlamadı"); sunucu henüz dönmediyse en çok 5 sn'de bir. `openGame()` busy kilidi: başarıda busy kalır (ekran hemen yönlenir), hatada `messageFor` satırı.
- ONAYLI SAPMALAR: (1) Başlamadı/devam durumunda GERÇEK GÖRSEL YOK: `DailySlotRow` (`core/widgets/daily_slot_row.dart`) sepya/gri degrade + numara + (oynanan turlarda) ✓ rozeti; ağ isteği/`Image` yok (testle doğrulanır), oyun başlamadan görsel sızmaz. (2) "Devam ediyor" durumu tasarımda yok, eklendi ("N / 5 tur tamamlandı", "Devam et" → `/oyun/<game_id>`).
- Düzen: içerik ≤ 880 ortalı, kart `AppCard` r18/28; `InfoTile` ×3 (< 640 px tek sütun); slotlar < 480 px'te 3+2 sarar; pencere yüksekliği < 860 px'te üst boşluk 32. Tamamlandı: skor Fraunces 72, `ScoreSquare` ×2 satır (Yıl/Konum), "Sonucu paylaş" (A5.5 `buildShareText`, günlük başlığı + tarih, panoya + SnackBar; cevap içermez), "Cevapları gör", üst kenarlıklı geri sayım şeridi (sayaç tek Semantics etiketi, canlı bölge yok) + "Beklerken serbest oyna" → `/oyna`. Yeni tema token'ı: `AppOpacity.dailySlotGlow`.
- Oyun sonu (günlük oyun): "Serbest oyna" yanında "Günlük sayfasına dön" (→ `/gunluk`); serbest oyunda yok.
- Testler: `test/features/daily/*` (`daily_format_test`, `daily_screen_test`: durumlar, rotalar, paylaş, geri sayım + `server_now` farkı + sıfırda yeniden yükleme, hata, görsel sızıntı, 360/400/800, 1440×900 kaydırmasız), `game_over_view_test.dart` (bağlantı), `play_setup_screen_test.dart` (sekme/bağlantı → `/gunluk`); ortak ortam `play_setup_test_env.dart` (`PlayEnv`); golden: `test/goldens/daily_golden_test.dart` (`daily_not_started.png`, `daily_completed.png`, 1440×900; güncelleme YALNIZCA bu dosya).

## Tasarım

- Ekranların tasarımı hazırdır; uygulama tasarıma birebir benzemelidir. Tasarım değerleri promptlarda verilir.
- KULLANICI ONAYLI SAPMA (A5.3c): tahmin ekranında harita büyütülebilir (GeoGuessr tarzı panel, aşağıda "Büyüyen harita paneli"). Tasarımda bu yok; bilinçli eklendi.
- KULLANICI ONAYLI SAPMA (A5.5, oyun fazı): (1) sağ sütundaki "Seçimin: …" özet satırı kaldırıldı (l10n `guessSelectionLabel/NoPin` silindi; bilgi yıl/harita kartlarında ve harita panelinin Semantics değerinde var); (2) açılan ipuçları fotoğrafın altında değil, sağ sütunda İpucu/Gönder satırının altında kompakt kartlarla listelenir (iç kaydırmalı; bkz. "Yoğunluk kademeleri"); tur sonucu fazındaki "Bu karedeki ipuçları" fotoğrafın altında KALIR.
- Renk, yazı tipi, boşluk ve köşe değerleri yalnızca tema dosyasında tanımlanır. Ekran kodunda doğrudan renk kodu ya da ölçü yazılmaz.
- Ana renkler: zemin #15120E, kart #1F1A14, kenarlık #3A3127, vurgu #E3A945, metin #EFE7D6, ikincil metin #B5A88F. Yazı tipleri: başlıklar Fraunces (projede yalnızca 700/Bold var; başka ağırlık kullanma), metin Inter (400, 500, 600, 700).
- Arayüz metinleri Türkçe ve İngilizce olarak dil dosyalarında tutulur; kodda sabit metin yazılmaz.
- İkonlar yalnızca Lucide'dan kullanılır.
- Ekranlar yalnızca lib/core/widgets bileşenleriyle kurulur; yeni bir ortak görünüm gerekirse önce bileşen olarak eklenir.

### Yıl kaydırıcısı ve yıl gösterimi (A5.1)

- Yıl gösterim kuralı (her yerde): yıllar astronomik tamsayı (0 = MÖ 1, −1 = MÖ 2, 1 = MS 1). Ekranda "MS 0" ASLA görünmez. Yıl ≤ 0 → "MÖ", sayı 1 − yıl; yıl ≥ 1 → "MS", sayı yıl. Dönem etiketi l10n'dan (`eraBc`/`eraAd`: MÖ/MS, BC/AD). Yıl sayısında binlik ayırıcı YOK (1909; ileride puanlarda binlik ayırıcı olacak, yıllara uygulanmaz). Tek biçimlendirici: `lib/core/year/year_scale.dart` (`displayYear`, `formatYear`).
- `YearScale(maxYear)` (aynı dosya, Flutter'sız): alt sınır −2999 (MÖ 3000), üst sınır içinde bulunulan yıl (`YearScale.forClock` ile saat enjekte edilebilir). Kaydırıcı konumu 0..1000, doğrusal olmayan: [0–200] MÖ 3000→0, [200–450] 0→1500, [450–700] 1500→1900, [700–1000] 1900→üst sınır. `positionToYear`, `yearToPosition`, `clampYear`, `stepYear`.
- `lib/core/widgets/year_slider_card.dart` → `YearSliderCard` ("Ne zaman?" kartı): kontrollü (`year`, `onChanged`, `maxYear`, `labels`); metinler `YearSliderLabels` ile hazır gelir (l10n'dan: `AppLocalizations.yearSliderLabels`, lib/l10n/year_slider_labels_l10n.dart). −10/−1/+1/+10 düğmeleri (AppButton tonal small), sınırda devre dışı; ok tuşları ±1; Semantics (etiket, "MS 1909" değeri, artır/azalt).
- Yeni tema token'ları: `AppSpacing.s14`, `AppSizes.yearSliderHeight` (28), `AppSizes.scaleLabelRowHeight` (16), `AppTextStyles.yearDisplay` (Fraunces 56/700, tabular).
- l10n (A5.1'de minimum kuruldu): `app/l10n.yaml`, `lib/l10n/app_tr.arb` (şablon) + `app_en.arb`; üretilen `app_localizations*.dart` lib/l10n içinde, git'e girer. Anahtar ekleyince `flutter gen-l10n` (ya da `flutter pub get`/build) çalıştırılır. MaterialApp delegeleri `main.dart`'ta. Şimdilik yalnızca yıl kartı anahtarları var; diğer ekranlar kendi parçalarında ekler.
- Dev sayfası: `flutter run -d chrome --dart-define=DEV_PAGE=year` (lib/dev/year, l10n muaf; TR/EN ve sahte üst sınır düğmeleri).
- Golden'lar ayrı dosyada: `test/goldens/year_slider_golden_test.dart` (`year_slider_ad`, `year_slider_bc`). Güncelleme YALNIZCA `flutter test --update-goldens test/goldens/year_slider_golden_test.dart`; `components_golden_test.dart` asla `--update-goldens` ile çalıştırılmaz.

## Çalışma kuralları

- Kullanıcıyla iletişim, planlar, sorular ve raporlar her zaman Türkçe. Kod, kod yorumları ve commit mesajı önerileri İngilizce ya da mevcut kalıpta kalabilir.
- Kullanıcıyla Türkçe konuş. Kod, değişken ve dosya adları İngilizce olsun.
- Yalnızca promptta istenen kapsamda çalış. Kapsam dışı bir şeyi gerekli görürsen yapma, öner ve sor.
- Büyük işlerde koda başlamadan önce plan çıkar ve belirsiz noktaları sor.
- Her parçada test yaz ve çalıştır. İş bitmeden önce şunlar temiz olmalı: `flutter analyze` (uyarı yok), `dart format .`, `flutter test`.
- Kullanıcı Windows ve PowerShell kullanıyor; komutları buna göre ver.
- supabase db push'tan sonra migration dosyaları asla değiştirilmez; her değişiklik yeni bir migration'la yapılır.
- Bulut projesine giden supabase db komutlarında --remote kullanılır.
- lib/dev/ altındaki geliştirici sayfaları dil dosyası kuralından muaftır ve yayında gösterilmez.
- Golden testler kırılırsa --update-goldens çalıştırmadan önce kullanıcıya hangi görüntünün neden değiştiğini bildir ve onay al.
- Golden komutları (app/ içinde): `flutter test --tags golden` · `flutter test --exclude-tags golden` · `flutter test --update-goldens --tags golden`

## ASLA YAPMA

- Canlıya gönderme (deploy) yapma.
- Veritabanına şema ya da migration gönderme (`supabase db push` ve benzerleri). Migration dosyasını yazarsın, kullanıcı çalıştırır.
- Gizli anahtar, şifre ya da token isteme, okuma, yazma, koda gömme. `.env` dosyalarını açma.
- `git commit`, `git push`, `git merge` çalıştırma. Git işlemlerini kullanıcı yapar.
- Proje klasörü dışındaki dosyalara dokunma.

## Mevcut durum

- A0 (kurulum) tamamlandı: Supabase histoguessr-dev, Cloudflare hesabı, GitHub reposu, Flutter web projesi, bu dosya.
- A1 – Tasarım sistemi tamamlandı (A1.1 tema, A1.2 ortak bileşenler, A1.3 galeri ve golden testler; dal: a1-tasarim-sistemi).
- A2.1 – Tablolar ve migration dosyaları tamamlandı (dal: a2-veri-modeli). RLS açık, policy yok, istemci yetkisi yok.
- A2.2 – Erişim kuralları (RLS), profil oluşturma ve tablolar arası kurallar tamamlandı (dal: a2-veri-modeli). Kontrol: supabase/tests/a2_2_*.sql (bkz. supabase/tests/README.md).
- A2.3 – Görsel deposu ve adresleme düzeni tamamlandı (dal: a2-veri-modeli): ImageUrlBuilder, dev kontrol sayfası, sentetik test görseli betiği.
- A3.1 – Puan hesabı tamamlandı (dal: a3-puanlama): private.haversine_km, private.score_round, bağımsız Python test vektörleri, SQL testleri.
- A3.2 – Oyun akışı RPC'leri yazıldı (dal: a3-puanlama): count_free_game_images, create_free_game, start_round, reveal_hint, submit_guess; bölgesel puan ölçeği D. Migration'lar push edilip test betikleri çalıştırılınca tamamlanmış sayılır.
- A3.3 – Günlük Meydan Okuma RPC'leri yazıldı (dal: a3-puanlama): `start_daily_game`, `get_daily_status`, günün seti otomatik üretimi, serbest oyundan dışlama, günlükte ipucu yok. Yerelde (PostgreSQL 18, taklit auth) migration'lar ve tüm test betikleri geçti; dev projeye push edilip SQL Editor testleri çalıştırılınca tamamlanmış sayılır.
- A3.4 – API hile denemesi ve hile kontrol listesi yazıldı (dal: a3-puanlama): `supabase/dev_seed/a3_4_dev_seed*.sql`, `supabase/tests/api/a3_4_api_cheat_check.py`, `docs/security/anti-cheat-checklist.md`. Betik yalnızca dev'e karşı, kullanıcı tarafından çalıştırılır (sıra: seed → betik → temizlik, bkz. supabase/tests/README.md); `N passed, 0 failed` görülünce tamamlanmış sayılır. Henüz çalıştırılmadı; betik ve SQL'ler yalnızca sözdizimi ve migration'larla elle karşılaştırıldı.
- A4.1 – Görsel yükleme betiği yazıldı (dal: a4-icerik): `content/tools/upload/`. 40 ağsız birim testi geçti, sentetik görselle dry-run denendi. Gerçek R2'ye yükleme ve SQL'in dev'de çalıştırılması kullanıcı tarafından yapılınca tamamlanmış sayılır; henüz yapılmadı.
- A5.1 – Yıl kaydırıcısı yazıldı (dal: a5-oyun-cekirdegi): `YearSliderCard`, `YearScale`, minimum l10n, DEV_PAGE=year, birim/widget/golden testleri. Oyun ekranına henüz bağlanmadı.
- A5.2a – Harita denemesi (OpenFreeMap varsayılan, PMTiles yedek) tamamlandı.
- A5.2b – "Nerede?" kartı (`WhereCard`) ve harita soyutlaması yazıldı (dal: a5-oyun-cekirdegi): saf mantık + sahte haritalı widget/golden testleri temiz; gerçek harita derlendi ama tarayıcıda henüz denenmedi (POI gizleme, yer adı sorgusu, klavye/odak, pointer_interceptor, sonuç modu çizimi). Oyun ekranına bağlanmadı.
- A5.3a – Supabase bağlantı katmanı yazıldı (dal: a5-oyun-cekirdegi): yapılandırma + gizli anahtar koruması, anonim kimlik, `GameApi`/`SupabaseGameApi`, modeller, `GameError`, Riverpod sağlayıcıları, `DEV_PAGE=api`. Ağsız testler, analyze ve format temiz; gerçek dev veritabanına karşı dev sayfasıyla henüz denenmedi. Ekran/router yok.
- A5.3b – Tahmin ekranı yazıldı (dal: a5-oyun-cekirdegi): `go_router` rotası `/oyun/:gameId`, `GuessScreen` + controller (süre, ipucu, gönderim, otomatik süre dolumu, ara sonuç), uygulama açılışında Supabase başlatma, `getGameMeta`. Ağsız testler, golden (yeni dosya), analyze ve format temiz; gerçek dev veritabanı ve tarayıcıda henüz denenmedi. Eski golden'lar değişmedi.
- A5.3c – Büyüyen harita paneli yazıldı (dal: a5-oyun-cekirdegi): `WhereMapBox`, `ExpandedMapPanel`, tek harita örneği (GlobalKey), 3 kademe, Esc/odak, dar düzende tam ekran, fotoğraf+sütun bloğu düzeni. Ağsız testler, analyze ve format temiz; tarayıcıda henüz denenmedi. Not: `guess_screen_desktop` golden'ı değişti (haritanın sol üstüne yeni "Haritayı büyüt" düğmesi geldi); kullanıcı onayı bekleniyor, güncellenmedi.
- A5.4 – Tur sonucu ekranı yazıldı ve tarayıcı testi düzeltmeleri yapıldı (dal: a5-oyun-cekirdegi): sonuç ekranı, düz Mercator çizgisi (hale, katman sırası), iğne renkleri (yeşil yok), yer adı etiketi, zoom düğmeleri sonuçta sağ üstte, yoğunluk kademeleri (≥ 650 px kaydırmasız). Ağsız testler, analyze ve format temiz; tarayıcıda henüz denenmedi. Golden'lar onaylanıp güncellendi (`guess_screen_golden_test.dart`: desktop + result, `guess_round_result_golden_test.dart`). Oyun sırasında açılan ipuçları sol sütuna dahil edildi (foto küçülür, metin kesilmez).
- A5.5 – Oyun sonu ekranı yazıldı (dal: a5-oyun-cekirdegi): `get_game_summary` RPC'si (migration + güvenlik assert + SQL testleri yazıldı, UYGULANMADI), `GameApi.getGameSummary`, `GameOverView` (özet, turlar tablosu, Serbest oyna, skor kartı, paylaşım). Ağsız testler, analyze ve format temiz; yeni golden `game_over.png` eklendi. RPC dev'e push edilmeden ekran gerçek veritabanında çalışmaz (hata kartı gösterir). Tarayıcıda denenmedi.
- A6.1 – Serbest oyun kurma ekranı yazıldı (dal: a6-modlar): `/oyna`, `getFilterOptions` (eras/regions okuması), filtre çipleri, özet + havuz sayımı (debounce, yarış koruması), kayıtlı seçimler, `/` → `/oyna`. Ağsız testler, analyze ve format temiz; yeni golden `play_setup.png` eklendi, mevcut golden'lar değişmedi. Tarayıcıda ve gerçek dev veritabanında denenmedi.
- A6.2 – Günlük Meydan Okuma ekranı yazıldı (dal: a6-modlar): `/gunluk` (başlamadı / devam / tamamlandı, geri sayım, paylaş), `/oyna` Günlük sekmesi ve üst bar `/gunluk`'a bağlandı, oyun sonunda "Günlük sayfasına dön". Ağsız testler, analyze ve format temiz; yeni golden'lar `daily_not_started.png`, `daily_completed.png`, mevcut golden'lar değişmedi. Tarayıcıda ve gerçek dev veritabanında denenmedi.
- Sıradaki parça: kullanıcı belirler.

## Bilinen eksikler ve açık sorular

- A6.2: tarayıcıda ve gerçek dev veritabanına karşı denenmedi (`get_daily_status`, geri sayım ve gün dönüşü, panoya kopyalama, 1440×900 ve gerçek tarayıcı yüksekliğinde kaydırmasızlık).
- A6.2: misafir (anonim oturum) tarayıcı verisini silerse yeni anonim hesapla günlüğü yeniden oynayabilir (kabul edilen sınır, bkz. `docs/security/anti-cheat-checklist.md`). v1'de günlük sıralama (liderlik tablosu) yok.
- A6.2: geri sayım istemci saatine bağlı (başlangıçtaki `server_now` farkı sabit tutulur); sekme arka plandayken tarayıcı zamanlayıcıları yavaşlayabilir, dönüşte ilk tick'te düzelir. Gün dönüşünde durum yeniden okunur; sekme kapalıyken dönen gün sayfa açılınca zaten doğru gelir.
- A6.2: günlük oyun sonu ekranında günlük tarihi `daily_date`'ten gelir; "Cevapları gör" her seferinde `start_daily_game` çağırır (mevcut oyunu döndürür, ek oyun açmaz).

- A6.1: tarayıcıda ve gerçek dev veritabanına karşı denenmedi (eras/regions okuması, `shared_preferences` web localStorage, gerçek sayım gecikmesi, klavye/odak halkası, 1440×900 ve gerçek tarayıcı yüksekliğinde kaydırmasızlık).
- A6.1: dönem/bölge adları ve aralıkları l10n'da; DB'ye yeni dönem/bölge eklenirse (A8) l10n anahtarı da eklenmezse ekranda id görünür. Üst barda profil/giriş yok (A7).
- A6.1: bölge seçince "harita yakınlaşır, ölçek daralır" açıklaması metin olarak var; oyun içi harita bölgeye zaten `filter_region_id` ile uyuyor (A5.3b), ekranda ek önizleme yok.
- A6.1: havuz sayısı yalnızca bilgi; sayım ile oluşturma arasında havuz değişirse `create_free_game` `not_enough_images` verebilir (ekranda hata gösterilir).

- A5.5: Oyun sonu tablosunda tahmin yeri (yer adı) YOK: sütun yalnızca "<yıl>" ve "5 yıl · 303 km" gösterir. Tahmin yeri veritabanında saklanmıyor (yalnızca koordinat); yer adı haritadan çözülüyordu ve tur sonucu ekranında yaşıyor. Gerekirse ayrı parça: tur sonunda çözülen adı sunucuya yazmak ya da tablo için ters coğrafi kodlama.
- A5.5: "Ana sayfa" ve "Skorunu kaydetmek için giriş yap" düğmeleri yok (A6, giriş/profil); misafir skoru kaydetme akışı da A6.
- A5.5: "Serbest oyna" varsayılan ayarla açar (tüm dönemler, dünya, iki tür, süre sınırı yok); önceki oyunun filtreleri taşınmaz.
- A5.5: `get_game_summary` dev'e push edilene kadar oyun sonu ekranı gerçek veritabanında hata kartı gösterir. Push sonrası yenilemede ve doğrudan URL'de tam özet açılır (controller'daki `getGameMeta` ile toplam puan yedeği artık finished görünümünde kullanılmaz; RPC esastır).
- A5.5: tarayıcıda denenmedi: PNG indirme (`toImage` + Blob/anchor, CanvasKit'te `RepaintBoundary` yakalama), panoya kopyalama (https/izin koşulları), WhatsApp/X yeni sekme (açılır pencere engelleyici), gerçek thumb adresleri, skor kartında Fraunces/Inter yazı tiplerinin PNG'de görünümü.
- A5.5: Paylaşım metnindeki emoji kareleri (🟧🟨🟫⬛) platforma göre farklı görünür; kart renkleriyle birebir aynı tonda değildir.
- Golden: `guess_screen_desktop` ve `guess_round_result` A5.4 son rötuşundan (ipucu ızgarası = fotoğraf genişliği, blok ortalı) sonra kullanıcı onayıyla güncellendi (A5.5 sırasında).

- A5.4: Tur sonrası tüm ipuçlarını göstermek (tasarımdaki "Bu karedeki ipuçları") için `submit_guess`/sonuç yanıtına ipuçları eklenmeli; cevap açıklandığı için anti-cheat açısından güvenli. Şimdilik yalnızca oyun sırasında açılan ipuçları gösterilir. Sunucu değişikliği, ayrı parçada.
- A5.4: result fazında sayfa yenilenirse tamamlanmış turun sonucu kaybolur (`start_round` sonraki turu açar; son turda toplam puanla "Oyun bitti" görünümü açılır); sonucu yeniden getiren RPC yok. Yeni RPC gerekir, ayrı parça.
- A5.4: Paylaş düğmesi yok (A5.5). "Sonuçları gör" şimdilik mevcut "Oyun bitti" görünümüne gider (A5.5 asıl oyun sonu ekranı).
- A5.4: Tarayıcıda denenmedi: düz çizgi + hale + kesikli çizginin açık stilde görünümü, katman sırası (çizgi sembol katmanının altında mı, `symbolManager.layerIds.first` doğru mu), etiket/iğne `zIndex` ve çakışma ayarları, uzaklık hapı (`buildPillPng` fontu, `iconOffset`), `updateSymbol` ile opaklık/ölçek/düşme, çizgi tarih çizgisini geçerken, kamera sığdırma ve animasyon zamanlaması, `onMapIdle` beklemesi ve yer adı çözümü, sonuç haritasında büyüt/kapat ve tek harita örneği, yoğunluk kademelerinin gerçek tarayıcı yüksekliklerinde (adres çubuğu/sekmeler) doğruluğu.
- A5.4: Yoğunluk kademeleri gerçek tarayıcıda denenmedi; eşikler test ortamındaki gerçek fontlarla ölçüldü (pay 4 px). 650 px altında (`tiny`) sayfa kaydırılabilir. Mobil (dar) düzen yalnızca tek sütuna düşer; mobil tasarım sonraki parça.
- A5.4: Zaman çizgisinde iki işaret çok yakınken (< 84 px) iki etiket kutusu birbirinden uzaklaştırılır; çok dar çizgide (< ~200 px) etiketler eksen uç yıllarıyla yaklaşabilir.

- A5.3c: panel boyut değişiminde (kademe, kapat/aç, pencere boyutu) harita yeniden boyutlanması yalnızca MapLibre GL JS'in kendi ResizeObserver'ına dayanıyor; tarayıcıda doğrulanacak (boş/gerilmiş karo görülürse ayrıca ele alınır).
- A5.3c: GlobalKey ile haritanın kart ↔ panel arasında taşınması (platform view State'inin korunması, kamera ve iğne) tarayıcıda denenmedi; yedek olarak kamera snapshot'ı kodda var.
- A5.3c: MapLibre canvas DOM odağı alınca Esc/klavye olaylarının Flutter `Focus`'a ulaşıp ulaşmadığı tarayıcıda denenmedi (A5.2b'deki aynı açık nokta).
- A5.3c: fare üstüne gelince haritanın büyümesi YOK (sonra değerlendirilecek). Mobil (dar) düzenin birebir tasarımı sonraki parça; şimdilik tam ekran harita.
- A5.3c: 85 % kademede panel fotoğrafın büyük kısmını kaplar; fotoğrafın sol altındaki düğme sütunu panelin soluna sığar ama çok dar fotoğrafta (≈ 320 px) panelle yaklaşabilir.
- A5.3c: `guess_screen_desktop` golden'ı yeni düğme nedeniyle kırık; onaylanınca `flutter test --update-goldens test/goldens/guess_screen_golden_test.dart` ile güncellenecek.

- A5.3b: tarayıcıda ve gerçek dev veritabanına karşı denenmedi (path URL ile doğrudan `/oyun/<id>`, yenileme, anonim oturumun hazır olması, süre sayacı, otomatik gönderim, ipucu, `games` tablosundan meta okuma, tam ekran fotoğraf, yakınlaştırma). `games_select_own` politikası migration'dan doğrulandı, canlı veritabanında çalıştırılmadı.
- A5.3b: (eski not, A5.4 ile çözüldü) alçak pencerelerde harita kutusu artık yassılaşmaz; yoğunluk kademeleri kullanılır.
- A5.3b: mobil (dar) düzen yalnızca tek sütuna düşer; mobil tasarımın birebir uygulaması sonraki parça. Ara sonuç ve "oyun bitti" görünümleri geçici (A5.4 sonuç ekranı, A5.5 oyun sonu).
- A5.3b: başlangıç yılı sabit 1900; dönem filtresi tek ise o dönemin ortası önerisi uygulanmadı (dönem filtresi RPC yanıtlarında ve `games` meta okumasında yok; `game_era_filters` okunmuyor). Gerekirse ayrı parça.
- A5.3b: üst bar `AppHeader`'ın kendi iç boşluğunu kullanır (tasarım: alt boşluk 16, burada 20); fotoğraf için `Image.network` + `NetworkImage` (web'de CanvasKit/HTML görüntü yükleme biçimi ve R2 CORS'u tarayıcıda denenmedi).
- A5.3b: süre dolunca otomatik gönderim yalnızca sekme açıkken çalışır (arka plan sekmesinde tarayıcı zamanlayıcıları yavaşlayabilir); sunucu zaten süre geçince turu 0 puanla kapatır, sekme geri gelince `round_already_guessed` yolu "Süre doldu" ara sonucunu gösterir.
- A5.3b: Cloudflare Pages'te SPA yönlendirmesi (A10) yapılmadı; olmadan `/oyun/<id>` doğrudan açılışı 404 verir.
- A5.3a: `DEV_PAGE=api` gerçek dev veritabanına karşı denenmedi (anonim giriş, RPC'ler, görsel önizleme). Anonim girişe Turnstile/CAPTCHA ileride (A5'te); eklenince `signInAnonymously` jetonla çağrılmalı. RPC'lerde zaman aşımı/yeniden deneme yok; oturum süresi dolması/yenileme hatası yalnızca `NotAuthenticated` olarak görünür. `GameError.fromException` ağ hatasını tür adıyla ayırır (web'de dart:io yok). `Supabase.initialize` yalnızca dev sayfası yolunda; A5.3b'de uygulama açılışına taşınacak.
- AI görsel üretimi için kullanılacak araç ve maliyeti belli değil.
- Alan adı henüz seçilmedi.
- Admin'in günlük meydan okumayı elle oluşturması/düzenlemesi (A8) tek işlemde yapılmalı (deferred 'tam 5' kuralı nedeniyle ayrı REST istekleriyle olmaz); bunun için A8'de ayrı bir RPC gerekir. Otomatik üretim A3.3'te var.
- Günlük set seçimi (`build_daily_challenge`) her görseli günlük geçmişiyle tarar; görsel sayısı binlere çıkınca indeks/performans gözden geçirilmeli.
- Dünden kalan `in_progress` günlük oyunlar bitirilebilir (kasıtlı) ve kendiliğinden kapanmaz.
- Serbest oyunda gece yarısını aşan açık tur: tur başında seçilen görsel sonradan yeni günün setine girmiş olabilir (yeni tur seçiminde kontrol var, açık tur geri alınmaz).
- Eşzamanlı set oluşturma tek oturumlu testte yarıştırılamaz; elle iki sekme denemesi `supabase/tests/README.md`'de (yerelde iki oturumla doğrulandı: 1 set, 5 görsel).
- Bölge D değerleri (`regions.scoring_scale_km`) ilk tahmindir; A10.4 beta'da ayarlanacak. Türkiye'de D = 125 ile İstanbul→Ankara (~350 km) ≈ 370 konum puanı verir.
- Oyuncu bir serbest oyunu bitirmeden bırakırsa oyun `in_progress` kalır, yeni oyun açınca `abandoned` olur; ayrı bir "oyunu bırak" RPC'si yok.
- İki eşzamanlı tahminin kilitle sıralanması tek oturumlu test betiğinde yarıştırılamaz; elle deneme talimatı `supabase/tests/README.md`'de (A5'te gerçek oturumla).
- Hiçbir RPC görsel havuzu boyutunu sınırlamıyor; `pick_image` "görülmüş mü" kontrolünü her aday için yapar. Görsel sayısı binlere çıkınca (A8 sonrası) indeks/performans gözden geçirilmeli.
- Anonim oturum (Authentication → Anonymous sign-ins) A3/A5'ten önce panelden açılmalı (A3.4 betiği de buna ve kapalı CAPTCHA'ya ihtiyaç duyar).
- Anonim girişe Turnstile/CAPTCHA A5'te eklenecek; o zaman A3.4 betiği dev'de CAPTCHA kapalıyken ya da test jetonuyla çalıştırılmalı. Misafirin yeni anonim hesapla günlüğü tekrar oynaması bu yüzden şimdilik açıktır (`docs/security/anti-cheat-checklist.md`, kabul edilen sınırlar).
- A2.2'de atlanan "gerçek kayıt yolu" (auth.users trigger'ı ile otomatik profil) testi artık API betiğiyle doğrulanıyor (`a3_4_api_cheat_check.py` bölüm a).
- A3.4 betiği her çalışmada dev'de 2 anonim kullanıcı ve bugünün günlük setini bırakır; kimlikleri çıktıda listelenir, temizlik README'de.
- A4.1 betiği gerçek R2 ve gerçek SQL Editor çalıştırmasıyla denenmedi. HEIC desteklenmiyor; durum her zaman `published` (taslak/düzenleme/silme yok, A8'de admin paneli); CMYK/özel profilli görseller yalnızca sentetik testlerle doğrulandı. Gerçek R2 yüklemesinde boto3 sürümünün R2 ile uyumu (checksum başlıkları) ilk gerçek çalıştırmada görülecek.
- Canlı R2 bucket'ı, kendi alan adı ve canlı CORS ayarı A10'da.
- Harita: OpenFreeMap herkese açık sunucusu ücretsiz ve bağışla yürüyor; SLA/destek yok, kullanım şartlarında "istediği zaman kapatabilir" yazıyor (tos). Canlıdan önce karar: (a) bu yolla devam + ileride Pro plan/destek, ya da (b) geçiş yolu: aynı OpenMapTiles şemasıyla kendi barındırma (OpenFreeMap haftalık planet PMTiles/MBTiles indirmesi veriyor; R2'ye PMTiles + kendi stilimiz/Liberty kopyası) ya da Protomaps yedek yolu. Geçiş `MAP_SOURCE` ayarıyla kodda hazır; Liberty stilini kendi adresimizden sunmak için stil JSON'u barındırılmalı (glyph/sprite adresleri `tiles.openfreemap.org` olduğundan onlar da taşınmalı).
- Harita: stil, glyph, sprite ve tile OpenFreeMap'ten; MapLibre GL JS 6.16.0 (ve PMTiles yolunda pmtiles.js 4.4.0) unpkg CDN'den yükleniyor; canlıda kendimiz barındıracağız (`MapLibreMap.webLibrarySource`; CSP ve .mjs MIME türü gözden geçirilecek).
- Harita: PMTiles yedek yolunun glyph'leri Protomaps'in kamuya açık adresinden (`protomaps.github.io/basemaps-assets`) geliyor; yedek canlıya alınırsa R2'ye taşınmalı. R2 CORS'ta `AllowedHeaders: Range` ve `ExposeHeaders: Content-Range, Content-Length, ETag, Accept-Ranges` gerekir.
- Harita: `setMapLanguage('tr')` yedek zinciri `name:tr → name:latin → name` (yerel ad yerine Latin harfli ad); yalnızca yerel ad isteniyorsa katman başına `text-field` özelleştirilmeli.
- Harita: `pointer_interceptor` düzeltmesi derlendi ama tarayıcıda denenmedi.
- Harita (A5.3b): MapLibre stil uyarıları ("layers[…].layout.text-transform / symbol-sort-key / text-size / text-letter-spacing / text-anchor / text-offset / text-justify: Expected … but found null"): nedeni `maplibre_gl`'in `addSymbol` katmanı (`annotation_manager.dart`) her metin/sıralama özelliğini özellikten okur (`['get', 'textTransform']` …) ve `SymbolOptions`'ta verilmeyen alan `null` yazılır. Düzeltme: `MapLibreGuessMap._pinSymbol` iğne simgelerine geçerli nötr değerler verir (metin yok, görünüm aynı). Tarayıcı konsolunda doğrulanmadı.
- Harita (A5.3b): konsol uyarısı "Blocked aria-hidden on an element because its descendant retained focus" (odak: `canvas.maplibregl-canvas`, ata: `flt-platform-view aria-hidden`). Neden: Flutter web motoru platform view'ları varsayılan olarak `aria-hidden="true"` yapar ve yalnızca o view için bir semantics düğümü oluşunca kaldırır; `WhereCard` haritayı `ExcludeSemantics` içine aldığı için düğüm hiç oluşmaz, MapLibre canvas'ı ise odaklanabilir (tıklanınca DOM odağı alır). Temiz bir çözüm bulunmadı, zorlanmadı: (a) `ExcludeSemantics`'i kaldırmak → harita ayrı bir erişilebilirlik düğümü olarak görünür ve "Tahmin haritası" konteyneriyle çift okunur; (b) canvas odağını JS ile bırakmak (`blur`) → A5.2b klavye/odak davranışını bozabilir. Tarayıcı ve ekran okuyucuyla denenerek karar verilmeli.
- Harita (A5.2b): tarayıcıda denenmemiş kısımlar: Liberty `poi_*` katmanlarının gizlenmesi, `queryRenderedFeaturesInRect` ile yer adı (yalnızca ekranda çizilen etiketler döner; uzaklaşınca küçük yerler bulunmaz), web'de MapLibre canvas DOM odağı alınca Flutter `Focus` klavye olaylarını görmeyebilir (Enter/ok/+/−), sonuç modundaki çizgi/halka/kamera sığdırma.
- Harita (A5.2b): bölge sınır kutuları (`regionBounds`) ilk tahmin; kutular 2:1 harita kutusuna göre ayarlanmadı (beta'da bakılacak).

