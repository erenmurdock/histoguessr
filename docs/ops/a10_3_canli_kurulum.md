# A10.3 – Canlı ortam kurulumu (kapalı beta, pastpin.app)

Bu belge canlı ortamı (alan adı **pastpin.app**, ürün adı PastPin) adım adım kurmak içindir. Her adımı sen uygularsın; Claude deploy, push ve panel işlemi yapmaz. Her adımın sonunda **Nasıl doğrularım** satırı var: o satır tutmuyorsa sonraki adıma geçme.

Komutlar PowerShell'de, proje kökünde (`c:\dev\histoguessr`) çalıştırılır.

İlgili belgeler: `docs/ops/a8_3_upload_setup.md` (R2 jetonu, Edge Function sırları), `docs/ops/a10_6_guest_cleanup.md` (pg_cron, izleme), `docs/ops/a10_7_hardening.md` (başlıklar, CSP, Lighthouse), `supabase/tests/README.md` (kontrol betikleri ve beklenen çıktılar).

---

## 0. Ön koşullar ve "asla" listesi

Gerekenler: Supabase CLI (bu belge 3.1.0 ile yazıldı), Node.js (`npx wrangler` için), Flutter 3.47.9, `.venv` (proje kökünde), PostgreSQL 18 istemci araçları (`C:\Program Files\PostgreSQL\18\bin`, yedek için), bir şifre yöneticisi.

