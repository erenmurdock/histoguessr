# Görsel yükleme betiği (A4.1)

CSV + ham görsellerden full/thumb WebP üretir (metadata'sız), R2'ye yükler ve veritabanı için tek-işlemlik bir SQL dosyası yazar. **Veritabanına bağlanmaz**; SQL'i SQL Editor'de siz çalıştırırsınız. Admin paneli (A8) ileride düzenleme/onay için gelecek.

## Kurulum (bir kez, proje kökünde, PowerShell)

```powershell
python -m venv .venv
.\.venv\Scripts\python -m pip install --no-cache-dir -r content\tools\upload\requirements.txt
```

`.venv` git'e girmez.

## Girdi (git dışı: `content/_local/`)

- `content/_local/inbox/` içine görselleri (JPEG/PNG/WebP...) ve `images.csv` dosyasını koyun. HEIC desteklenmez, önce JPEG/PNG'ye çevirin.
- CSV şablonu: `images.template.csv` (sütunlar ve örnek satır). `file` sütunu görselin inbox'taki adıdır; ad storage_key'e girmez.
- Kurallar veritabanı kısıtlarıyla aynıdır:
  - `kind`: `real` | `ai`; `era_id` / `region_id`: veritabanındaki kimlikler; `country_code`: iki büyük harf (TR ise bölge `turkey` olmalı).
  - Yıllar astronomik (MÖ 1 = 0, MÖ 500 = -499), `year_min <= year_max`; `acceptance_radius_km` > 0 ve ≤ 5000.
  - `real`: `source_url`, `author`, `license` zorunlu. `ai`: `ai_model`, `ai_prompt`, `ai_generated_on` (YYYY-MM-DD) zorunlu ve üç `ai_check_*` sütunu `true` olmalı (görsel `published` yazılır).
  - Her görsel için 3 ipucu (tr + en başlık ve gövde; başlık ≤ 80, gövde ≤ 500 karakter).
  - Lisans beyaz listesi: `Public Domain`, `CC0`, `CC BY <sürüm>`, `CC BY-SA <sürüm>`. NC/ND içeren ya da tanınmayan lisans reddedilir.
- Uzun kenar < 1000 px reddedilir; 1000–1600 px uyarı verir (büyütülmez); > 1600 px 1600'e küçültülür. Thumb: uzun kenar 480 px.
- Renk: EXIF yönü uygulanır; sRGB olmayan ICC profili önce sRGB'ye dönüştürülür, sonra profil atılır; gri tonlamalı görseller RGB'ye çevrilir. Çıktıda EXIF/GPS/ICC/XMP bulunmaz (doğrulanır).

## Sıra

1. **Dry-run** (anahtar gerekmez; yükleme ve SQL yok):

   ```powershell
   .\.venv\Scripts\python content\tools\upload\histo_upload.py --dry-run
   ```

   Satır bazlı red nedenlerini ve uyarıları okuyun, düzeltin.

2. **Anahtarları yalnızca bu oturum için verin** (dosyaya yazılmaz, yazdırılmaz):

   ```powershell
   $env:R2_ACCOUNT_ID = Read-Host "R2_ACCOUNT_ID"
   $env:R2_BUCKET = Read-Host "R2_BUCKET"
   $env:R2_ACCESS_KEY_ID = Read-Host "R2_ACCESS_KEY_ID"
   $s = Read-Host "R2_SECRET_ACCESS_KEY" -AsSecureString
   $env:R2_SECRET_ACCESS_KEY = [System.Net.NetworkCredential]::new("", $s).Password
   ```

3. **Gerçek çalıştırma**:

   ```powershell
   .\.venv\Scripts\python content\tools\upload\histo_upload.py
   ```

   Yüklenen orijinaller `content/_local/originals/` altına taşınır. Kayıt: `content/_local/out/manifest.json` (aynı dosya ikinci kez yüklenmez; SHA-256 ile eşlenir).

4. **SQL Editor**: özetteki `content/_local/out/images_<zaman>.sql` dosyasının tamamını yapıştırıp çalıştırın. Tek `begin/commit` içindedir; ipucu/cevap kuralı tutmazsa hepsi geri alınır. Dosya GİZLİ cevapları içerir, paylaşmayın/commit etmeyin.

5. Oturum bitince anahtarları temizleyin:

   ```powershell
   Remove-Item Env:R2_ACCOUNT_ID, Env:R2_BUCKET, Env:R2_ACCESS_KEY_ID, Env:R2_SECRET_ACCESS_KEY
   ```

SQL'i çalıştırmayı unutursanız bir sonraki çalıştırma, henüz bir SQL dosyasına girmemiş yüklenmiş görselleri de yeni dosyaya ekler. Bir SQL dosyası çalıştırıldıktan sonra tekrar çalıştırılmamalıdır (storage_key benzersiz olduğundan zaten hata verir).

## Mevcut görselin dosyasını değiştirme (A4.2)

Yüklenmiş bir görseli (ör. kırpılmış hâliyle) AYNI storage_key ile yeniden yükler: `full/` ve `thumb/` nesneleri üzerine yazılır, yeni satır ya da cevap verisi yoktur. Görsel `manifest.json`'daki `source_name` ile bulunur; kaynak varsayılan olarak `content/_local/originals/<ad>`.

```powershell
# tek görsel, kırpma kutusu komut satırından (sol,üst,sağ,alt; sağ/alt dahil değil; EXIF yönü uygulanmış pikseller)
.\.venv\Scripts\python content\tools\upload\histo_upload.py --replace 16_kahire.jpg --crop 18,15,1010,768 --dry-run
# birden çok görsel: CSV sütunları name,crop[,file]
.\.venv\Scripts\python content\tools\upload\histo_upload.py --replace-csv content\_local\out\crops\replace.csv --dry-run
```

- `--min-edge N`: uzun kenar alt sınırı (varsayılan 1000); kırpma sonrası küçülen görseller için.
- Gerçek çalıştırmada nesne önce `head_object` ile doğrulanır (yoksa oluşturulmaz). Kırpma boyutu değiştirirse `images.width/height` eskir: betik `out/replace_dims_<zaman>.sql` (yalnızca `update images set width, height`) yazar; çalıştırmak isteğe bağlıdır.
- Nesneler `immutable` önbellek başlığıyla yüklendiğinden, aynı adresi önbelleğe almış tarayıcı/CDN eski görseli gösterebilir (gerekirse Cloudflare'de purge).

## Öksüz R2 dosyaları (A8.3b, `r2_orphans.py`)

Panel yüklemesi (`admin-upload` Edge Function) yarıda kalırsa R2'de hiçbir kayda bağlı olmayan `full/`/`thumb/` dosyaları kalabilir. `r2_orphans.py` SQL Editor'den indirilen "saklanacak anahtarlar" listesine göre 48 saatten eski öksüzleri listeler, yalnız `--delete` ile siler. Adım adım: `docs/ops/a8_3_upload_setup.md`, "Öksüz dosya temizliği". Kimlik bilgileri bu betikteki gibi yalnız ortam değişkenlerinden.

## Testler (ağsız)

```powershell
cd content\tools\upload
..\..\..\.venv\Scripts\python -m unittest -v
```
