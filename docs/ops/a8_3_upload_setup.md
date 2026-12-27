# A8.3b – Görsel yükleme altyapısı kurulumu (dev)

Bu belge, yönetici panelinden görsel yükleyebilmek için gereken Cloudflare R2 jetonunu, Supabase sırlarını ve `admin-upload` Edge Function'ını **dev** projesine (`histoguessr-dev`) kurmayı adım adım anlatır. Komutlar Windows PowerShell içindir ve proje kökünde (`C:\dev\histoguessr`) çalıştırılır.

> **Sırlar hakkında tek kural:** R2 anahtarları yalnızca iki yerde durur: bilgisayarındaki `supabase\functions\.env.dev` dosyası (git'e girmez) ve Supabase'in sır deposu. Sohbete, ekran görüntüsüne, commit'e, kanala yapıştırma. Bu belgedeki komutlar sırların değerini ekrana yazdırmaz.

## Nasıl çalışır (kısa)

1. Yönetici tarayıcıda bir görsel seçer. Tarayıcı görseli açar, EXIF yönünü uygular, renkleri sRGB'ye çevirir, uzun kenarı en çok 1600 px (tam boy) ve 480 px (küçük) olacak şekilde küçültür ve WebP olarak yeniden kodlar. Yeniden kodlama tüm metadata'yı (EXIF, GPS, ICC, XMP) atar. Safari WebP üretemez; o zaman "Bu tarayıcı WebP üretemiyor" hatası çıkar (Chrome, Edge ya da Firefox kullan).
2. İki dosya tek istekle `admin-upload` fonksiyonuna gider.
3. Fonksiyon önce, gövdeyi okumadan, senin oturumunla `admin_reserve_upload()` çağırır: admin + iki adımlı doğrulama (aal2) değilsen burada durur. Sonra dosyaları denetler (yalnız temiz WebP, doğru boyutlar), SHA-256'sını alır, R2'ye `full/<anahtar>` ve `thumb/<anahtar>` olarak yazar (`If-None-Match: *` ile: var olan dosyanın üstüne asla yazmaz) ve `admin_complete_upload(...)` ile kaydı tamamlar.
4. Dönen `upload_id` ile görsel kaydı oluşturulur (`admin_create_image`, A8.3c formu).

`service_role` anahtarı hiçbir yerde kullanılmaz.

## Gerekenler

- Supabase CLI (zaten `supabase db push` için kullanıyorsun) ve projeye bağlı oturum.
- Cloudflare hesabında `histoguessr-dev-images` bucket'ı (A2.3'te oluşturuldu).
- Dev projesinin "Project ref" değeri. Supabase panelinde: sol alttaki **Project Settings** → **General** → **Project ID**. Aşağıda `<PROJE_REF>` yazan yere bunu koy.

## 1. Cloudflare'de R2 API jetonu oluştur

Bu jeton yalnız dev bucket'ına dosya yazıp okuyabilir; başka bir şeye yetkisi olmaz. A4.1 yükleme betiğinin jetonundan ayrı bir jeton açman önerilir (birini iptal edince öteki çalışmaya devam eder).

1. https://dash.cloudflare.com adresine gir, hesabını seç.
2. Sol menüde **R2 Object Storage** → **Overview**'a tıkla.
3. Sağ taraftaki **Account details** kutusunda **Account ID** yazar. Bunu bir kenara not et (bu değer gizli değildir ama yine de sohbete yapıştırma).
4. Aynı kutuda **API Tokens** yanındaki **Manage** (ya da sayfanın sağ üstündeki **{} API** → **Manage API tokens**) bağlantısına tıkla.
5. **Create Account API token** düğmesine bas (ekranda "Create API token" olarak da görünebilir).
6. Formu şöyle doldur:
   - **Token name:** `histoguessr-dev-admin-upload`
   - **Permissions:** **Object Read & Write**
   - **Specify bucket(s):** **Apply to specific buckets only** → listeden `histoguessr-dev-images` seç
   - **TTL:** istersen bir bitiş tarihi ver (ör. 1 yıl); boş bırakırsan süresizdir.
   - **Client IP Address Filtering:** boş bırak (Supabase'in IP'leri sabit değil).
