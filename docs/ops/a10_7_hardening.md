# A10.7 – Yayın öncesi sertleştirme: yerelde deneme, CSP, Lighthouse, axe

Bu belge, `tools/build_site.ps1` ile derlenen `site/` klasörünü Cloudflare Pages'e çıkmadan önce **yerelde** denemek içindir. Deploy, alan adı ve Cloudflare paneli bu belgenin konusu değildir. Komutlar Windows PowerShell içindir ve proje kökünden (`C:\dev\histoguessr`) çalıştırılır.

> Proje klasörüne her zaman aynı yazımla gir (`cd C:\dev\histoguessr`, büyük `C:`). Windows'ta `c:\` ve `C:\` ile başlatılan derlemeler iki ayrı Flutter önbelleği tutar ve Flutter'ın eski çıktı temizliği depodaki `app/lib/l10n/app_localizations*.dart` dosyalarını silebilir. `build_site.ps1` bu durumda dosyaları `flutter gen-l10n` ile geri üretir (git'te fark görünmez); yine de tek yazım kullanmak en temizidir.

## 1. Ne değişti (kısa)

- CanvasKit artık `site/canvaskit/` altından gelir (`flutter build web --no-web-resources-cdn`); www.gstatic.com isteği yok.
- Flutter motorunun açılışta indirdiği Roboto yazı tipi `/flutter-fonts/` altından gelir (`app/web/flutter_bootstrap.js` → `fontFallbackBaseUrl`); fonts.gstatic.com isteği yok. Uygulama yazı tiplerinde ve Roboto'da olmayan karakterler (ör. Çince/Arapça yer adı) kutu olarak görünür.
- MapLibre GL JS 6.16.0 `site/vendor/maplibre-gl/6.16.0/` altından gelir (`MapLibreMap.webLibrarySource`); unpkg.com isteği yok.
- `_headers`: statik sayfalara ve uygulamaya iki ayrı CSP, önbellek kuralları, HSTS, Permissions-Policy, COOP.
- `404.html`: bilinmeyen her yol için 404 durum koduyla statik sayfa (kendi `<meta>` CSP'siyle).

## 2. Siteyi derle

```powershell
cd C:\dev\histoguessr
# Dev değerleriyle (Supabase, R2, harita, Sentry adresleri CSP'ye girer; anahtarlar okunmaz):
tools\build_site.ps1 -DefineFile app\config\dev.local.json
# Önizleme / beta: CSP yalnız raporlar, hiçbir şeyi engellemez (ihlaller konsolda görünür):
tools\build_site.ps1 -DefineFile app\config\dev.local.json -CspReportOnly
```

Sonunda `0 error(s)` ve `Site ready: ...\site` görülmeli. `_headers: CSP enforced; all sources set` satırı, uygulama CSP'sinin tüm kaynaklarının dolduğunu gösterir. `missing: __R2_ORIGIN__` gibi bir satır, tanım dosyasında o alanın boş olduğunu söyler (o servis tarayıcıda engellenir).

Canlı derleme (`-Production`) `-SiteUrl` ve `-DefineFile` olmadan, yer tutucu kaldıysa ya da bir CSP kaynağı eksikse HATA verir. `-CspReportOnly` canlıda yalnız UYARI verir: herkese açılıştan önce anahtarsız derlenmelidir.

## 3. Başlıkları yerelde dene (`wrangler pages dev`)

Python `http.server` `_headers`, `_redirects` ve `404.html` kurallarını UYGULAMAZ; Cloudflare'in yerel öykünücüsü uygular. Node.js kurulu olmalı (`node -v`).

```powershell
cd C:\dev\histoguessr
npx wrangler pages dev site --port 8788
```

İlk çalıştırmada `wrangler` indirilir; hesap girişi gerekmez. Ayrı bir PowerShell penceresinde:

```powershell
# Statik sayfa: statik CSP, no-cache, ortak başlıklar
curl.exe -sI http://localhost:8788/
curl.exe -sI http://localhost:8788/kvkk

# Uygulama yolları: 200, app.html içeriği, UYGULAMA CSP'si ('wasm-unsafe-eval' içerir)
curl.exe -sI http://localhost:8788/oyna
curl.exe -sI http://localhost:8788/oyun/00000000-0000-0000-0000-000000000000
curl.exe -sI http://localhost:8788/giris/donus
curl.exe -sI http://localhost:8788/admin/gorsel/yeni
curl.exe -sI http://localhost:8788/app

# .html adresleri: 308 ile uzantısız adrese (Location: /app, /404)
curl.exe -sI http://localhost:8788/app.html
curl.exe -sI http://localhost:8788/404.html

# Bilinmeyen yol: 404 durum kodu + 404.html (başlıkta CSP olmayabilir; sayfa <meta> CSP taşır)
curl.exe -si http://localhost:8788/olmayan-yol | Select-String -Pattern "HTTP/|Content-Security|Sayfa bulunamad"
curl.exe -si http://localhost:8788/oyna-degil/x | Select-String -Pattern "HTTP/"

# Önbellek: no-cache
curl.exe -sI http://localhost:8788/main.dart.js
curl.exe -sI http://localhost:8788/canvaskit/canvaskit.wasm
# Uzun önbellek + .mjs MIME türü
curl.exe -sI http://localhost:8788/vendor/maplibre-gl/6.16.0/maplibre-gl.mjs
curl.exe -sI http://localhost:8788/flutter-fonts/roboto/v32/KFOmCnqEu92Fr1Me4GZLCzYlKw.woff2
```

Kontrol listesi:

| Yol | Beklenen |
|---|---|
| `/`, `/kvkk`, `/gizlilik`, `/kosullar`, `/kaynaklar`, `/iletisim` | 200, `Content-Security-Policy: default-src 'self'; script-src 'self' https://static.cloudflareinsights.com; …`, `Cache-Control: no-cache` |
| `/app`, `/oyna`, `/gunluk`, `/giris`, `/giris/donus`, `/profil`, `/admin`, `/admin/…`, `/oyun/…` | 200 (308 DEĞİL), gövde `app.html` (`<meta name="robots" content="noindex">`), uygulama CSP'si TEK kez (virgülle birleşmiş iki politika OLMAMALI), `Cache-Control: no-cache` |
| `/app.html`, `/app/` | 308, `Location: /app` |
| `/404` | 200, statik CSP; `/404.html` → 308 `/404` |
| `/olmayan-yol` | **404**, gövde "Sayfa bulunamadı", sayfada `<meta http-equiv="Content-Security-Policy">` |
| `/main.dart.js`, `/flutter_bootstrap.js`, `/canvaskit/…`, `/assets/…` | `Cache-Control: no-cache` |
| `/vendor/…`, `/flutter-fonts/…`, `/fonts/…` | `Cache-Control: public, max-age=31536000, immutable` |
| `/vendor/…/*.mjs` | `Content-Type: text/javascript; charset=utf-8` |
| her yanıt | `Strict-Transport-Security`, `Permissions-Policy`, `Cross-Origin-Opener-Policy: same-origin`, `X-Frame-Options: DENY`, `X-Content-Type-Options: nosniff`, `Referrer-Policy` |

**Pages davranışı (wrangler 4.176 ile ölçüldü, 22 Ara 2026; Cloudflare belgesi bunu açıkça yazmıyor):**
- `_headers` kuralları İSTENEN yola göre eşleşir; `_redirects` rewrite'ında (200) hedefin kuralı uygulanmaz. Bu yüzden her uygulama yolunun `_headers`'ta kendi kuralı var.
- Her `*.html` adresi 308 ile uzantısız adrese yönlenir (`/app.html` → `/app`, `/404.html` → `/404`, `/x/index.html` → `/x/`). Hedefi `.html` olan bir rewrite de bu 308'i tarayıcıya verir: eski `/oyna → /app.html 200` satırı tarayıcıyı `/app`'e götürüyordu ve orada kural olmadığı için CSP gelmiyordu. Bu yüzden rewrite hedefi `/app`, kurallar `/app` ve `/404` adlarıyla yazılır; `.html` adlı kural yalnız 308'e ulaşır (`check_site.py` hata verir).
- Bizim `Cache-Control` değeri Pages varsayılanının (`public, max-age=0, must-revalidate`) yerine geçer, birleşmez.
- `check_site.py` bu modeli `render_headers.pages_response` ile taklit eder. Canlı Cloudflare'de de aynı tabloyu bir kez kontrol et.

Not: `wrangler pages dev` HTTP üzerinden sunar; tarayıcı `Strict-Transport-Security` başlığını HTTP'de yok sayar (yalnız HTTPS'te geçerli). Bu beklenen bir durumdur.

## 4. Tarayıcıda CSP ihlali var mı?

Sentry (DSN tanımlıysa): konsolda `window.Sentry.SDK_VERSION` → `"11.14.0"` olmalı; Network sekmesinde `browser.sentry-cdn.com` isteği OLMAMALI, `/vendor/sentry/11.14.0/bundle.tracing.min.js` 200 dönmeli (bkz. `app/web/vendor/sentry/README.md`). `undefined` ise `app.html`'de `sentry-self-host.js` etiketi var mı ve sentry_flutter sürümü klasörle aynı mı bak (`tools/tests/test_sentry_vendor.py`).

Uygulama `http://localhost:8788` üzerinde çalışırken Supabase dev projesinde "Redirect URLs" listesinde bu adres yoksa Google/e-posta girişi dönüşü çalışmaz; CSP denemesi için misafir oturumu yeterlidir. Turnstile test anahtarı localhost'ta çalışır.

1. Chrome'da `http://localhost:8788/oyna` aç, `F12` → **Console**.
2. Sırayla dene: serbest oyun başlat, harita sekmesi/yakınlaştırma, fotoğraf, ipucu, tahmin gönder, tur sonucu (harita çizgisi ve iğneler), oyun sonu, `/gunluk`, `/giris` (Turnstile), `/profil`, admin paneli ve görsel yükleme (yalnız admin hesabıyla).
3. Konsolda `Refused to load …` / `Refused to connect …` / `violates the following Content Security Policy directive` satırı OLMAMALI. Report-Only derlemesinde aynı satırlar `[Report Only]` önekiyle görünür ve hiçbir şey engellenmez.
4. **Network** sekmesinde filtreye `-domain:localhost` yaz: kalan istekler yalnız Supabase, R2 görsel adresi, `tiles.openfreemap.org`, `challenges.cloudflare.com` ve (DSN varsa) Sentry olmalı. `gstatic.com`, `fonts.gstatic.com`, `unpkg.com` GÖRÜNMEMELİ.
5. **Application → Service workers**: kayıtlı service worker olmamalı.
6. Statik sayfalarda (`/`, `/kvkk` …) da konsola bak; beacon yalnız `-AnalyticsToken` ile derlenince eklenir.

Chrome'un **Issues** sekmesi CSP ihlallerini ayrıca listeler ("Content Security Policy" başlığı altında, engellenen adres ve yönergeyle).

## 5. CSP ihlali görürsem ne yaparım?

1. Konsoldaki satırdan **engellenen adresi** ve **yönergeyi** (ör. `connect-src`, `img-src`) not et.
2. Bu kaynak gerçekten gerekli mi? Gereksiz bir üçüncü taraf ise (ör. bir paket kendiliğinden CDN'den bir şey çekiyorsa) önce onu kendi alanımıza almayı düşün. CSP'ye yeni kaynak eklemek son çaredir.
3. Gerekliyse EN DAR biçimiyle ekle: tam alan adı (`https://x.example`), joker (`*`) değil; doğru yönergeye (resim için `img-src`, fetch/XHR için `connect-src`). Politikalar `tools/render_headers.py` içindedir (`STATIC_CSP`, `APP_CSP`); adres bir servisin kendi adresiyse kodda yazma, tanım dosyasından gelsin (`ORIGIN_FIELDS`).
4. Statik politikayı değiştirdiysen `landing/404.html` içindeki `<meta>` politikasını da aynı yap (`frame-ancestors` hariç); `check_site.py` farkı yakalar.
5. Testleri çalıştır (aşağıda), siteyi yeniden derle, 3. ve 4. adımları tekrarla.
6. Acil durumda (canlıda bir özellik bozulduysa) `-CspReportOnly` ile yeniden derleyip yayınlamak her şeyi açar; bu geçici bir çıkış yoludur, düzeltme sonrası anahtarsız derlenir.

Bilinen durumlar:
- `maplibre-gl.mjs` ve worker dosyasındaki `sourceMappingURL` yorumları, DevTools açıkken `.map` dosyası için 404 üretir; CSP ihlali değildir, zararsızdır.
- Yedek harita yolu (`MAP_SOURCE=pmtiles`) pmtiles.js'i hâlâ unpkg'den yükler; uygulama CSP'si bunu ENGELLER. Yedek yol canlıya alınacaksa önce pmtiles.js de `vendor/`'a taşınmalı.
- Kendi alanımızda olmayan karakterler için yedek yazı tipi isteği `/flutter-fonts/noto…` 404 alır; konsolda "Font … is permanently unavailable" uyarısı görülebilir. Beklenen davranıştır.

## 6. Lighthouse (performans, erişilebilirlik, en iyi uygulamalar, SEO)

### DevTools'tan
1. Chrome'u gizli pencerede aç (eklentiler sonucu bozmasın), `http://localhost:8788/` adresine git.
2. `F12` → **Lighthouse** sekmesi → Mode: Navigation, Device: önce **Mobile**, sonra **Desktop**; tüm kategoriler seçili → **Analyze page load**.
3. Aynısını `/kvkk`, `/oyna` ve bir oyun sayfası (`/oyun/<id>`) için yap.

### Komut satırından
```powershell
cd C:\dev\histoguessr
mkdir -Force docs\ops\_lighthouse | Out-Null   # git dışı tut: rapor dosyalarını commit etme
npx lighthouse http://localhost:8788/ --output html --output-path docs\ops\_lighthouse\home-mobile.html --view
npx lighthouse http://localhost:8788/ --preset=desktop --output html --output-path docs\ops\_lighthouse\home-desktop.html
npx lighthouse http://localhost:8788/oyna --output html --output-path docs\ops\_lighthouse\oyna-mobile.html
```

Notlar: Yerel sunucu sıkıştırma ve HTTP/2 açısından Cloudflare'den farklıdır; performans puanını kesin sayma, canlıda tekrar ölç. Flutter uygulaması büyük JS/wasm indirdiği için "Total Blocking Time" ve "Largest Contentful Paint" statik sayfalardan kötü çıkar; asıl hedef statik sayfalarda yüksek puan ve "Best Practices" altında CSP/HTTPS/konsol hatası uyarısı olmamasıdır. `docs\ops\_lighthouse\` klasörünü commit etme (istersen `.gitignore`'a ekle).

## 7. axe (erişilebilirlik)

### Tarayıcı eklentisi (en kolay)
1. Chrome Web Store'dan **axe DevTools – Web Accessibility Testing** eklentisini kur.
2. Sayfayı aç → `F12` → **axe DevTools** sekmesi → **Scan ALL of my page**.
3. Statik sayfaların hepsini (`/`, beş yasal sayfa, `/olmayan-yol`) tara. "Critical" ve "Serious" sonuç kalmamalı.

### Komut satırından
```powershell
npx @axe-core/cli http://localhost:8788/ http://localhost:8788/kvkk http://localhost:8788/gizlilik http://localhost:8788/kosullar http://localhost:8788/kaynaklar http://localhost:8788/iletisim http://localhost:8788/olmayan-yol --exit
```
`--exit` bir ihlal bulunursa çıkış kodunu 1 yapar. "ChromeDriver version mismatch" hatası alırsan kurulu Chrome sürümüne uyan sürücüyü indir: `npx browser-driver-manager install chrome`, sonra komutu yeniden çalıştır.

### Flutter uygulaması için
Flutter web, erişilebilirlik ağacını (semantics) varsayılan olarak ekran okuyucu ya da klavye etkileşimi algılanınca açar; axe kapalı ağaçta neredeyse hiçbir şey göremez. Uygulama sayfalarında taramadan önce sayfada bir kez `Tab` tuşuna bas (gizli "Enable accessibility" düğmesi etkinleşir) ya da Konsol'da şunu çalıştır: `document.querySelector('flt-semantics-placeholder')?.click()`. Sonra axe ile tara. Uygulamanın asıl erişilebilirlik denetimi Flutter testlerindedir (`mobile_audit_test.dart`, dokunma hedefi ve Semantics testleri); axe burada ek bir kontroldür.

## 8. Testler

```powershell
cd C:\dev\histoguessr
.venv\Scripts\python -m unittest discover -s tools/tests -v
.venv\Scripts\python -m unittest discover -s landing/tests -v
cd app
flutter analyze
flutter test
```

## 9. Canlıya çıkmadan önce (A10.3'te)

- `tools\build_site.ps1 -Production -SiteUrl https://<alan-adı> -DefineFile app\config\prod.local.json` yeşil olmalı (`-CspReportOnly` yok).
- Canlıda 3. bölümdeki `curl.exe -I` kontrollerini `https://<alan-adı>` ile tekrarla (özellikle `/oyna` tek CSP, `/olmayan-yol` 404, `.mjs` MIME, HSTS).
- HSTS `includeSubDomains` içerir: alan adının tüm alt alan adları HTTPS olmalı (R2 görsel alt alanı dahil). `preload` bilerek eklenmedi; istenirse ayrı karar.
