# A10.3d – Dev'den canlıya içerik taşıma

Dev'deki yayındaki görseller canlıya taşınır. Dosyalar dev R2 bucket'ından canlı bucket'a AYNI anahtarla kopyalanır, kayıtlar (`images`, `image_answers`, `image_hints`) tek işlemlik bir SQL betiğiyle canlıya yazılır. Bu, `docs/ops/a10_3_canli_kurulum.md` "A10.3d" bölümündeki Seçenek A'dır.

Her adımı sen uygularsın; Claude kopyalama yapmaz, SQL çalıştırmaz. Komutlar PowerShell'de, proje kökünde (`c:\dev\histoguessr`) çalışır. Her adımın sonunda **Nasıl doğrularım** var: tutmuyorsa sonraki adıma geçme.

Araçlar `content/tools/migrate/` klasöründe:

| Dosya | Ne yapar |
|---|---|
| `sql/a10_3d_dev_count.sql` | Dev: kaç görsel taşınacak (yalnız sayı) |
| `sql/a10_3d_dev_export.sql` | Dev: taşınacakları tek satırlık JSON olarak verir (**GİZLİ** cevaplar) |
| `build_import.py` | Yerel: dışa aktarmadan içe aktarma SQL'ini, anahtar listesini ve geri alma SQL'ini üretir |
| `r2_copy.py` | Yerel: R2 dosyalarını kopyalar ve doğrular (kuru çalışma varsayılan) |
| `sql/a10_3d_prod_verify.sql` | Canlı: sayım ve bütünlük (yalnız sayı) |
| `sql/a10_3d_prod_keys.sql` | Canlı: yayındaki görsellerin anahtarları (`r2_copy.py --verify` için) |

**Değişmez kural:** gizli cevaplar (yıl, koordinat, yarıçap, ipucu, hikâye, AI prompt, iç başlık) yalnız `content/_local/out/` içindeki git dışı dosyalarda ve SQL Editor'de bulunur. Hiçbir terminal çıktısına, log'a, commit'e, sohbete, issue'ya girmez. Betikler ekrana yalnız sayı, dosya adı ve opak depolama anahtarı basar. Claude bu dosyaları okumaz; içeriklerini kimseye yapıştırma.

**Sıra önemlidir: önce R2, sonra SQL.** Kayıt olup dosya yoksa oyuncu kırık görsel görür. Dosya olup kayıt yoksa zararı yoktur (dosya görünmez).

---

## 0. Ön koşullar

- Canlıda tüm migration'lar uygulandı (A10.3 runbook 3–4). Dönem ve bölge listeleri migration'la gelir; betik bunları ayrıca denetler.
- `.venv` hazır (`boto3` 1.44.3, `content/tools/upload/requirements.txt`).
- PostgreSQL 18 istemci araçları (`C:\Program Files\PostgreSQL\18\bin`). Yalnız psql yedek yolu ve 4b yedeği için gerekir.
- Çıktı klasörü git dışında mı:
  ```powershell
  New-Item -ItemType Directory -Force content\_local\out | Out-Null
  git check-ignore -v content\_local\out\a10_3d_export.csv
  ```
  Çıktı `.gitignore:…:content/_local/` olmalı. BOŞSA dur.
- Sırları komut geçmişine düşürmeden ortam değişkenine almak için bu yardımcıyı PowerShell oturumuna yapıştır. Girdiğin değer ekranda görünmez ve PSReadLine geçmişine yazılmaz:
  ```powershell
  function Set-SecretEnv([string]$Name) {
    $s = Read-Host -AsSecureString $Name
    $b = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($s)
    try { Set-Item "Env:$Name" ([Runtime.InteropServices.Marshal]::PtrToStringBSTR($b)) }
    finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($b) }
  }
  ```

---

## 1. R2 jetonları

İki AYRI jeton kullanılır. `r2_copy.py` aynı jeton iki tarafta da kullanılırsa çalışmayı reddeder.

**Dev, salt-okur (yeni):** Cloudflare → **R2 → Manage API tokens → Create Account API token**:
- ad `histoguessr-dev-read-a10-3d`
- izin **Object Read only**
- **Specify bucket(s):** yalnız `histoguessr-dev-images`
- TTL: kısa tut (ör. 1 gün), IP filtresi boş