7. **Create API Token**'a bas. Açılan sayfada **Access Key ID** ve **Secret Access Key** görünür. **Secret Access Key yalnızca bir kez gösterilir.** Sayfayı kapatmadan 2. adıma geç ve değerleri doğrudan `.env.dev` dosyasına yapıştır.

## 2. `.env.dev` dosyasını doldur

```powershell
Copy-Item supabase\functions\env.dev.template supabase\functions\.env.dev
```
Şablonu `.env.dev` adıyla kopyalar (şablon boştur, git'te durur).

```powershell
git check-ignore -v supabase\functions\.env.dev
```
Dosyanın git tarafından yok sayıldığını doğrular; çıktıda `.gitignore:3:.env.*` görmelisin. Çıktı BOŞSA dur ve devam etme.

```powershell
notepad supabase\functions\.env.dev
```
Dosyayı Not Defteri'nde açar. Şu satırları doldur, kaydet, kapat:

- `R2_ACCOUNT_ID=` → 1.3'teki Account ID
- `R2_ACCESS_KEY_ID=` → 1.7'deki Access Key ID
- `R2_SECRET_ACCESS_KEY=` → 1.7'deki Secret Access Key
- `R2_BUCKET=histoguessr-dev-images` (şablonda hazır)
- `UPLOAD_ALLOWED_ORIGINS=http://localhost:5000` (şablonda hazır; sondaki `/` OLMADAN, port dahil tam eşleşme)

Eşittir işaretinin iki yanında boşluk ve tırnak kullanma.

## 3. Sırları Supabase'e yükle

```powershell
supabase secrets set --env-file supabase\functions\.env.dev --project-ref <PROJE_REF>
```
Dosyadaki beş değeri Supabase'in sır deposuna yükler (değerleri ekrana yazmaz).

```powershell
supabase secrets list --project-ref <PROJE_REF>
```
Yüklü sırların ADLARINI ve özet (digest) değerlerini listeler; değerlerin kendisini göstermez. Listede `R2_ACCOUNT_ID`, `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY`, `R2_BUCKET`, `UPLOAD_ALLOWED_ORIGINS` olmalı. (`SUPABASE_URL`, `SUPABASE_ANON_KEY` gibi Supabase'in kendi değişkenleri de görünebilir; onlara dokunma.)

Panelden kontrol: Supabase → sol menü **Edge Functions** → **Secrets** sekmesi. Aynı adları görmelisin.

## 4. Fonksiyonu dağıt

```powershell
supabase functions deploy admin-upload --project-ref <PROJE_REF> --use-api
```
`supabase/functions/admin-upload/` klasörünü (ve kullandığı `_shared` dosyalarını) paketleyip dev projesine yükler. `--use-api` paketlemeyi Supabase'in sunucusunda yapar; bu projede Docker kullanılmadığı için gerekir. Ayarlar `supabase/config.toml`'daki `[functions.admin-upload]` bölümünden okunur (`verify_jwt = true`).

Panelden kontrol: **Edge Functions** → **Functions** listesinde `admin-upload` görünür. Üstüne tıklayınca **Details** sekmesinde "Enforce JWT verification" (JWT doğrulaması) açık görünmeli; **Logs** sekmesi fonksiyon günlüğüdür (yalnız olay adı, hata kodu ve upload id yazar).

Bağımlılıklar `supabase/functions/admin-upload/deno.json` içinde tam sürüme sabitlidir: `aws4fetch@1.0.20` (MIT), `@supabase/supabase-js@2.119.0` (MIT); `@std/assert@1.0.13` (MIT) yalnız testler içindir.

### 4b. Silme için ikinci fonksiyon (A8.5): `admin-file-cleanup`

Taslak görseller panelden kalıcı silinince veritabanı satırı hemen gider; R2'deki iki dosya (`full/<anahtar>`, `thumb/<anahtar>`) ise bu fonksiyonla kaldırılır. Anahtarlar silme işlemiyle aynı işlemde veritabanındaki bir kuyruğa yazılır, fonksiyon kuyruğu (çağıranın admin + aal2 oturumuyla) okuyup R2'den siler ve silinenleri kuyruktan düşer. İstemci hiçbir anahtar göndermez.

```powershell
supabase functions deploy admin-file-cleanup --project-ref <PROJE_REF> --use-api
```
- **Yeni sır gerekmez:** `admin-upload` ile aynı sırları kullanır (`R2_*`, `UPLOAD_ALLOWED_ORIGINS`).
- **R2 jetonu silme izni:** 1. adımdaki jeton "Object Read & Write"dır; Cloudflare bu izne nesne silmeyi de dahil eder (belgelerinden doğrulanmalı, burada denenemedi). İlk silmeden sonra panelde (R2 → bucket → Objects) o görselin `full/` ve `thumb/` dosyalarının gittiğini kontrol et. Gitmediyse: **Edge Functions → admin-file-cleanup → Logs** (yalnız `cleanup_done` sayıları ve hata kodu yazar) ve jetonun yetkisi.
- Fonksiyon dağıtılmamışsa ya da R2 hatası verirse veritabanı silmesi yine geçerlidir; anahtarlar kuyrukta bekler ve bir sonraki silmede (ya da fonksiyonun herhangi bir çağrısında) yeniden denenir. Kuyruğun boyutu silme yanıtındaki `cleanup_pending` değeridir; elle bakmak için SQL Editor: `select count(*) from private.file_cleanup_queue;`.
- En kötü durumda kalan dosyalar için eski öksüz temizleme betiği (aşağıdaki "Öksüz dosya temizliği") hâlâ geçerlidir.

## 5. Uçtan uca dene (geliştirici sayfası)

Bu deneme gerçek dev bucket'ına bir dosya yazar ve dev veritabanına bir yükleme kaydı ekler (görsel kaydı oluşturmaz).

```powershell
cd app
flutter run -d chrome --web-port=5000 --dart-define-from-file=config/dev.local.json --dart-define=DEV_PAGE=upload
```
Uygulamayı 5000 portunda, yükleme geliştirici sayfasıyla açar (bu sayfa yalnız bu `DEV_PAGE` ayarıyla derlenir; normal derlemede yoktur).

1. Açılan Chrome'da adres çubuğuna `http://localhost:5000/giris?donus=/admin` yaz, yönetici hesabınla giriş yap ve iki adımlı doğrulama kodunu gir.
2. Adres çubuğuna `http://localhost:5000/` yaz. "Görsel yükleme (dev, A8.3b)" sayfası açılır.
3. **Durumu oku** → `admin=true … aal=aal2 (yükleme yapılabilir)` görmelisin.
4. **Dosya seç ve yükle** → uzun kenarı en az 1000 px olan bir JPEG seç. Birkaç saniye sonra `upload_id`, `storage_key`, boyut ve küçük önizleme görünür.
5. Cloudflare → R2 → `histoguessr-dev-images` → **Objects**: `full/<storage_key>` ve `thumb/<storage_key>` görünmeli; dosyaya tıklayınca **Content-Type** `image/webp`.
6. Supabase → **SQL Editor**'de (salt okunur):
   ```sql
   select id, storage_key, width, height, bytes_full, bytes_thumb,
          completed_at is not null as tamamlandi, used_at
   from private.image_uploads
   order by created_at desc
   limit 3;
   ```
   En üstteki satırda `tamamlandi = true`, `used_at` boş olmalı (görsel kaydı A8.3c formunda oluşturulacak; bu satır 24 saat sonra süresi dolmuş sayılır).

İsteğe bağlı olumsuz denemeler: uzun kenarı 1000 px'ten küçük bir görsel → "Görsel çok küçük"; Safari'de → "Bu tarayıcı WebP üretemiyor"; çıkış yapıp misafir olarak → "Bu işlem için yönetici olarak giriş yapmalısın".

## Sorun giderme

**Her istek 401 "Invalid JWT" ile dönüyor (sayfada "Oturum doğrulanamadı (401)").**
Belirti: fonksiyonun **Logs** sekmesinde hiç kayıt yok (istek ağ geçidinde reddedildi), tarayıcının ağ sekmesinde yanıt `{"code":401,"message":"Invalid JWT"}`. Neden: projede yeni JWT imzalama anahtarları (asimetrik) kullanılıyorsa Supabase ağ geçidinin eski JWT doğrulaması jetonu tanımayabilir. Çözüm:
1. `supabase/config.toml` içinde `[functions.admin-upload]` altındaki `verify_jwt = true` satırını `verify_jwt = false` yap.
2. 4. adımdaki dağıtım komutunu yeniden çalıştır.
Bu güvenlidir: asıl yetki fonksiyonun içinde, gövde okunmadan önce `admin_reserve_upload()` ile senin JWT'nle yapılır (PostgREST jetonu doğrular; admin + aal2 değilsen istek orada biter). Önce yeniden giriş yapmayı dene; jetonun süresi dolmuş da olabilir.

**Tarayıcı konsolunda CORS hatası, sayfada "Bağlantı kurulamadı".**
`UPLOAD_ALLOWED_ORIGINS` adres çubuğundaki adresle birebir aynı olmalı (`http://localhost:5000`, `https` değil, sonda `/` yok, port aynı). `.env.dev`'i düzelt, 3. adımı tekrarla; birkaç saniye bekle, olmazsa 4. adımı da tekrarla. Uygulamayı başka portta açtıysan `--web-port=5000` ekle.

**"Yükleme servisi bulunamadı".** Fonksiyon dağıtılmamış ya da adı farklı: 4. adım.

**"Görsel yüklenemedi" ve Logs'ta `misconfigured`.** Günlük, eksik sırrın ADINI yazar (`missing=R2_BUCKET` gibi). 2–3. adımları kontrol et.

**"Dosya depoya yazılamadı" (`storage_failed`).** R2 jetonu yanlış, süresi dolmuş, başka bucket'a bağlı ya da bucket adı hatalı. 1. adımdaki izinleri kontrol et, gerekirse yeni jeton oluşturup 2–3. adımları tekrarla.

**"Çok fazla açık yükleme var" (`too_many_uploads`).**
Bilinen risk: fonksiyon yetki kontrolünden sonra bir dosyayı reddederse (geçersiz dosya, depo hatası) rezervasyon kaydı **24 saat açık kalır**. Admin başına en çok **200 açık** (kullanılmamış ve süresi dolmamış) ve saatte **1000** rezervasyon sınırı vardır; arka arkaya başarısız denemeler bu sınırı doldurabilir. Tamamlanmış ama bir görsele bağlanmamış yüklemeler de 24 saat dolana kadar sayılır. Temizlemek için Supabase → **SQL Editor**:

1. Önce salt okunur olarak kendi açık rezervasyonlarını gör (`<ADMIN_EPOSTA>` yerine kendi adresini yaz):
   ```sql
   select u.id, u.storage_key, u.created_at, u.expires_at,
          u.completed_at, u.used_at
   from private.image_uploads u
   where u.created_by = (select id from auth.users where email = '<ADMIN_EPOSTA>')
     and u.used_at is null
     and u.expires_at > now()
   order by u.created_at desc;
   ```
2. Sonra YALNIZ kendi **tamamlanmamış ve kullanılmamış** rezervasyonlarını sil (tamamlanmış ya da bir görsele bağlanmış kayıtlara dokunmaz; bu kayıtların R2'de dosyası ya yoktur ya da öksüz temizliğinde silinir):
   ```sql
   delete from private.image_uploads u
   where u.created_by = (select id from auth.users where email = '<ADMIN_EPOSTA>')
     and u.completed_at is null
     and u.used_at is null;
   ```
   Denetim kaydı (`private.admin_audit`) değişmez. Hâlâ sınırdaysan kalan açık kayıtlar tamamlanmış yüklemelerdir: 24 saat içinde kendiliğinden düşer.

**"Bu görsel zaten havuzda var" (`duplicate_image`).** Aynı dosya (bayt bayt aynı WebP) daha önce bir görsele bağlanmış. Bu durumda R2'ye yazılan iki dosya öksüz kalır; öksüz temizliğiyle silinir.

## Öksüz dosya temizliği (ara sıra)

Başarısız ya da yarıda kalan yüklemeler R2'de dosya bırakabilir. `content/tools/upload/r2_orphans.py` bunları bulur; varsayılan olarak yalnız listeler.

1. SQL Editor'de saklanacak anahtarları al (salt okunur):
   ```sql
   select storage_key from public.images
   union
   select storage_key from private.image_uploads
   where used_at is null and expires_at > now()
   order by 1;
   ```
   Sonuç tablosunun sağ üstündeki **Export** → **Download CSV** ile indir ve `content\_local\r2-keep.csv` olarak kaydet (`content\_local` git'e girmez).
2. R2 kimlik bilgilerini yalnız bu PowerShell penceresi için ortam değişkenine yükle (A4.1 betiğindeki gibi; değerleri yazdırmaz):
   ```powershell
   Get-Content supabase\functions\.env.dev | Where-Object { $_ -match '^R2_[A-Z_]+=' } | ForEach-Object { $n, $v = $_ -split '=', 2; Set-Item -Path "Env:$n" -Value $v }
   ```
   `.env.dev`'deki `R2_` satırlarını bu pencerenin ortamına koyar (pencere kapanınca silinir). Bu jeton yalnız dev bucket'ına yetkilidir; betik de yalnız o bucket'ta çalışır.
3. Listele:
   ```powershell
   .venv\Scripts\python content\tools\upload\r2_orphans.py --keys content\_local\r2-keep.csv
   ```
   Saklanacak anahtar sayısını, R2'deki nesne sayısını ve 48 saatten eski öksüzleri listeler; hiçbir şey silmez.
4. Liste doğruysa sil:
   ```powershell
   .venv\Scripts\python content\tools\upload\r2_orphans.py --keys content\_local\r2-keep.csv --delete
   ```
   Yalnız listede görünen öksüzleri siler (en çok 200; fazlası için `--max-delete`).

Güvenlik kuralları: anahtar dosyası 1 saatten eskiyse ya da boşsa betik çalışmaz; 25 saatten genç nesnelere dokunmaz; adı `full|thumb/<32 hex>.<uzantı>` biçiminde olmayan nesneleri yalnız raporlar.

## Jeton yenileme (yılda bir ya da sızma şüphesinde)

1. Cloudflare → R2 → **Manage API tokens** → yeni jeton oluştur (1. adım).
2. `.env.dev`'deki iki anahtarı yenileriyle değiştir, 3. adımı çalıştır.
3. Uçtan uca denemeyi (5. adım) tekrarla.
4. Cloudflare'de eski jetonun yanındaki **⋯** → **Delete**.

## Doğrulanmış R2 davranışı

`PutObject`'te `If-None-Match: *` desteklenir ve atomiktir; nesne zaten varsa `412 PreconditionFailed` döner (Cloudflare belgeleri: https://developers.cloudflare.com/r2/api/s3/api/ "Conditional Operations", https://developers.cloudflare.com/r2/reference/consistency/ "create-once"). Fonksiyon 412'yi `key_conflict` olarak bildirir; anahtar veritabanında 128 bit rastgele üretildiği için pratikte görülmez.