Asla:
- `supabase/dev_seed/` dosyalarını canlıda çalıştırma. `supabase db push`'a `--include-seed` ekleme. Global `--yes` bayrağını push'ta kullanma (onay sorusu son güvenlik ağındır).
- Canlı komutlarda bağlı projeye (link) güvenme: her canlı komut `--remote=<PROD_REF>` ile AÇIKÇA canlı projeyi adlandırır.
- Şifre, `sb_secret_…`/service_role anahtarı, R2 gizli anahtarı, Turnstile secret, Google istemci sırrı, Resend API anahtarı: hiçbiri bir dosyaya (git'teki ya da git dışı JSON'a), sohbete, komut satırı argümanına yazılmaz. Yalnız ilgili panel alanına ya da git dışı `.env.prod`'a (Edge Function sırları) girer.
- service_role anahtarı istemciye (Flutter yapılandırmasına) hiçbir zaman girmez; `tools/check_prod_config.py` bunu yakalar.
- Dev ve canlı arasında anahtar/jeton paylaşma (R2 jetonu, Turnstile widget'ı, Google istemcisi, Sentry projesi ayrı).

Bu belgede kullanılan yer tutucular: `<PROD_REF>` (canlı projenin ref'i, gizli değil), `<DEV_REF>` (dev ref'i), `<PAGES_PROJE>` (Cloudflare Pages proje adı, ör. `histoguessr`).

---

## 1. Supabase canlı projesi

1. Supabase panelinde **New project**: ad `histoguessr-prod`, bölge **Frankfurt (eu-central-1)**, plan Free (kapalı beta için; bkz. 4b'deki sınırlar).
2. Veritabanı şifresini şifre yöneticisi üretsin ve orada saklansın; başka hiçbir yere yazma.
3. **Project Settings → General → Project ID** = `<PROD_REF>`. Bunu not et (gizli değil).

**Nasıl doğrularım:** `supabase projects list` çıktısında iki proje görünür: `histoguessr-dev` (Frankfurt) ve `histoguessr-prod` (Frankfurt); `<PROD_REF>` ikincisinin REFERENCE ID'si.

---

## 2. Push ÖNCESİ panel ayarları

Migration'lar yalnız iki uzantı ister: **pg_cron** (A10.6b migration'ı yoksa anlaşılır hatayla durur) ve **pgcrypto** (`extensions.gen_random_bytes`; Supabase'de varsayılan açık).

1. **Integrations → Cron** (ya da **Database → Extensions → pg_cron**) → etkinleştir.
2. **Authentication → Sign In / Providers → Anonymous sign-ins**: açık (misafir oyunu bunun üstüne kurulu).
3. **Authentication → Multi-Factor**: TOTP açık (varsayılan açıktır; admin paneli aal2 ister).
4. CAPTCHA'yı henüz AÇMA (5. adımda, Turnstile widget'ı hazır olunca).

SQL Editor'de (canlı projede):

```sql
select extname, extnamespace::regnamespace as schema, extversion
from pg_extension where extname in ('pgcrypto', 'pg_cron') order by 1;
show cron.timezone;
```

**Nasıl doğrularım:** iki satır gelir: `pg_cron` ve `pgcrypto | extensions`. `cron.timezone` `GMT` (ya da `UTC`) olmalı; başka bir değer A10.6b migration'ını durdurur.

---

## 3. Bağlanma, ref güvenliği ve push

```powershell
$DEV = Get-Content supabase\.temp\project-ref
$PROD = '<PROD_REF>'
"dev=$DEV prod=$PROD"
```
Şu anki bağlantıyı (dev) bir değişkende tutar, canlı ref'i ikinci değişkene koyar. İkisi FARKLI olmalı.

```powershell
supabase link --project-ref $PROD
Get-Content supabase\.temp\project-ref
supabase projects list
```
Canlı projeye bağlanır (DB şifresi sorulursa yaz; `-p` ile komut satırına yazma). `project-ref` dosyası artık `$PROD`; `projects list`'te bağlı proje `●` ile işaretlidir: `histoguessr-prod` olmalı.

```powershell
supabase migration list --remote=$PROD
(Get-ChildItem supabase\migrations\*.sql).Count
```
Canlı geçmişi BOŞ olmalı (Remote sütunu boş); yereldeki migration sayısı 41.

```powershell
supabase db push --remote=$PROD --dry-run
```
Hiçbir şey uygulamaz; gönderilecek migration'ları listeler. Liste 41 dosya olmalı, ilki `20261115100000_a2_1_foundation.sql`, sonuncusu `20261221100100_a10_6b_security_assert.sql`. Seed satırı OLMAMALI.

```powershell
supabase db push --remote=$PROD
```
Tek sefer çalıştır. Onay sorusunda ekrandaki proje ref'ini `$PROD` ile karşılaştır, sonra onayla. Hata olursa DURMA noktasıdır: tekrar deneme, çıktıyı (şifre/anahtar içermez) incele.

```powershell
supabase migration list --remote=$PROD
supabase link --project-ref $DEV
Get-Content supabase\.temp\project-ref
```
Canlıda Local ve Remote sütunları birebir (41 satır). Sonra bağlantıyı dev'e geri döndürür; dosya tekrar `$DEV`.

**Nasıl doğrularım:** SQL Editor'de (canlı):

```sql
select (select count(*) from public.eras) as eras,
       (select count(*) from public.regions) as regions,
       (select count(*) from public.images) as images,
       (select count(*) from private.nickname_blocklist) as blocklist;
select jobname, schedule, active, username from cron.job;
```
Beklenen: `6 | 7 | 0 | ≥ 77`; tek iş `histoguessr-guest-cleanup | 30 0 * * * | t | postgres`.

---

## 4. Push sonrası kontroller

Canlıda kontrol betikleri SQL Editor'de çalıştırılır. Şema kontrolleri salt okunurdur. Testler tek işlemdir ve sonunda bilinçli bir hatayla her şeyi geri alır (`Intentional error: everything is rolled back.`); yine de geçici satırlar ve kilitler oluşturdukları için canlıda **yalnız beta açılmadan, gerçek kullanıcı ve içerik yokken, bir kez** çalıştırılır.

| Betik | Canlıda | Gerekçe |
|---|---|---|
| `a10_6b_schema_check.sql` | EVET | Güncel; cron işi, 28 RPC kümesi, private şema kapalı. Beklenen: `0 problem(s)` |
| `a8_5_schema_check.sql` | EVET | Güncel (28 RPC). İlk satır `00 SUMMARY … 0 problem(s)` |
| `a11_0a_schema_check.sql` | EVET | Güncel (28 RPC), blok listesi, profil yetkileri |
| `a11_1_schema_check.sql` | EVET | Güncel (28 RPC), sonuç kapısı |
| `a10_6_schema_check.sql` | EVET | Güncel (28 RPC); `09 info` pg_cron durumu |
| `a3_1_scoring_tests.sql`, `a3_2_scoring_scale_tests.sql` | EVET (beta öncesi) | Saf puan fonksiyonları; canlıdaki formülün dev ile aynı olduğunu gösterir |
| `a8_5_draft_delete_tests.sql`, `a10_6_guest_cleanup_tests.sql`, `a11_0a_profile_identity_tests.sql`, `a11_1_round_result_tests.sql`, `a8_3_authoring_tests.sql` | EVET (yalnız beta öncesi, içerik yokken) | Güncel sözleşmeyle yazılmış; kendi sahte verisini kurar, geri alır |
| `a10_6b_cron_tests.sql` | HAYIR | Gerçek `cron.job` işini duraklatır/kaldırır/geri kurar (işlem içinde de olsa canlı zamanlayıcıyla aynı tabloda); dev'de doğrulandı |
| `a7_3_profile_tests.sql` | HAYIR | Gerçek `delete from auth.users` içerir; eski aşama, sözleşmesi sonradan değişti |
| `a3_3_daily_rpc_tests.sql` | HAYIR | Günlük setleri siler, görselleri yayından alır (işlem içinde); bugünün günlüğüne dokunan eski aşama testi |
| `a2_*`, `a3_2_game_rpc_tests`, `a5_5_*`, `a7_2_*`, `a8_1_*`, `a8_2_*`, eski şema kontrolleri (`a2_1`, `a2_2`, `a3_2`, `a3_3`, `a5_5`, `a7_2`, `a7_3`, `a8_1`, `a8_2`, `a8_3`) | HAYIR | Sonraki migration'lar sözleşmeyi değiştirdi; README'de "bilerek kırık" olarak listelenenler canlıda yanlış alarm verir. Dev'de kendi aşamalarında doğrulandılar |
| `api/a3_4_api_cheat_check.py` | HAYIR | Dev seed ister, her çalışmada kalıcı anonim kullanıcılar ve bugünün günlük setini bırakır |

**Nasıl doğrularım:** beş şema kontrolünde `0 problem(s)`; çalıştırdığın testlerde `N passed, 0 failed, 0 skipped`. Başka bir hata ya da `FAIL` satırı görürsen beta açılmaz; çıktıyı incele.

### 4a. Güvenlik doğrulaması: `private` şeması Data API'ye kapalı

Panel: **Project Settings → Data API** (ya da **API**) → **Exposed schemas**: yalnız `public` ve `graphql_public`. `private` listede OLMAMALI. **Extra search path** `public, extensions` (varsayılan); `private` eklenmemeli.

Sonra API'nin kendisiyle dene. Publishable anahtarı (gizli değil, ama yine de ekrana ve geçmişe yazmıyoruz) gizli girişle al:

```powershell
$PROD = '<PROD_REF>'
$sec = Read-Host -AsSecureString 'Publishable key (sb_publishable_...)'
$env:SB_KEY = [System.Net.NetworkCredential]::new('', $sec).Password
Remove-Variable sec
$base = "https://$PROD.supabase.co/rest/v1"
function Get-Status([string]$path, [string]$profileHeader) {
  $a = @('-s', '-o', 'NUL', '-w', '%{http_code}', '-H', "apikey: $env:SB_KEY")
  if ($profileHeader) { $a += @('-H', $profileHeader) }
  "$path $profileHeader -> " + (curl.exe @a "$base/$path")
}
```
Anahtar yazdığında ekranda görünmez; komut geçmişinde yalnız `$env:SB_KEY` adı kalır. Fonksiyon YALNIZ HTTP durum kodunu yazar (yanıt gövdesi hiçbir zaman ekrana gelmez; yanlış yapılandırmada bile gizli veri basılmaz).

```powershell
Get-Status 'merge_tickets?select=*' 'Accept-Profile: private'
Get-Status 'admin_audit?select=*' 'Accept-Profile: private'
Get-Status 'image_uploads?select=*' 'Accept-Profile: private'
Get-Status 'image_answers?select=*' ''
Get-Status 'image_hints?select=*' ''
Get-Status 'eras?select=id' ''
curl.exe -s -o NUL -w "rpc private -> %{http_code}`n" -X POST -H "apikey: $env:SB_KEY" -H 'Content-Profile: private' -H 'Content-Type: application/json' -d '{}' "$base/rpc/guest_retention_days"
Remove-Item Env:SB_KEY
```

**Nasıl doğrularım:**
- `Accept-Profile: private` / `Content-Profile: private` olan her istek **406** (PostgREST `PGRST106`: şema açık değil).
- `image_answers`, `image_hints`, `eras`: **401** (ya da 403): anon hiçbir tabloya erişemez (A2.2 erişim matrisi).
- Hiçbiri **200 olmamalı**. 200 görürsen dur: Exposed schemas ve tablo yetkilerini kontrol et, beta açılmaz.
- Son satır anahtarı oturumdan siler; PowerShell penceresini kapat.

### 4b. Yedekleme

**Ücretsiz planın sınırları** (Supabase belgeleri, Aralık 2026):
- **Otomatik yedek YOK**, zamanda geri dönüş (PITR) yok. Supabase ücretsiz projelere `db dump` ile düzenli dışa aktarma ve yedeği proje dışında tutmayı önerir. Pro planda günlük yedek 7 gün tutulur; PITR ayrıca ücretli eklentidir.
- Ücretsiz proje **1 hafta hareketsiz kalırsa duraklatılır** (site çalışmaz, pg_cron da durur); duraklatılan proje panelden (1 yıl içinde) elle yeniden başlatılır. Kapalı betada kullanım seyrekse bu olabilir: halka açılıştan önce Pro plan önerilir.
- Veritabanı 500 MB; organizasyonda en çok 2 etkin ücretsiz proje (dev + canlı bu sınırı doldurur: geri yükleme provası için ayrı ücretsiz proje açılamaz).

**Ne zaman:** (1) push ve 4. adımdan hemen sonra, (2) beta açılmadan hemen önce (admin + ilk içerik varken), (3) A10.3d içerik taşımasından sonra, sonra beta boyunca düzenli (ör. haftada bir).

**Araç:** `supabase db dump` arka planda Docker'da `pg_dump` çalıştırır; bu projede Docker yok. Bu yüzden yerel `pg_dump` (PostgreSQL 18.3; canlı sunucu Postgres 17, yeni sürüm eski sunucuyu döker) kullanılır. Docker kurulursa eşdeğeri: `supabase db dump --remote=$PROD -f <dosya>` (şema) ve aynısı `--data-only` (veri).

**Bağlantı:** panelde üstteki **Connect** → **Session pooler** (port 5432). Ücretsiz planda doğrudan bağlantı (`db.<ref>.supabase.co`) yalnız IPv6'dır; Session pooler IPv4'te de çalışır. Host'u oradan kopyala (ör. `aws-0-eu-central-1.pooler.supabase.com`), kullanıcı `postgres.<PROD_REF>`. Şifre her komutta sorulur; dosyaya ya da ortam değişkenine yazma.

```powershell
$PROD = '<PROD_REF>'
$pgBin = 'C:\Program Files\PostgreSQL\18\bin'
$conn = @('-h', '<SESSION_POOLER_HOST>', '-p', '5432', '-U', "postgres.$PROD", '-d', 'postgres')
$dir = "content\_local\backups\$(Get-Date -Format yyyy-MM-dd_HHmm)"
New-Item -ItemType Directory -Force $dir | Out-Null
git check-ignore -v $dir
$env:PGSSLMODE = 'require'
& "$pgBin\pg_dump.exe" @conn --schema-only --schema=public --schema=private --file "$dir\schema.sql"
& "$pgBin\pg_dump.exe" @conn --data-only --schema=public --schema=private --file "$dir\data_app.sql"
& "$pgBin\pg_dump.exe" @conn --data-only --table=auth.users --table=auth.identities --table=auth.mfa_factors --file "$dir\data_auth.sql"
Remove-Item Env:PGSSLMODE
```
- `git check-ignore` çıktısı `.gitignore:…:content/_local/` olmalı; BOŞSA dur.
- `schema.sql`: tablolar, fonksiyonlar, politikalar, yetkiler (başvuru içindir; geri yükleme migration'larla yapılır).
- `data_app.sql`: oyun verisi **ve gizli cevaplar** (`image_answers`, ipuçları, hikâyeler), denetim kaydı.
- `data_auth.sql`: kullanıcılar (**e-posta adresleri**), Google kimlikleri, admin'in TOTP faktörü (**TOTP sırrı**). En hassas dosya.
- `pg_dump` 18 çıktısının başında `\restrict` satırı olur: geri yüklerken de 18 sürümü `psql` kullan.

**Nasıl doğrularım** (içeriği ekrana basmadan):

```powershell
Get-ChildItem $dir | Select-Object Name, Length
(Select-String -Path "$dir\data_app.sql" -Pattern '^COPY ').Count
(Select-String -Path "$dir\data_auth.sql" -Pattern '^COPY ').Count
```
Üç dosya da boş değil; `data_app.sql`'de 20 `COPY` satırı (public 13 + private 7 tablo), `data_auth.sql`'de 3. Dosyaları açıp okuma/yapıştırma.

**Saklama:** yedek klasörü bu bilgisayarda git dışında; ikinci bir kopyayı şifreli bir yerde tut (ör. 7-Zip AES-256 parolalı arşiv, parola şifre yöneticisinde). Yedek hiçbir bulut sohbetine, e-postaya, issue'ya eklenmez. Eski yedekleri düzenli sil (silinen hesapların verisi yedekte yaşamaya devam eder; KVKK açısından saklama süresini yasal metinle tutarlı tut).

**Geri yükleme (kısa, denenmedi; felaket durumunda):**
1. Yeni Supabase projesi (Frankfurt) + 2. adımdaki panel ayarları (pg_cron, anonim giriş, TOTP).
2. `supabase db push --remote=<YENI_REF>` (3. adımdaki dry-run ve doğrulamalarla): şema, yetkiler, cron işi ve migration'ların eklediği başvuru satırları (dönemler, bölgeler, blok listesi, bir denetim satırı) gelir.
3. Veriyi tek işlemde yükle; tetikleyiciler ve FK'ler yükleme süresince kapalı (`session_replication_role = replica`), migration'ın eklediği başvuru satırları önce boşaltılır (yedekte aynıları var):
   ```powershell
   $conn = @('-h', '<YENI_POOLER_HOST>', '-p', '5432', '-U', 'postgres.<YENI_REF>', '-d', 'postgres')
   $env:PGSSLMODE = 'require'
   & "$pgBin\psql.exe" @conn --single-transaction -v ON_ERROR_STOP=1 `
     -c 'SET session_replication_role = replica' `
     -c 'truncate public.eras, public.regions, private.nickname_blocklist, private.admin_audit cascade' `
     -f "$dir\data_auth.sql" -f "$dir\data_app.sql"
   Remove-Item Env:PGSSLMODE
   ```
4. Dump'ta OLMAYANLAR elle: R2 dosyaları (bucket ayrı, yerinde kalır), Auth ayarları (5. adım), Edge Function sırları ve dağıtımı (8. adım), yeni ref'e göre `prod.local.json` + yeniden derleme (11. adım), Google/Turnstile/Sentry ayarlarındaki proje adresi.
5. 4. adımdaki şema kontrolleri ve 3. adımdaki sayım sorgusu.

---

## 5. Auth ayarları

**URL Configuration** (Authentication → URL Configuration):
- Site URL: `https://pastpin.app`
- Redirect URLs: yalnız `https://pastpin.app/giris/donus` (localhost YOK; `www` yok, www kökte yönlenir).

**E-posta (Resend, AB bölgesi):**
1. Resend hesabında **Domains → Add domain**: `send.pastpin.app` (gönderim alt alanı; kök alanın itibarını ayırır), bölge **eu-west-1 (Ireland)**.
2. Resend'in verdiği DNS kayıtlarını Cloudflare → pastpin.app → **DNS**'e ekle (MX ve SPF TXT `send` altında, DKIM TXT `resend._domainkey.send`); bu kayıtlar **DNS only** (gri bulut) olmalı.
3. DMARC: `_dmarc.pastpin.app` TXT `v=DMARC1; p=none; rua=mailto:<rapor adresi>` (önce `p=none`, teslimat oturunca `quarantine`).
4. Resend'de alan **Verified** olunca bir API anahtarı oluştur (izin: **Sending access**, yalnız bu alan). Anahtar YALNIZ Supabase paneline girer.
5. Supabase → **Authentication → Emails → SMTP Settings**: Enable custom SMTP; host `smtp.resend.com`, port `465`, kullanıcı `resend`, şifre = API anahtarı; gönderen `giris@send.pastpin.app`, ad `PastPin`.
6. **Authentication → Rate Limits**: özel SMTP ile e-posta sınırı ayarlanabilir; kapalı beta için saatte 30 yeterli (istemcide ayrıca 60 sn kilit var).
7. **Email OTP length** `6`, **Email OTP expiration** `900` sn (Authentication → Providers → Email).
8. **Email Templates**: Magic link or OTP, Confirm sign up ve Change email address şablonlarında yalnız kod (`{{ .Token }}`) olmalı, `{{ .ConfirmationURL }}` OLMAMALI (A12.6). Metin, sıra ve geri alma: `docs/ops/a12_6_giris_kodu.md`.

**Turnstile (canlı widget):**
1. Cloudflare → **Turnstile → Add widget**: ad `histoguessr-prod`, hostname `pastpin.app`, mod **Managed**. (Dev'in test anahtarları canlıda kullanılmaz.)
2. **Site key** → `app/config/prod.local.json` `TURNSTILE_SITE_KEY` (11. adım).
3. **Secret key** → yalnız Supabase → **Authentication → Attack Protection → CAPTCHA**: sağlayıcı Turnstile, secret'ı yapıştır, CAPTCHA'yı aç.

**Google ile giriş:**
1. Google Cloud Console → **APIs & Services → Credentials → Create OAuth client ID** (Web), ad `histoguessr-prod` (dev istemcisinden ayrı):
   - Authorized JavaScript origins: `https://pastpin.app`
   - Authorized redirect URIs: `https://<PROD_REF>.supabase.co/auth/v1/callback`
2. **OAuth consent screen**: uygulama adı PastPin, destek e-postası, alan adı `pastpin.app`, gizlilik/koşullar bağlantıları (`https://pastpin.app/gizlilik`, `/kosullar`). Kapalı betada yayın durumu **Testing**: yalnız **Test users** listesindeki Google hesapları girebilir (en çok 100); beta kullanıcılarını buraya ekle.
3. Supabase → **Authentication → Providers → Google**: aç, Client ID ve Client Secret'ı gir (sır yalnız burada).
4. **Authentication → Sign In / Providers → Allow manual linking**: açık (misafir → Google aynı kimlik, A7.1a).

**Nasıl doğrularım:** 11–12. adımlardan sonra sitede: misafir olarak oyna (Turnstile görünmez geçer); e-postanı girip kod iste → `send.pastpin.app` adresinden 6 haneli kod gelir, giriş ekranına yazınca giriş olur; test kullanıcısı Google hesabıyla giriş yapılır. Resend panelinde gönderim **Delivered**; e-posta başlıklarında `spf=pass`, `dkim=pass`.

---

## 6. İlk admin

1. Sitede (12. adımdan sonra) kendi e-postan ya da Google hesabınla **kalıcı** hesap aç; takma ad ekranını tamamla.
2. SQL Editor (canlı):
   ```sql
   insert into public.user_roles (user_id, role)
   select id, 'admin' from auth.users
   where email = '<ADMIN_EPOSTA>' and is_anonymous = false;
   ```
   (`1 row` eklemeli; 0 ise e-posta yanlış ya da hesap kalıcı değil.)
3. Sitede `/admin` → `/admin/mfa`'ya yönlenir: Authenticator ile QR'ı okut, 6 haneli kodu gir.
4. Kurtarma (telefon kaybı): `delete from auth.mfa_factors where user_id = '<USER_UUID>';` sonra 3. adımı yeniden yap.

**Nasıl doğrularım:**
```sql
select r.role, u.is_anonymous,
       (select count(*) from auth.mfa_factors f where f.user_id = u.id and f.status = 'verified') as totp
from public.user_roles r join auth.users u on u.id = r.user_id;
```
Tek satır: `admin | f | 1`. `/admin` "Görsel havuzu"nu açar.

---

## 7. R2 (canlı görsel deposu)

1. Cloudflare → **R2 → Create bucket**: `histoguessr-prod-images`, konum **Europe (EEUR)**, Standard.
2. Bucket → **Settings → Custom Domains → Connect Domain**: `img.pastpin.app` (Cloudflare DNS kaydını ve sertifikayı kendisi kurar).
3. Aynı sayfada **Public Development URL (r2.dev)**: **Disabled** (r2.dev yalnız dev'de).
4. **Settings → CORS Policy**:
   ```json
   [
     {
       "AllowedOrigins": ["https://pastpin.app"],
       "AllowedMethods": ["GET", "HEAD"],
       "AllowedHeaders": ["*"],
       "MaxAgeSeconds": 3600
     }
   ]
   ```
   (Dev'deki "tüm origin'ler" canlıda yok; PUT yok: yükleme Edge Function'dan sunucu tarafında yapılır.)
5. **R2 → Manage API tokens → Create Account API token**: ad `histoguessr-prod-upload-2` (ilk jeton `histoguessr-prod-admin-upload` eski EU bucket'ına bağlıydı, silindi), izin **Object Read & Write**, **yalnız** `histoguessr-prod-images`, IP filtresi boş. Access Key ID ve Secret'ı doğrudan `.env.prod`'a yapıştır (8. adım); sayfayı kapatınca secret bir daha gösterilmez.

**Nasıl doğrularım:** ilk görsel yüklendikten sonra (12. adım):
```powershell
curl.exe -sI -H 'Origin: https://pastpin.app' https://img.pastpin.app/thumb/<storage_key>
curl.exe -sI -H 'Origin: https://evil.example' https://img.pastpin.app/thumb/<storage_key>
curl.exe -sI https://pub-<...>.r2.dev/thumb/<storage_key>
```
İlki `200`, `content-type: image/webp`, `cache-control: public, max-age=31536000, immutable`, `access-control-allow-origin: https://pastpin.app`; ikincisinde `access-control-allow-origin` YOK; r2.dev adresi yanıt vermez (r2.dev kapalı).

---

## 8. Edge Functions (`admin-upload`, `admin-file-cleanup`)

```powershell
Copy-Item supabase\functions\env.prod.template supabase\functions\.env.prod
git check-ignore -v supabase\functions\.env.prod
notepad supabase\functions\.env.prod
```
Şablonu kopyalar; `git check-ignore` çıktısı `.gitignore:3:.env.*` olmalı (BOŞSA dur). Not Defteri'nde `R2_ACCOUNT_ID`, `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY` doldur; `R2_BUCKET=histoguessr-prod-images` ve `UPLOAD_ALLOWED_ORIGINS=https://pastpin.app` hazır.

```powershell
$PROD = '<PROD_REF>'
supabase secrets set --env-file supabase\functions\.env.prod --remote=$PROD
supabase secrets list --remote=$PROD
supabase functions deploy admin-upload --use-api --remote=$PROD
supabase functions deploy admin-file-cleanup --use-api --remote=$PROD
```
Sırları yükler (değerler yazılmaz), ADLARI listeler, iki fonksiyonu sunucu tarafında paketleyip dağıtır (`verify_jwt = true`, `supabase/config.toml`).

**Nasıl doğrularım:**
- `secrets list`'te beş ad: `R2_ACCOUNT_ID`, `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY`, `R2_BUCKET`, `UPLOAD_ALLOWED_ORIGINS`.
- Panel → **Edge Functions**: iki fonksiyon, "Enforce JWT verification" açık.
- İzinsiz origin reddi:
  ```powershell
  curl.exe -s -o NUL -w "%{http_code}`n" -X OPTIONS -H 'Origin: https://evil.example' -H 'Access-Control-Request-Method: POST' "https://$PROD.supabase.co/functions/v1/admin-upload"
  curl.exe -s -D - -o NUL -X OPTIONS -H 'Origin: https://pastpin.app' -H 'Access-Control-Request-Method: POST' "https://$PROD.supabase.co/functions/v1/admin-upload"
  ```
  İlki `403` (ya da ağ geçidinin `401`'i); ikincisinde `access-control-allow-origin: https://pastpin.app`. Asıl deneme: 12. adımda admin panelinden bir görsel yüklemek.
- `.env.prod` iş bitince silinebilir (sırlar Supabase'de); tutulacaksa yalnız bu bilgisayarda.

---

## 9. Cloudflare Pages

**Öneri: Direct Upload** (Git bağlantısı değil). Gerekçe: derleme Flutter 3.47.9 + `tools\build_site.ps1` + Python denetimleri ister (Pages derleyicisinde Flutter yok, kurulumu yavaş ve sürüm sabitlemesi zor); CSP kaynakları ve canlı anahtarlar git dışındaki `prod.local.json`'dan gelir; `check_prod_config.py` ve `check_site.py` her yüklemeden ÖNCE bu bilgisayarda çalışır, hatalı site hiç yüklenmez.

```powershell
npx wrangler login
npx wrangler pages project create <PAGES_PROJE> --production-branch main
```
Tarayıcıda Cloudflare'e giriş yapar; Pages projesini oluşturur (bir kez).

```powershell
npx wrangler pages deploy site --project-name <PAGES_PROJE> --branch main
```
11. adımda derlenmiş `site/` klasörünü üretim dağıtımı olarak yükler (`_headers`, `_redirects` kökte).

Özel alan: Pages → proje → **Custom domains → Set up a custom domain**: `pastpin.app` ve `www.pastpin.app` (ikisi de; Cloudflare DNS kaydını kendisi ekler). www → kök yönlendirmesi Pages'in `_redirects`'iyle yapılamaz (alan adına bakmaz): Cloudflare → pastpin.app → **Rules → Redirect Rules → Create rule** ("Redirect from WWW to root" şablonu): eşleşme `http.host eq "www.pastpin.app"`, hedef dinamik `concat("https://pastpin.app", http.request.uri.path)`, durum **301**, sorgu dizesini koru.

Not: `<PAGES_PROJE>.pages.dev` adresi de aynı siteyi sunar; orada Google girişi, Turnstile ve Sentry çalışmaz (alan adı listelerinde yok). Paylaşma; istenirse Cloudflare Access ile kapatılır.

**Nasıl doğrularım:**
```powershell
curl.exe -sI https://pastpin.app/ | Select-String 'HTTP/|content-security-policy:'
curl.exe -sI https://www.pastpin.app/oyna?x=1 | Select-String 'HTTP/|location:'
```
İlki `200` ve statik CSP; ikincisi `301`, `location: https://pastpin.app/oyna?x=1`.

---

## 10. Sentry ve alan adı listeleri

- Sentry'de ayrı proje önerilir: `histoguessr-prod` (dev gürültüsü ve localhost izni canlıya karışmasın). **Project Settings → Client Keys (DSN)**: DSN (gizli değil) → `prod.local.json` `SENTRY_DSN`. Veri bölgesi AB (`ingest.de.sentry.io`), yasal metindeki gibi.
- **Project Settings → Security & Privacy → Allowed Domains**: yalnız `pastpin.app`.
- `SENTRY_ENVIRONMENT`: `prod`.
- Turnstile widget hostname'i: yalnız `pastpin.app` (5. adım).
- Google OAuth origin'i: yalnız `https://pastpin.app` (5. adım).
- Cloudflare Web Analytics (isteğe bağlı): **Analytics & Logs → Web Analytics → Add a site** `pastpin.app`, JS snippet'teki 32 karakterlik token → derlemede `-AnalyticsToken`.

**Nasıl doğrularım:** 12. adımdaki Sentry denemesi panelde `environment: prod` ile görünür.

---

## 11. Canlı yapılandırma ve derleme

```powershell
Copy-Item app\config\prod.example.json app\config\prod.local.json
git check-ignore -v app\config\prod.local.json
notepad app\config\prod.local.json
```
Şablonu kopyalar; `git check-ignore` çıktısı `.gitignore:…:app/config/prod.local.json` olmalı (BOŞSA dur). Doldurulacaklar:

| Anahtar | Değer / nereden |
|---|---|
| `SUPABASE_URL` | `https://<PROD_REF>.supabase.co` |
| `SUPABASE_PUBLISHABLE_KEY` | Supabase → Project Settings → API Keys → **Publishable** (`sb_publishable_…`; ASLA secret) |
| `R2_PUBLIC_BASE_URL` | `https://img.pastpin.app` |
| `MAP_STYLE_URL` | `https://tiles.openfreemap.org/styles/liberty` |
| `APP_PUBLIC_URL` | `https://pastpin.app` |
| `TURNSTILE_SITE_KEY` | canlı widget'ın site key'i (5. adım) |
| `SENTRY_DSN` | canlı Sentry projesinin DSN'i (10. adım; boşsa hata kaydı yok) |
| `SENTRY_ENVIRONMENT` | `prod` |

```powershell
.venv\Scripts\python tools\check_prod_config.py app\config\prod.local.json
```
Canlı yapılandırmayı denetler (dev projesi/dev anahtarı/r2.dev/test Turnstile anahtarı/secret/service_role, https, alan adı, git durumu). Çıktıda yalnız ANAHTAR ADLARI ve kurallar olur, değer asla. `0 error(s)` olmalı. (`app\config\dev.local.json` varsa dev değerleriyle karşılaştırır, ekrana yazmaz.)

```powershell
tools\build_site.ps1 -Beta -SiteUrl https://pastpin.app -DefineFile app\config\prod.local.json [-AnalyticsToken <token>]
```
Önce aynı denetimi yapar (hata → Flutter hiç çalışmaz), sonra derler, `_headers`'ı canlı kaynaklarla doldurur ve `check_site.py --beta` çalıştırır.

**`-Beta` neye izin verir:** yasal sayfalardaki köşeli yer tutucular (`[ALAN ADI]` hariç) ve yasal sayfalardaki TASLAK bandı yalnız UYARI. **Hata kalanlar:** `[ALAN ADI]` artığı (`-SiteUrl` doldurur), yasal sayfa dışındaki her yer tutucu ve TASLAK bandı, her `PLACEHOLDER:*` işareti (A12.5: simgeler ve paylaşım görseli artık gerçek), eksik CSP kaynağı, eksik `-SiteUrl`/`-DefineFile`, `check_prod_config` hataları ve `check_site`'ın tüm yapı/başlık/CSP kuralları.

**Halka açılıştan önce kapanması gerekenler** (`-Production` yeşil olmalı): avukat onaylı yasal metinler (tüm `[...]` değerleri, TASLAK bantları kalkar; `[KURUM LİSTESİ]` DB'den), gerçek hero görseli, paylaşım görseli ve uygulama simgeleri (işaretsiz PNG/SVG), Google OAuth "In production" (doğrulama), Pro plan kararı (4b), Cloudflare Web Analytics token'ı (isteğe bağlı).

**Nasıl doğrularım:** son satır `0 error(s), N warning(s) (beta)` ve `Site ready: …\site`; uyarılar yalnız yukarıdaki üç türden + "no analytics beacon" (token verilmediyse). Aynı yapılandırmayla `-Production` bu uyarıları HATA yapar.

---

## 12. Son kontrol listesi (canlıda)

Başlıklar (A10.7'de `wrangler pages dev` ile ölçülen tablonun canlı tekrarı):

```powershell
$u = 'https://pastpin.app'
function Show-Head([string]$path) {
  "== $path"
  curl.exe -sI "$u$path" | Select-String -Pattern '^HTTP/|^location:|^content-security-policy|^cache-control:|^content-type:|^strict-transport|^x-frame|^cross-origin-opener'
}
'/', '/kvkk', '/oyna', '/oyun/x', '/giris/donus', '/admin/gorsel/yeni', '/app', '/app.html', '/app/', '/404', '/404.html', '/olmayan-yol' | ForEach-Object { Show-Head $_ }
Show-Head '/vendor/maplibre-gl/6.16.0/maplibre-gl.mjs'
Show-Head '/main.dart.js'
Show-Head '/canvaskit/canvaskit.wasm'
```

| Yol | Beklenen |
|---|---|
| `/`, `/kvkk`, `/404` | 200, statik CSP (tek), `cache-control: no-cache` |
| `/oyna`, `/oyun/x`, `/giris/donus`, `/admin/gorsel/yeni`, `/app` | 200, uygulama CSP'si (tek, `'wasm-unsafe-eval'`, Supabase/R2/harita/Sentry kaynakları canlı adresler), `no-cache` |
| `/app.html`, `/app/` | 308, `location: /app` |
| `/404.html` | 308, `location: /404` |
| `/olmayan-yol` | 404 (gövde 404 sayfası; CSP sayfanın `<meta>`'sında) |
| `.mjs` | `content-type: text/javascript; charset=utf-8`, `public, max-age=31536000, immutable` |
| `main.dart.js`, `canvaskit.wasm` | `no-cache` |
| hepsi | `strict-transport-security: max-age=31536000; includeSubDomains`, `x-frame-options: DENY`, `cross-origin-opener-policy: same-origin` |

Tarayıcıda (Chrome, gizli pencere, DevTools açık):
- [ ] `https://pastpin.app/oyna`: Console'da CSP ihlali 0 (Report-Only değil, zorlayıcı); harita, görseller (`img.pastpin.app`) yüklenir; Network'te `unpkg`, `gstatic`, `sentry-cdn` isteği yok.
- [ ] Console'da `window.Sentry.SDK_VERSION` → `"11.14.0"`; `Sentry.captureMessage('a10.3 deneme')` → Sentry panelinde (`environment: prod`) birkaç saniyede görünür.
- [ ] Misafir oyunu: anonim giriş (Turnstile görünmez geçer), serbest oyun, tur sonucu, oyun sonu.
- [ ] Günlük meydan okuma: `/gunluk` (içerik ≥ 5 yayında görsel olunca).
- [ ] E-posta koduyla giriş (5. adım doğrulaması), Google girişi (test kullanıcısı), misafir → kalıcı aktarım.
- [ ] Admin: `/admin` (MFA), bir görsel yükle (R2 + `admin-upload`), taslak sil (R2'den dosyalar gider: `admin-file-cleanup`), 7. adımdaki R2 curl doğrulaması.
- [ ] pg_cron: ertesi gün `select status, start_time from cron.job_run_details order by start_time desc limit 3;` → `succeeded`; `select action, detail->>'deleted' from private.admin_audit where action like 'guest_cleanup.%' order by id desc limit 3;` → `guest_cleanup.run`.
- [ ] 4b yedeği (beta öncesi) alındı.
- [ ] Lighthouse/axe (`docs/ops/a10_7_hardening.md` 6–7) canlı adreste.

---

## A10.3d – İçerik taşıma (yalnız tasarım; kod sonraki parçada)

**Uygulandı:** araçlar `content/tools/migrate/`, adım adım işletim `docs/ops/a10_3d_icerik_tasima.md`. Aşağıdaki tasarım notları kayıt için duruyor; farklar o belgede (araç yolu `content/tools/migrate/`, canlı jeton `histoguessr-prod-upload-2`, dışa aktarma JSON + yerel Python üreteci, audit satırı `image.import` yalnız sayı).

Dev'deki yayındaki görseller (dosyalar R2 dev bucket'ında, kayıtlar dev veritabanında) canlıya nasıl taşınır. Değişmez kural: gizli cevaplar (yıl, koordinat, yarıçap, ipucu, hikâye, AI prompt) hiçbir log'a, terminal çıktısına, CI'ya, sohbete düşmez; yalnız git dışı dosyada ve SQL Editor'de durur.

### Seçenek A (önerilen): aynı anahtarla dosya kopyası + tek işlemlik SQL betiği

1. **Hangi görseller:** dev'de `status = 'published'`, arşivli değil, dev seed DEĞİL (`id` `a3400000-0000-4000-8000-0000000000NN` deseni; A3.4 seed). Taslaklar ve incelemedekiler taşınmaz (canlıda formdan yeniden).
2. **Dosyalar:** `full/<storage_key>` ve `thumb/<storage_key>` AYNI anahtarla `histoguessr-prod-images`'a. Yol: yerel bir betik (`content/tools/migrate/r2_copy.py`, `.venv`'deki boto3) dev'den **salt-okur** (Object Read only, dev bucket) jetonla indirir, canlıya **yalnız-yazar** (Object Read & Write, yalnız canlı bucket) jetonla yükler; `Content-Type: image/webp` ve `Cache-Control: public, max-age=31536000, immutable` korunur; `If-None-Match: *` (varsa üzerine yazmaz). Her nesne için kaynak ve hedef SHA-256 karşılaştırılır; betik yalnız anahtar sayısı ve hata kodu yazar. Dev salt-okur jetonu iş bitince silinir; canlı jeton Edge Function'larda kullanılmaya devam eder. (Tek jetonla sunucu içi `CopyObject` daha hızlıdır ama iki bucket'a birden yazma izni gerekir; en az yetki için indir-yükle tercih edildi.)
3. **Kayıtlar:** dev SQL Editor'de salt-okur bir sorgu (sonraki parça, `supabase/dev_seed/` DEĞİL, ayrı bir araç klasörü) seçilen görseller için `images`, `image_answers`, `image_hints` satırlarının `INSERT`'lerini TEK `begin … commit` betiği olarak metin üretir. Kullanıcı çıktıyı `content/_local/out/a10_3d_<tarih>.sql`'e kaydeder (git dışı), canlı SQL Editor'de çalıştırır, sonra dosyayı siler. `storage_key`, boyutlar, `revision` aynen; `created_at` korunur; durum `published`.
4. **Doğrulama (değer yazdırmadan):** canlıda `select status, count(*) from images group by 1`, her görselde cevap satırı ve 3 ipucu (`count`), `admin_get_image` ile bir örnek; dev'deki seçim sayısıyla eşit. Sitede birkaç serbest oyun.

Riskler ve önlemler:
- **SQL Editor geçmişi** çalıştırılan metni (cevaplarla) saklar: çalıştırdıktan sonra panelde o sorguyu sil; sohbet/issue'ya yapıştırma.
- **Audit yok:** betikle gelen görsellerin `image.create` audit satırı olmaz. Sonuç: A8.5 taslak silme bunları silemez (`image_not_deletable`; zaten yayındalar). Kabul edilebilir; istenirse betik `private.admin_audit`'e `image.import` satırı da yazar (yalnız kimlik).
- **Deferred kurallar:** yayındaki görselin cevabı ve 1–3 ipucu commit anında denetlenir; eksik görsel tüm betiği geri alır (iyi: yarım taşıma olmaz).
- **Kimlik eşleşmesi:** dönem/bölge kimlikleri iki tarafta migration'dan geldiği için aynı; betik başında bir `assert` ile denetlenir.
- **Günlük setler** taşınmaz; canlıda ilk istekte otomatik üretilir (≥ 5 yayında görsel gerekir).
- Dosya kopyası kayıtlardan ÖNCE biter (kayıt olup dosya yoksa oyuncu kırık görsel görür).

### Seçenek B: canlı admin panelinden A8.4 toplu içe aktarma

Orijinal dosyalar + CSV ile canlıda taslak eklenir, sonra formdan tek tek yayınlanır. Artıları: audit'li, sunucu kurallarının tamamından geçer, jeton/SQL betiği yok. Eksileri: orijinal görseller gerekir (dev'deki WebP'den yeniden kodlamak kalite kaybı), uzun kenar < 1600 olan yayınlanamaz, saatte en çok 1000 yükleme, ipucu/hikâye CSV'de yeniden yazılmalı, yayın tek tek.

### Seçenek C: taşımamak

Canlı içerik sıfırdan (Seçenek B'nin yolu ya da A4.1 betiği canlı bucket/SQL ile). Dev'deki deneme içeriği zaten seed ve test görselleri ağırlıklıysa en temizi.

Karar A10.3d başında, dev'deki yayındaki görsel sayısına ve orijinallerin elde olup olmamasına göre verilir.

---

## Bilinen sınırlar ve açık noktalar

- Bu belgedeki panel yolları ve ekran adları Aralık 2026 arayüzüne göre yazıldı; Supabase/Cloudflare/Google/Resend/Sentry panelleri değişirse adlar farklı olabilir. CLI komutları yerel `supabase` 3.1.0 `--help` çıktısıyla doğrulandı.
- Geri yükleme yolu (4b) denenmedi; ücretsiz planda ayrı bir prova projesi açılamaz (2 proje sınırı).
- Kapalı beta "kapalı" değildir: site herkese açıktır (robots/sitemap dizine eklemeye izin verir). Duyurulmaması ve Google'ın Testing modu (yalnız test kullanıcıları Google'la girer) dışında erişim kısıtı yoktur; misafir oyunu herkes oynayabilir.
- Beta, yasal sayfalar TASLAK iken açılır ve e-posta adresi toplar: beta kullanıcılarına bunun bir deneme olduğunu ayrıca bildirmek senin kararın.
- `-Beta` derlemesinde CSP zorlayıcıdır; `-CspReportOnly` eklenirse yalnız raporlar (uyarı verir).