Access Key ID ve Secret Access Key yalnız 2. adımda `Set-SecretEnv`'e girer. Sayfayı kapatınca secret bir daha gösterilmez; kaybedersen jetonu silip yenisini oluştur.

**Canlı (mevcut):** `histoguessr-prod-upload-2`: **Object Read & Write**, yalnız `histoguessr-prod-images`. Bu, `admin-upload` / `admin-file-cleanup` Edge Function'larının kullandığı jetondur; değerleri `supabase\functions\.env.prod`'da (8. adım) ya da şifre yöneticinde durur. Yeni jeton gerekmez. Jetonun değerini dosyadan kopyalayıp yapıştırırken dosyayı ekrana yazdırma (Not Defteri'nde aç, kopyala).

**Account ID:** R2 genel bakış sayfasının sağında (iki bucket aynı hesapta).

**Nasıl doğrularım:** R2 → Manage API tokens listesinde `histoguessr-dev-read-a10-3d` "Object Read" ve tek bucket ile görünür.

---

## 2. Ortam değişkenleri

```powershell
Set-SecretEnv R2_ACCOUNT_ID
Set-SecretEnv SRC_R2_ACCESS_KEY_ID          # dev salt-okur jeton
Set-SecretEnv SRC_R2_SECRET_ACCESS_KEY
$env:SRC_R2_BUCKET = 'histoguessr-dev-images'
Set-SecretEnv DST_R2_ACCESS_KEY_ID          # histoguessr-prod-upload-2
Set-SecretEnv DST_R2_SECRET_ACCESS_KEY
$env:DST_R2_BUCKET = 'histoguessr-prod-images'
```
Değişkenler yalnız bu PowerShell penceresinde yaşar. Bucket adları gizli değildir.

**Nasıl doğrularım:** `'R2_ACCOUNT_ID','SRC_R2_ACCESS_KEY_ID','SRC_R2_SECRET_ACCESS_KEY','DST_R2_ACCESS_KEY_ID','DST_R2_SECRET_ACCESS_KEY' | ForEach-Object { "$_ = " + [bool](Get-Item "Env:$_" -ErrorAction SilentlyContinue) }` her satırda `True` yazar. Değerleri ekrana YAZDIRMA (`$env:...` yazıp Enter'a basma).

---

## 3. Dev'den dışa aktarma

1. Dev projesinin **SQL Editor**'ünde `content/tools/migrate/sql/a10_3d_dev_count.sql`'in içeriğini çalıştır. `to_move` sayısını not et (ör. `101`). Diğer sütunlar atlananları gösterir: dev seed (A3.4) ve yayında olmayan/arşivli görseller.
2. Aynı yerde `sql/a10_3d_dev_export.sql`'i çalıştır. Sonuç TEK satır, TEK sütundur (`export`). Hücreyi açıp okuma; sonuç alanındaki **Export → Download CSV** ile indir.
3. İndirilen dosyayı taşı:
   ```powershell
   Move-Item "$HOME\Downloads\<indirilen dosya>.csv" content\_local\out\a10_3d_export.csv
   ```
   İndirilenler klasöründe kopya kalmadığından emin ol. Tarayıcının "son indirilenler" listesinden de kaldırabilirsin.

**Nasıl doğrularım:** `Get-Item content\_local\out\a10_3d_export.csv | Select-Object Name, Length` boş değil (101 görselde birkaç yüz KB).

---

## 4. İçe aktarma SQL'ini üretme

```powershell
.venv\Scripts\python content\tools\migrate\build_import.py --export content\_local\out\a10_3d_export.csv --expect 101
```
`--expect` 3.1'deki `to_move` sayısıdır. Betik dosyayı denetler: biçim, sayı, sütun kümesi şemayla birebir mi, her görsel yayında + arşivsiz + seed değil mi, cevap var mı, tam 3 ipucu var mı, anahtar biçimi doğru mu, tekrar var mı. Ardından `content\_local\out\`'a üç dosya yazar:
- `a10_3d_import.sql`: **GİZLİ**, canlıda çalıştırılacak tek `begin … commit` betiği.
- `a10_3d_keys.txt`: depolama anahtarları (opak, gizli değil).
- `a10_3d_rollback.sql`: geri alma (yalnız görsel kimlikleri).

Dosyalar zaten varsa betik durur; bilerek yeniden üretmek için `--force` ekle.

**Nasıl doğrularım:** çıktı `Dışa aktarma geçerli: 101 görsel (real …, ai …), 303 ipucu.` ve üç dosya adı. `HATA: görsel #N: '<alan>' …` çıkarsa dur: mesaj yalnız sıra numarası ve alan adı içerir. Dev'de o görseli düzelt ya da yayından al, 3. adımı yenile. "Şema değişmiş" hatası betiğin güncellenmesi gerektiği anlamına gelir.

---

## 5. R2 dosyalarını kopyalama

```powershell
.venv\Scripts\python content\tools\migrate\r2_copy.py --keys content\_local\out\a10_3d_keys.txt
```
**Kuru çalışmadır** (varsayılan): iki bucket'ta HEAD isteği atar ve planı yazar, hiçbir şeyi değiştirmez. Beklenen çıktı: `Kopyalanacak: 202  hedefte var: 0  kaynakta yok: 0` (101 görsel × full + thumb). "kaynakta yok" > 0 ise dur: o anahtarlar dev bucket'ında yok, önce nedenini bul.

```powershell
.venv\Scripts\python content\tools\migrate\r2_copy.py --keys content\_local\out\a10_3d_keys.txt --copy
```
Her nesne için şunları yapar:
- Kaynaktan indirir, SHA-256'sını alır.
- Canlıya `If-None-Match: *` ile yükler, yani var olanın üzerine asla yazmaz. Content-Type ve Cache-Control kaynaktakiyle aynı kalır.
- Canlıdan geri indirir, SHA-256'yı ve başlıkları karşılaştırır.

Canlıda zaten olan nesneyi iki taraftan indirip karşılaştırır: "zaten var, aynı" atlanır, "zaten var, FARKLI" hata sayılır ve üzerine yazılmaz.

```powershell
.venv\Scripts\python content\tools\migrate\r2_copy.py --keys content\_local\out\a10_3d_keys.txt
```
Yeniden kuru çalışma.

**Nasıl doğrularım:**
- `--copy` sonu: `Kopyalandı (SHA-256 doğrulandı): 202  zaten var, aynı: 0`, ardından `Zaten var, FARKLI: 0  kaynakta yok: 0  doğrulama başarısız: 0  hata: 0` ve `Tamam: …`. Çıkış kodu 0 (`$LASTEXITCODE`).
- Son kuru çalışma: `Kopyalanacak: 0  hedefte var: 202  kaynakta yok: 0`.
- Bu üç satır tutmadan 6. adıma GEÇME.

Bir uyarı olarak `başlık …` satırları görülebilir: kaynakta Content-Type `image/webp` değil ya da Cache-Control beklenen değil. Bunlar olduğu gibi kopyalanır; 7. adımdaki `--verify` bunları sorunlu sayar.

---

## 6. Canlıya içe aktarma (SQL)

### 6a. Varsayılan yol: SQL Editor

1. `notepad content\_local\out\a10_3d_import.sql` ile aç, **Ctrl+A, Ctrl+C**.
2. **Canlı** projenin SQL Editor'ünde (sol üstte proje adının `histoguessr-prod` olduğunu kontrol et) yeni bir sorgu aç, yapıştır, **Run**.
3. Başarılı olursa sonuç "Success. No rows returned" olur.
4. Sorguyu sil. SQL Editor çalıştırılan metni sol listede ("Untitled query" / PRIVATE) saklar: üç nokta → **Delete query**. Not Defteri'ni kaydetmeden kapat.

Yapıştırma yavaşsa ya da editör takılırsa (betik 300–600 KB olabilir), sekmeyi kapat ve 6b'yi kullan. Yarım yapıştırılmış metin çalıştırılırsa sorun olmaz: ya sözdizimi hatası verir ya da başlangıçtaki sayım denetimi (`staged % images, expected N`) durdurur. Tek işlem olduğu için hiçbir satır kalmaz.

### 6b. Yedek yol: psql (Session pooler)

Bağlantı bilgisi: panel → **Connect → Session pooler** (port 5432). Host'u oradan al, kullanıcı `postgres.<PROD_REF>`. Şifre adreste YOK; ortam değişkeninden okunur.

```powershell
$pgBin = 'C:\Program Files\PostgreSQL\18\bin'
$prodUrl = 'postgresql://postgres.<PROD_REF>@<SESSION_POOLER_HOST>:5432/postgres?sslmode=require'
Set-SecretEnv PGPASSWORD
& "$pgBin\psql.exe" $prodUrl -v ON_ERROR_STOP=1 -v VERBOSITY=terse --quiet -f content\_local\out\a10_3d_import.sql
Remove-Item Env:PGPASSWORD
```
- `-v ON_ERROR_STOP=1`: ilk hatada durur. İşlem tek bir `begin … commit` olduğu için hiçbir şey yazılmaz.
- `-v VERBOSITY=terse` **zorunludur**. Varsayılan ayrıntı düzeyinde psql, bir kısıt hatasında `DETAIL: Failing row contains (…)` satırını, yani **gizli cevap değerlerini** terminale basar. `terse` yalnız hata mesajını gösterir. Yerelde denendi: varsayılanda satır basılıyor, `terse` ile basılmıyor.
- Başarılı çıktı tek satırdır: `NOTICE:  a10_3d: imported 101, skipped (already present) 0`.

Not: SQL Editor hata durumunda ayrıntıyı tarayıcıda gösterebilir. Ekran görüntüsü alma, kopyalama.

### Betiğin yaptığı

İşlem tek parçadır. Sırasıyla:
1. Veriyi geçici tablolara koyar, sayıyı denetler.
2. Dönem ve bölge kimlikleri canlıda var mı bakar; yoksa durur ve eksik kimlikleri yazar.
3. **Çakışma:** aynı depolama anahtarı canlıda başka bir görseldeyse ya da aynı görsel kimliği başka bir anahtarla varsa durur, hiçbir şey eklemez.
4. **Yeniden çalıştırma:** aynı kimlik + aynı anahtarla zaten var olan görseli atlar.
5. Yeni görselleri `published` olarak ekler: `created_at`, `revision`, boyutlar ve anahtar aynen korunur. Ardından YALNIZ bu yeni görsellerin cevap ve ipucu satırlarını ekler.
6. En az bir görsel eklendiyse `private.admin_audit`'e tek bir `image.import` satırı yazar: `{images, skipped_existing, source: 'dev', tool: 'a10_3d'}`. Kimlik ve değer yazılmaz. Bu satır migration değildir.
7. `commit` anında ertelenmiş kurallar denetlenir: yayındaki her görselin cevabı ve 1, 2, 3 numaralı ipuçları olmalı. Biri eksikse TÜM işlem geri alınır.

---

## 7. Doğrulama

1. Canlı SQL Editor'de `content/tools/migrate/sql/a10_3d_prod_verify.sql`. Boş bir canlıya ilk taşımadan sonra beklenen:

   | Sütun | Beklenen |
   |---|---|
   | `images_total`, `published`, `published_complete`, `distinct_storage_keys`, `answer_rows` | 101 |
   | `published_incomplete`, `draft`, `review`, `archived` | 0 |
   | `hint_rows` | 303 |
   | `last_import` | `{"images": 101, "skipped_existing": 0, "source": "dev", "tool": "a10_3d"}` |

2. Canlı dosyaları: SQL Editor'de `sql/a10_3d_prod_keys.sql` → **Download CSV** → `content\_local\out\a10_3d_prod_keys.csv`, sonra:
   ```powershell
   .venv\Scripts\python content\tools\migrate\r2_copy.py --keys content\_local\out\a10_3d_prod_keys.csv --verify
   ```
   Yalnız `DST_*` değişkenleri gerekir. Beklenen: `Var ve doğru: 202  yok: 0  sorunlu: 0`. Bu; her yayındaki görselin `full/` ve `thumb/` dosyasının canlıda, `image/webp` ve `public, max-age=31536000, immutable` başlıklarıyla bulunduğu anlamına gelir.
3. Bir dosyayı kendi alan adından iste (anahtar dosyadaki herhangi bir satır):
   ```powershell
   curl.exe -sI -H 'Origin: https://pastpin.app' https://img.pastpin.app/thumb/<storage_key>
   ```
   `200`, `content-type: image/webp`, `access-control-allow-origin: https://pastpin.app`.
4. Sitede (`https://pastpin.app/oyna`) birkaç serbest oyun: görseller yüklenir, tur sonucu cevap ve hikâye gösterir. `/gunluk`: günün seti ilk istekte otomatik oluşur (≥ 5 yayında görsel). Admin panelinde `/admin` havuz sayacı "Yayında 101"; bir görseli açınca (`admin_get_image`) cevap, ipuçları ve hikâye dolu görünür.

---

## 8. Sonrası

1. **Yedek:** A10.3 runbook 4b (taşımadan sonra yedek alınması orada zaten istenir).
2. **Dosyaları sil:**
   ```powershell
   Remove-Item content\_local\out\a10_3d_export.csv, content\_local\out\a10_3d_import.sql, content\_local\out\a10_3d_keys.txt, content\_local\out\a10_3d_prod_keys.csv
   ```
   `a10_3d_rollback.sql` yalnız kimlik içerir. Beta açılana kadar saklayabilirsin, sonra sil. İndirilenler klasörünü ve çöp kutusunu da kontrol et.
3. **SQL Editor geçmişi:** canlıda içe aktarma sorgusu silindi mi (6a.4) bak. Dev'deki dışa aktarma sorgusu metni gizli değildir, ama sonucu öyledir; sorguyu kaydettiysen silebilirsin.
4. **Jetonlar:** dev salt-okur jetonu `histoguessr-dev-read-a10-3d`'yi R2 → Manage API tokens'tan **sil**. Canlı jeton (`histoguessr-prod-upload-2`) Edge Function'larda kullanılmaya devam eder; DOKUNMA.
5. **Ortam değişkenleri:** PowerShell penceresini kapat ya da:
   ```powershell
   Remove-Item Env:R2_ACCOUNT_ID, Env:SRC_R2_ACCESS_KEY_ID, Env:SRC_R2_SECRET_ACCESS_KEY, Env:SRC_R2_BUCKET, Env:DST_R2_ACCESS_KEY_ID, Env:DST_R2_SECRET_ACCESS_KEY, Env:DST_R2_BUCKET
   ```

---

## Kısmi hata: ne olur, ne yapılır

| Durum | Sonuç | Yapılacak |
|---|---|---|
| `r2_copy --copy` bazı nesnelerde `hata` / `doğrulama başarısız` | Diğer nesneler kopyalandı. Başarısız olan ya hiç yazılmadı ya da canlıda kaldı (silinmez). | Nedeni gider (ağ, jeton izni), `--copy`'yi yeniden çalıştır: kopyalananlar "zaten var, aynı" atlanır. "doğrulama başarısız" kalırsa canlıdaki o nesneyi R2 panelinden sil ve tekrar dene. |
| `zaten var, FARKLI` | Canlıda aynı adlı ama farklı içerikli dosya var; üzerine yazılmadı. | Anahtarlar rastgele 128 bit olduğu için olağan değildir: canlıdaki dosyanın kaynağını araştır. Çözmeden SQL'i çalıştırma. |
| `kaynakta yok` | Dev'de kayıt var ama dosya yok. | O görsel dev'de de kırık: dev'de yayından al ya da dosyayı yeniden yükle, 3–4. adımları yenile. |
| SQL hatası (çakışma, bilinmeyen kimlik, eksik ipucu, kısıt) | İşlem geri alındı; canlıda HİÇBİR satır eklenmedi, audit yazılmadı. | Mesajı oku (yalnız sayı ve kimlik içerir), nedeni gider, betiği yeniden üret ve çalıştır. |
| SQL bağlantısı işlem sırasında koptu | `commit` olmadıysa hiçbir şey yazılmadı. Olduysa hepsi yazıldı. | Önce 7.1'i çalıştır. `last_import` yoksa yeniden çalıştır. Varsa iş bitmiştir (yeniden çalıştırma zaten hepsini atlar). |
| SQL ikinci kez çalıştırıldı | Var olan görseller atlanır (`imported 0, skipped N`), audit satırı yazılmaz. | Bir şey yapma. |
| Dev'e sonradan yeni görsel eklendi | | 3–7. adımları yeniden uygula: kopyalama ve içe aktarma yalnız yenileri ekler. Dev'de DEĞİŞTİRİLEN görseller canlıda GÜNCELLENMEZ (aynı kimlik atlanır); onları canlıda admin panelinden düzelt. |

---

## Geri alma

Taşınan görselleri canlıdan silmek için. Yalnız hiç oynanmamışlarsa yapılabilir.

```powershell
notepad content\_local\out\a10_3d_rollback.sql
```
Canlı SQL Editor'e yapıştırıp çalıştır, ya da 6b'deki psql komutunu `-f content\_local\out\a10_3d_rollback.sql` ile kullan.

Betiğin yaptığı:
- Taşınan görsellerden biri bile bir turda (`rounds`) ya da günlük sette (`daily_challenge_images`) kullanıldıysa durur: `in use … nothing deleted`. Günlük set, `/gunluk` ya da serbest oyun ilk açıldığında otomatik oluşur; bu yüzden geri alma pratikte yalnız site trafiği başlamadan önce mümkündür.
- Admin panelinden oluşturulmuş görsellere (`image.create` audit'i olan) dokunmaz.
- Görselleri siler (cevap ve ipuçları cascade ile gider) ve `image.import_rollback` audit satırı yazar (yalnız sayı).

**Oynanmış görseller:** silinemez (oyuncuların turları onlara bağlı). Admin panelinde görseli açıp **Taslağa al** ya da **Arşivle**: oyundan kalkar, geçmiş oyunlar bozulmaz. Bugünkü ya da gelecek günlükteki görsel yayından alınamaz (`image_in_daily`): ertesi günü bekle.

**R2 dosyaları:** geri almadan sonra canlı bucket'ta kalırlar (kimse göstermez). Temizlemek için en erken 25 saat sonra `content/tools/upload/r2_orphans.py` kullanılır: canlı jetonla, `R2_ACCOUNT_ID`, `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY`, `R2_BUCKET=histoguessr-prod-images`. Kullanım ve saklanacak anahtar sorgusu betiğin başında yazılı. Önce listele, sonra `--delete`:
```powershell
.venv\Scripts\python content\tools\upload\r2_orphans.py --keys keep.csv --min-age-hours 25
```

---

## Bilinen sınırlar

- **Yükleme kaydı yok:** taşınan görsellerin `private.image_uploads` (sha256) kaydı yok. Aynı dosya canlıda panelden yeniden yüklenirse `duplicate_image` bunu YAKALAMAZ. Aynı görsel ikinci kez eklenebilir; havuzda iç başlıkla arayarak kontrol et.
- **`image.create` audit'i yok:** A8.5 "Kalıcı olarak sil" taşınan görsellerde çalışmaz (`image_not_deletable`; zaten yayındalar). Kaldırmak için **Arşivle** kullanılır.
- Dev'de sonradan değiştirilen görseller yeniden çalıştırmada güncellenmez (aynı kimlik atlanır).
- Taşınan eski görsellerin bir kısmı 1600 px'ten küçük ya da beyaz liste dışı lisanslı olabilir (A4.1 betiğiyle eklenenler). Yayında kalırlar; ama panelden yayından alınırlarsa yeniden yayınlanamazlar (`resolution_too_low` / `license_not_allowed`).
- Günlük setler, oyunlar, kullanıcılar ve dev audit satırları taşınmaz.
- `images.created_at` ve `revision` korunur. `updated_at` ve cevap/ipucu satırlarının `created_at`'i içe aktarma anıdır.
- SQL Editor çalıştırılan metni geçmişte saklar (6a.4'te silinir). Bir hata olursa Supabase'in kendi sunucu günlüklerinde hata mesajı kalabilir; mesajlar sayı ve kimlik içerir, cevap içermez. Kısıt hatalarındaki satır ayrıntısı Postgres günlüğüne yazılabilir (Supabase'in kendi log ayarı; kontrol edilemez).
- Gerçek R2 ve gerçek Supabase ile denenmedi. Yerelde PostgreSQL 18 ile (taklit `auth`, tüm migration'lar) sahte veriyle şunlar denendi: dışa aktarma → üretim → içe aktarma → dev ile birebir aynı veri (md5); ikinci çalıştırmada atlama; çakışma, bilinmeyen dönem, eksik ipucu ve kısıt hatalarında hiç satır kalmaması; iki geri alma yolu. `r2_copy.py` sahte S3 istemcisiyle test edildi; boto3'ün `IfNoneMatch` parametresi 1.44.3'te var, R2'nin `If-None-Match: *` desteği A8.3b'de doğrulandı.
