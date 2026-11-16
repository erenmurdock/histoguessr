# HistoGuessr – Proje Kuralları (Claude Code için)

Bu dosyayı her oturumun başında oku. Buradaki kurallar, kullanıcının o anki promptuyla çelişmediği sürece her zaman geçerlidir.

## Proje

HistoGuessr yalnızca web sitesi olarak çalışan bir tahmin oyunudur. Oyuncu tarihi bir görsel görür (gerçek arşiv fotoğrafı ya da AI canlandırması), görselin yılını ve haritaya iğne bırakarak konumunu tahmin eder. Puanı sunucudaki bir algoritma hesaplar.

İlk sürümün kapsamı: giriş ve profil, Günlük Meydan Okuma, Serbest Oyun (dönem, bölge, görsel türü, süre filtreleri), yönetici paneli.
İlk sürümde OLMAYACAKLAR: Anakronizm Avcısı modu, abonelik ve ödeme, Düello, Sınıf Modu.

## Kesinleşmiş kararlar

- Arayüz: Flutter Web (`app/` klasörü). Flutter 3.47.9 stable.
- Backend: Supabase (Postgres, Auth, Edge Functions). Geliştirme projesi: `histoguessr-dev` (Frankfurt). Canlı proje yayına yakın açılacak.
- Oyun mantığı Postgres içinde çalışır (Edge Function değil): `private` şemasında saf yardımcı fonksiyonlar + istemcinin çağırdığı SECURITY DEFINER RPC'ler (A3.2'den itibaren). Edge Function yalnızca dış servis gereken yerde kullanılır (A8, R2'ye görsel yükleme).
- Görsel depolama: Cloudflare R2.
- Harita: Protomaps (PMTiles, R2'de barındırılır), Flutter tarafında flutter_map.
- Yayınlama: Cloudflare Pages.
- Yerel Supabase/Docker kullanılmıyor; geliştirme buluttaki dev projesine karşı yapılır.
- Site ileride ticari olacak (abonelik). Seçilen tüm servis ve paketlerin lisansı ticari kullanıma uygun olmalı.

## Klasör yapısı

- `app/` – Flutter web uygulaması
- `supabase/` – migration dosyaları ve Edge Functions
- `landing/` – statik tanıtım sayfası (HTML)
- `content/` – görsel listesi, lisans kayıtları, yükleme betiği
  - `content/tools/` – yardımcı betikler (ör. `make_test_images.py`); `content/_local/` git'e girmez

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
- Yüklemede EXIF/GPS dahil tüm metadata silinir (yeniden kodlama). Yükleme hattı A8'de.
- CORS: tüm origin'lere yalnızca GET/HEAD; PUT yok.
- Flutter: `lib/core/storage/ImageUrlBuilder` adresi üretir ve anahtarı DB kuralıyla doğrular. Taban adres koda gömülmez: `--dart-define=R2_PUBLIC_BASE_URL=...` (gizli değil). Dev kontrol sayfası: `--dart-define=DEV_PAGE=storage` (lib/dev/storage).
- Test görselleri: `python content/tools/make_test_images.py` → `content/_local/r2-test/` (elle yüklenir).

## Veri modeli

Migration'lar: `supabase/migrations/`. Kontrol betikleri: `supabase/tests/`. Tüm tablolar `public` şemasında.

- `profiles` – auth kullanıcısı başına görünen ad ve dil tercihi (kullanıcı silinince silinir).
- `user_roles` – yönetici gibi yetkiler; profiles'tan ayrı, kullanıcı kendine yetki veremez.
- `eras` – dönem listesi (görsel sınıflandırma ve serbest oyun filtresi); adlar dil dosyalarında.
- `regions` – bölge listesi; Türkiye'deki görseller her zaman `turkey`.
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
- Deferred (commit anında) kurallar: yayındaki görselin cevabı ve 1–3 ipucu olmalı; günlükte tam 5 ve yalnızca yayındaki görsel; bugünkü/gelecek günlükteki görsel yayından kaldırılamaz; dönem filtresi yalnızca serbest oyunda.

## Puanlama (değiştirmeden önce kullanıcıya sor)

- Tur başına en fazla 10.000 puan: 5.000 yıl + 5.000 konum.
- Yıl: hata = tahminin [yearMin, yearMax] aralığına uzaklığı (aralık içindeyse 0). k = max(5, (2026 − aralığın ortası) × 0,05). Puan = round(5000 × e^(−hata / k)).
- Konum: haversine mesafesi (km). Etkili hata = max(0, mesafe − kabul yarıçapı). Puan = round(5000 × e^(−etkili hata / D)). Dünya modunda D = 1500.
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
- Testler: `supabase/tests/a3_1_scoring_vectors.py` (yalnızca stdlib; bağımsız beklenen değerleri `a3_1_scoring_tests.sql` içindeki üretilmiş bloğa yazar, `--check` ile doğrular) ve `supabase/tests/a3_1_scoring_tests.sql`. Puanlama değişirse önce Python betiği, sonra yeni migration.

## Tasarım

- Ekranların tasarımı hazırdır; uygulama tasarıma birebir benzemelidir. Tasarım değerleri promptlarda verilir.
- Renk, yazı tipi, boşluk ve köşe değerleri yalnızca tema dosyasında tanımlanır. Ekran kodunda doğrudan renk kodu ya da ölçü yazılmaz.
- Ana renkler: zemin #15120E, kart #1F1A14, kenarlık #3A3127, vurgu #E3A945, metin #EFE7D6, ikincil metin #B5A88F. Yazı tipleri: başlıklar Fraunces (projede yalnızca 700/Bold var; başka ağırlık kullanma), metin Inter (400, 500, 600, 700).
- Arayüz metinleri Türkçe ve İngilizce olarak dil dosyalarında tutulur; kodda sabit metin yazılmaz.
- İkonlar yalnızca Lucide'dan kullanılır.
- Ekranlar yalnızca lib/core/widgets bileşenleriyle kurulur; yeni bir ortak görünüm gerekirse önce bileşen olarak eklenir.

## Çalışma kuralları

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
- Sıradaki parça: A3.2 (start-round / submit-guess RPC'leri).

## Bilinen eksikler ve açık sorular

- Protomaps'in flutter_map ile çalışması A5.2'de küçük bir denemeyle doğrulanacak.
- AI görsel üretimi için kullanılacak araç ve maliyeti belli değil.
- Alan adı henüz seçilmedi.
- Günlük meydan okuma ve 5 görseli tek bir işlemde (transaction) oluşturulmalı/düzenlenmeli; deferred 'tam 5' kuralı nedeniyle ayrı REST istekleriyle yapılamaz. A3/A8'de bunun için bir veritabanı fonksiyonu (RPC) yazılacak.
- Günlük tarihinin hangi saat dilimine göre belirlendiği A3'te netleşecek; "bugünkü/gelecek günlükteki görsel yayından kaldırılamaz" kuralı şimdilik UTC tarihini kullanıyor.
- Anonim oturum (Authentication → Anonymous sign-ins) A3/A5'ten önce panelden açılmalı.
- Görsel yükleme hattı + EXIF/metadata silme (yeniden kodlama) A8'de (admin paneli).
- Canlı R2 bucket'ı, kendi alan adı ve canlı CORS ayarı A10'da.
