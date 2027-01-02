# A13 – Oda modu ("Arkadaşlarına karşı")

> Durum: onaylı plan (25 Aralık 2026). İnceleme sonrası eklenen kurallar metinde **[Ek 1]–[Ek 6]** diye işaretli; bunlar da bağlayıcıdır. Görsel tasarım ayrı belgede gelecek.

## Context

PastPin bugün yalnız tek kişilik. 2–10 kişinin aynı 5 fotoğrafı aynı anda, aynı süreyle oynadığı bir oda modu eklenecek. En kritik nokta: `submit_guess` cevabı hemen döndürüyor; odada bu, erken bitirenin cevabı arkadaşına söylemesi demek. Bu yüzden oda oyunu tek kişilik tabloların ve RPC'lerin **dışında** çalışacak.

**Verdiğin kararlar:** oda oyunları profilde görünür ve istatistiğe sayılır · misafir oda kurabilir · oda sahibi yalnız lobide oyuncu çıkarabilir · bir turu boş geçip hâlâ bağlı olmayan oyuncu sonraki turlarda beklenmez.

**Üç temel tasarım kararı**
1. **Ayrı ve kapalı tablolar.** Oda verisi `private` şemasında durur, istemci hiçbirini okuyamaz. Tek kapı RPC'lerdir. Tur açıkken `games/rounds/guesses`'ta hiçbir satır olmadığı için `resume_game`, `get_game_summary`, `export_my_data` ve doğrudan tablo okuması sızdıramaz.
2. **Saat veritabanında, ilerletme "tembel".** Her geçişin zamanı satırda yazılıdır. Herhangi bir oyuncunun isteği, vadesi gelen geçişleri **yazılı zamana göre** uygular. Sahibin sekmesi gerekmez; kimse istek atmasa da sonradan hesaplanan akış aynıdır.
3. **Bitince kopya.** Oyun tamamlanınca her oyuncuya kendi sonucu normal bir `games` satırı olarak yazılır. Profil, geçmiş, veri indirme, misafir aktarımı ve silme böylece mevcut kodla çalışır.

---

## a) Yeniden kullanılacaklar ve değişecekler

| Aynen kullanılır | Nerede |
|---|---|
| Filtre doğrulama, uygun görseller (bugünün günlüğü hariç), puan formülü | `private.validate_free_filters`, `free_filter_images`, `try_ensure_daily_challenge`, `score_round_with_scale` |
| Cevap görünümü, hata biçimi, ad kuralları | `private.answer_view`, `raise_error`, `nickname_clean`, `nickname_rule_problem`, `nickname_key` |
| Seçim ekranı parçaları | `PlaySetup`, `OptionGrid`, `count_free_game_images` |
| Oyun parçaları | `PhotoStage`, `FilmFrame`, `DevelopingPhoto`, `DockYearSlider`, `WhereMapBox`, `TimeChip` (son 10 sn hazır), `FlapNumber`, `MobileGuessView`, `AnswerCard`, `DesktopMetrics` |
| Lobi ve paylaşım parçaları | `QrCodeBox`, `AvatarPicker`, `NicknameField`, `ShareActions`, `ScoreCard` |

| Değişecek | Nasıl |
|---|---|
| `games` | Yeni `is_room boolean default false` sütunu. `mode` `free` kalır; enum'a değer eklenmez, çünkü yeni değer aynı işlemde kullanılamaz ve kuru denemeyi bozar |
| `get_profile_overview`, `export_my_data` | Yanıta `is_room` eklenir |
| `image_in_use`, `guest_last_activity`, `delete_account_cascade` | Oda tablolarını da hesaba katar (bölüm d) |
| Harita katmanı (`GuessMapOverlay`, `MapLibreGuessMap`, `result_camera`) | İsteğe bağlı "diğer oyuncular" iğne listesi; boşken bugünkü davranış |

**Dokunulmayacaklar:** `create_free_game`, `start_round`, `submit_guess`, `resume_game`, `get_game_summary`, günlük RPC'leri, `GuessController`, `GuessScreen`. Oda kendi `RoomController`'ı ve ekranıyla gelir. Kanıt: mevcut SQL testleri, Flutter testleri ve golden'lar değişmeden geçmeli.

---

## b) Veri modeli, durumlar, RPC'ler

### Tablolar (hepsi `private`, RLS açık, politika ve istemci yetkisi yok)

| Tablo | İçerik |
|---|---|
| `rooms` | kod, sahip, filtreler, süre, durum, `phase_ends_at`, etkin oyun, `version`, rastgele kanal adı, son etkinlik, kapanış |
| `room_players` | koltuk no (1–10), `user_id` (hesap silinince cascade), odadaki ad/avatar, misafir mi, hazır, `last_seen_at`, ayrıldı/çıkarıldı |
| `room_games` | odadaki kaçıncı oyun, başlama/bitiş |
| `room_rounds` | tur no, görsel (RESTRICT), başlangıç, son tarih, kapanış |
| `room_guesses` | tur + oyuncu PK, yıl/konum, gönderim zamanı, puanlar (**kapanışta** doldurulur) |
| `room_reactions` | son tepkiler (hız sınırı için) |
| `room_attempts` | kullanıcı başına kod denemesi ve oda kurma sayaçları |

Başkalarına asla `user_id` dönmez; oyuncular koltuk numarasıyla anılır.

### Durum şeması

```
lobby ──sahip başlatır──> countdown (3 sn) ──> playing(tur n)
playing ──herkes gönderdi YA DA süre+2 sn──> result(tur n, 10 sn)
result ──10 sn YA DA "Şimdi geç"──> playing(n+1) │ n=5 ise finished
finished ──"Tekrar oyna"──> lobby
hepsi ──son oyuncu ayrıldı YA DA ömür doldu──> closed ──> silinir
```

- **Süre:** fotoğrafın adresi tur açılınca verilir; son tarih = açılış + **3 sn** yükleme payı + seçilen süre **[Ek 1]**. Fotoğraf önceden verilmediği için bu pay telefonda yavaş yükleneni korur; mevcut fotoğraf açılma animasyonu bu sürede oynar. Sayaç pay bitene kadar seçilen sürede durur (60 ise 60 görünür), fazlası gösterilmez. Pay sunucuda tek sabittir. Süre sonunda 2 sn ağ toleransı var (tek kişilikteki 3 sn yerine; herkes bekliyor).
- **Fotoğraflar:** 5'i başlatırken seçilip kapalı tabloya yazılır; önce odada en az kişinin gördükleri, aynı odanın önceki oyunlarındakiler hariç (yetmezse serbest). 5'ten azsa `not_enough_images`, oda lobide kalır.
- **"Herkes" kimdir:** ayrılmamış oyuncular. Önceki turu boş geçmiş **ve** 25 sn'dir görünmeyen beklenmez; döndüğü an yeniden sayılır.
- **Sahip ayrılırsa:** sahiplik en eski bağlı oyuncuya geçer. "Ayrıl" derse hemen; koparsa lobide 5 dk (link göndermek için uygulama değiştirebilir), oyunda 60 sn sonra. Eski sahip dönünce geri almaz. Bağlı kimse yoksa sahiplik değişmez.
- **"Şimdi geç" [Ek 2]:** sonuç açıldıktan en az 5 sn sonra kabul edilir (sunucuda denetlenir, erken istek `too_early`; düğme o ana kadar pasif). Yoksa sahip, diğerleri doğru cevabı görmeden turu geçebilir.
- **Ayrılma:** bilerek ayrılan aynı oyuna dönemez, sıralamada "ayrıldı" görünür. Ayrılmadan önce gönderdiği tahmin ve puanı o tur için geçerli kalır; açık turda artık beklenmez **[Ek 3]**. Kopan ya da yenileyen döner. Tek kişi kalırsa oyun devam eder.
- **Tekrar oyna:** herkes lobiye döner, "hazır" sıfırlanır, sahip ayarları değiştirebilir, yeni kişi girebilir.
- **Kişi başına tek etkin oda.** Başka odaya girerken "öncekinden ayrıl" onayı istenir.
- **Oda ömrü:** lobi 30 dk hareketsiz, bitiş ekranı 15 dk, en çok 6 saat. Kapanan odanın satırları 24 saat içinde silinir.
- **Kod:** 6 karakter, karışan harfler yok (30 karakterlik alfabe, ~729 milyon olasılık), kriptografik rastgele. Kapanan odanın kodu boşa çıkar.
- **Sıralama:** toplam puan; eşitlikte toplam tahmin süresi kısa olan önde.

### RPC'ler (`public`, SECURITY DEFINER, yalnız `authenticated`; 28 → 42)

| RPC | Not |
|---|---|
| `create_room`, `update_room_settings` | süre yalnız 30/60/120; ayar yalnız lobide ve sahipte |
| `join_room(kod)` | üyeyse durumu döndürür (yenileme de bu yoldan); değilse yalnız lobide ve <10 kişi |
| `set_room_identity`, `set_room_ready` | ad/avatar yalnız misafirde ve lobide; üyeninki profilden gelir |
| `kick_room_player`, `start_room` | sahip, lobide; başlatmak için ≥2 bağlı kişi |
| `get_room_state(oda, bilinen_sürüm)` | **tek okuma kapısı**; sürüm aynıysa küçük "değişmedi" yanıtı, ama bu yanıt da **o an bağlı koltukların listesini** ve `server_now`'u taşır **[Ek 4]** (bağlılık okuma anında hesaplanır, sürümü artırmaz; liste gitmezse "bağlantı yok" işareti hiç güncellenmez); bağlılık damgasını en çok 5 sn'de bir yazar |
| `submit_room_guess(oda, tur, yıl, enlem, boylam)` | yanıt yalnız `{accepted: true}`; süre dolunca boş bildirim kabul |
| `skip_room_result(oda, tur)` | sahip; tur numarası çift basışta iki tur atlamayı önler |
| `leave_room`, `reopen_room`, `send_room_reaction` | |
| ~~`can_listen_room(kanal)`~~ | **A13.7'de değişti:** public RPC yok. Kanal izni `private.room_can_listen` ile, kanalın adı `get_room_state(oda, sürüm, p_bell)` ile verilir |

`get_room_state` duruma göre şunları içerir:

| Durum | Görünen | Görünmeyen |
|---|---|---|
| lobby | ayarlar, oyuncular, hazır/bağlı | — |
| countdown | başlama zamanı, `server_now` | fotoğraf adresi |
| playing | bu turun fotoğrafı, son tarih, kim tahmin etti, **kendi** yıl/konumu | cevap, puan, başkalarının tahmini, sonraki fotoğraflar; toplamlar önceki turdaki hâliyle |
| result | cevap, herkesin iğnesi ve puanı, eski/yeni sıra, en yakın tahmin | sonraki fotoğraf |
| finished | tüm turlar, hikâyeler, tahmin süreleri, sıralama | — |

Puan, tur kapanırken hesaplanır; kapanana kadar veritabanında bile puan yoktur.

### Kilit kuralları

- Her yazan işlem **önce `rooms` satırını `FOR UPDATE`** kilitler, sonra vadesi gelen geçişleri uygular, sonra kendi işini yapar. Son tahmin, başlatma, 10 kişi sınırı, atlama ve geçiş yarışlarını tek kilit çözer.
- **`get_room_state` hızlı yolu [Ek 5]:** önce kilitsiz bakar. Vadesi gelen geçiş yoksa oda satırını **kilitlemez**, yalnız okur. Vade gelmişse kilitler ve kilitten sonra vadeyi yeniden denetler. Böylece 10 kişinin düzenli sorgusu birbirini ve tahmin gönderenleri bekletmez.
- Kilitten sonra `clock_timestamp()` kullanılır. `now()` işlemin başındaki saattir; kilit bekleyen istekte eski kalır.
- Sıra hep: profil → oda → oyuncu satırı. Bağlılık damgası en son yazılır (kilitlenme olmasın diye).
- PK/unique'ler ikinci savunma: tur + oyuncu, oda + koltuk, etkin kod, kişi başına etkin oda.
- **Yanlış kod hata fırlatmaz**, `{status: 'not_found'}` döner; hata fırlatsaydı işlem geri alınır, deneme sayacı da silinirdi.

---

## c) Canlı güncelleme

| | Realtime (Broadcast) | Kısa aralıklı sorgu (2 sn) |
|---|---|---|
| Güvenlik | Üyelik kanala girerken denetlenir ve önbelleklenir: çıkarılan kişi jetonu yenilenene kadar dinleyebilir. Kanala sır konmamalı | En basit: her istek yetkiden geçer |
| Hız | Anlık | 0–2 sn gecikme |
| Yük (10 kişi, 60 sn'lik oyun, ~6 dk; tahminim) | ~500 RPC + ~2.000 mesaj (tepkiler dahil) | ~1.800 RPC |
| Bağlantı sınırı | Free 200, Pro 10.000 eşzamanlı | Yok |
| Mesaj sınırı | Free 100/sn ve 2M/ay; Pro 2.500/sn ve 5M/ay | API isteği sınırsız; Free 5 GB trafik |
| Ek ücret | 1M mesaj 2,50 $; Pro'da 500'ü aşan her 1.000 bağlantı 10 $ | Free üstü trafik |
| Kopma | Teslim garantisi belgede **bulunamadı**; sınır aşılınca kanal kapanıyor | Sonraki istekte düzelir |

**Öneri: "zil + tek kapı".** Realtime yalnız zil çalar; gerçek durum her zaman `get_room_state`'ten okunur.
- Zil mesajında yalnız sürüm numarası olur (**A13.7 kararı**; olay türü ve koltuk no gönderilmez).
- Zil bağlıyken 10 sn'de bir güvenlik sorgusu; zil yoksa 2 sn'de bir. İstemci geçiş zamanlarını bildiği için o anlarda kendisi de sorar. Realtime tamamen kapansa bile oyun oynanır.
- Mesajı yalnız veritabanı gönderir (`realtime.send`, özel kanal). İstemciye gönderme izni verilmez, sahte zil atılamaz. Gönderim hatası oyunu bozmaz.
- Önce yalnız sorguyla yapılır (A13.1–6), zil sonra eklenir (A13.7).

**Kapasite:** Free'de ~20 dolu oda (200 bağlantı); fazlası kendiliğinden 2 sn'lik sorguya düşer. Halka açılışta Pro gerekir.
**Doğrulanmadı:** Nano/Micro sunucunun saniyede kaç RPC kaldırdığı (belgede yok; A13.12'de ölçülür), veritabanından gönderilen mesajın saniyelik sınıra dahil olduğu (açıkça yazmıyor, dahil saydım).
Kaynaklar (25 Ara 2026): Supabase [Realtime limits](https://supabase.com/docs/guides/realtime/limits), [pricing](https://supabase.com/pricing), [settings](https://supabase.com/docs/guides/realtime/settings), [authorization](https://supabase.com/docs/guides/realtime/authorization), [broadcast](https://supabase.com/docs/guides/realtime/broadcast), [cron](https://supabase.com/docs/guides/cron/quickstart).

---

## Ekranlar: bilgi ve durumlar (görsel tasarım senden)

- **Giriş (`/oda`):** Oda kur / Kod gir. Durumlar: yanlış kod, dolu, oyun başlamış ("Oyun sürüyor, bitince seni içeri alacağız": sayfa açık kaldıkça seyrek aralıkla yeniden dener, oda lobiye dönünce yer varsa kendiliğinden girer; oyun hakkında hiçbir bilgi görmez) **[Ek 6]**, çok deneme, başka odadasın, yeterli fotoğraf yok.
- **Lobi (`/oda/KOD`):** kod, kopyala/paylaş, QR, ayarlar, oyuncular (avatar, ad, misafir, sahip, hazır, bağlantı yok), kişi sayısı. Misafir link ile otomatik adıyla **doğrudan** girer, adını ve avatarını lobide değiştirir. Sahip: başlat, çıkar, ayar. 3-2-1 ayrı durum.
- **Oyun:** mevcut düzen + oyuncu şeridi ("tahmin etti", bağlantı yok), "diğerleri bekleniyor", son 10 sn, tepkiler. İpucu düğmesi ve otomatik öğretici tur yok.
- **Tur sonucu:** cevap, iğneler, tur puanı, sıralama değişimi, en yakın tahmin, geri sayım, sahipte "Şimdi geç".
- **Oyun sonu:** kürsü, tam sıralama, unvanlar, 5 fotoğraf ve hikâyeleri, sonuç kartı, Tekrar oyna / Ayrıl; misafire "Giriş yap".
- **Genel:** yeniden bağlanıyor, oda kapandı, çıkarıldın, hesap başka sekmede açık (iki sekme de çalışır).

**10 saniye yeter mi?** Evet, 10 kişide de; ama hikâye okunmaz, o yüzden hikâye oyun sonunda gösterilir.

| Zaman | Olan |
|---|---|
| 0–0,6 sn | harita herkesi sığdırır |
| 0,6–3,1 | iğneler sırayla düşer (kişi başı 0,25 sn) |
| 3,1–4,0 | doğru yer açılır |
| 4,0–5,4 | tur puanı ve sıralama |
| 5,4–6,0 | en yakın tahmin vurgusu |
| 6,0–10 | okuma, ~4 sn |

Süre sunucuda tek sabittir. Betada kısa gelirse önerim **12 sn**. Geç bağlanan istemci sırayı baştan oynatmaz, olması gereken ana atlar.

**Unvanlar:** veriden saf fonksiyonla; kişi başına en çok bir tane. Örnek: Zaman Yolcusu (yıl puanı), Pusula (konum puanı), Keskin Nişancı (tek en yakın tahmin), Şimşek (en hızlı), Geri Dönüş (en çok sıra atlayan), İstikrarlı.

---

## d) Etkilenen yerler

| Yer | Etki ve çözüm |
|---|---|
| Misafir aktarımı (A7.2) | Kopyalar `games` satırı olduğu için kendiliğinden taşınır. Süren odadaki üyelik **taşınmaz**; odada giriş düğmesi yalnız oyun sonunda. Aynı kimlikle hesaba dönüşmede sorun yok |
| Profil (A7.3) | Sayılır, "Oda" etiketi. Hiç tahmin göndermeyene ve ayrılana kopya yazılmaz |
| Veri indirme | Yalnız bitmiş oyunun kopyası; süren oda dahil edilmez |
| Hesap silme | Önce odadan ayrılır (sahiplik geçer), sonra cascade; `delete_account_cascade` tek yer olarak kalır |
| Misafir temizliği (A10.6) | Oda etkinliği "son etkinlik"e eklenir; yoksa eski misafir oyun ortasında silinebilir |
| Oda temizliği | Yeni cron işi (5 dk): yarım kalanları ilerletir, süresi dolanları siler, kendi eski çalışma kayıtlarını temizler. A10.6b şema kontrolü "tek iş" beklediği için kırılır |
| Günlük | Bugünün günlük fotoğrafları odaya girmez. Odada görülen fotoğraf ileride günlüğe girebilir (mevcut kabul edilmiş sınırla aynı). Serbest oyunda "görülmüş" sayılır |
| Admin | Süren odadaki görselin cevabı kilitlenir (`image_in_use`) |
| CSP ve yönlendirme | `connect-src`'ye yalnız Supabase'in `wss://` adresi; `_redirects` ve `_headers`'a `/oda`, `/oda/*`; `check_site` testleri |
| Giriş dönüşü, Sentry | `sanitizeReturnPath` `/oda/<kod>`'u kabul eder; Sentry'de kod `/oda/:kod` olarak maskelenir |
| Yasal sayfalar | Ad, avatar, tahmin ve puanın odadakilere göründüğü; oda verisinin ≤24 saatte silindiği; kanal mesajlarının Supabase'de 72 saat tutulduğu |
| Eski şema kontrolleri | RPC sayısı 28 → 41 (A13.7 sonrası; tepkiler A13.10'da eklenir): `a8_5` ve `a10_6b` bilerek kırılır (önceki aşamalardaki gibi), README'ye yazılır |
| Panel (sen) | Realtime'da "Allow public access" kapatılır (varsayılan açık), dev ve canlıda. Misafir girişi IP başına 30/saat: kalabalık ortak ağda sınır olabilir |

---

## e) Tehdit → önlem → test

| # | Tehdit | Önlem | Test |
|---|---|---|---|
| O1 | Erken bitiren cevabı/puanı görür | `submit_room_guess` yalnız `accepted`; puan kapanışta hesaplanır | SQL: tur açıkken 14 RPC'nin yanıtında işaretli cevap değerleri aranır |
| O2 | Eski RPC, tablo ya da indirmeyle sızma | Veri `private`'ta; bitene kadar `games` satırı yok | SQL + API betiği: tablolar, `resume_game`, `get_game_summary`, `export_my_data` |
| O3 | Kanaldan sızma | Mesajda yalnız sürüm/olay/koltuk/emoji | Gönderilen her mesajın anahtar kümesi denetlenir |
| O4 | Yabancı kanalı dinler, sahte mesaj atar | Özel kanal, üyelik denetimi, gönderme izni yok | İki hesapla API denemesi |
| O5 | Sonraki fotoğrafı önceden görme | Adres yalnız tur açılınca | countdown ve result yanıtında adres yok |
| O6 | Kod taraması | 6 karakter, 10 dk'da 10 yanlış deneme, tek tip yanıt, ömür, Turnstile | Sayaç geri alınmıyor testi |
| O7 | Oda yığma | Kişi başına 1 etkin oda, saatte 10 oda | SQL |
| O8 | İstemci saatiyle oynama | Zaman parametresi yok; yalnız sunucu saati | Süre sonrası tahmin reddi, geç ilerletmede zamanlar aynı |
| O9 | 11. kişi, çift başlatma, çift atlama, son iki tahmin aynı anda | Oda satırı kilidi + unique + tur numarası | İki oturumlu gerçek yarış betiği |
| O10 | Üye olmayanın ya da sahip olmayanın işlemi | Üyelik ilk denetim; yok/yabancı aynı `room_not_found` | Her RPC × aktör tablosu |
| O11 | Uygunsuz ad, üyeyi taklit | Mevcut ad filtresi, oda içinde benzersiz, "misafir" işareti; başkasının `user_id`'si dönmez | SQL + arayüz |
| O12 | Emoji yağmuru | Sabit liste, sn'de 1 ve 10 sn'de 5 | SQL |
| O14 | Sahip cevabı göstermeden turu geçer | "Şimdi geç" en az 5 sn sonra, sunucuda | SQL: 5 sn'den önce `too_early`, tur değişmez |
| O15 | Sorgu yükü odayı kilitler | Kilitsiz hızlı yol | İki oturum: biri odayı kilitliyken vadesiz `get_room_state` beklemeden döner |
| O13 | Tekrar giriş | Çıkarılan kişi odaya, ayrılan süren oyuna dönemez | SQL |

**Kabul edilen sınırlar:** arkadaşların sesli konuşması; fotoğrafı daha önce görmüş olmak; çıkarılan misafirin yeni hesapla dönmesi; ters görsel arama.

---

## f) Parçalar

Büyüklük: K ≈ 500 satıra kadar, O ≈ 500–1.500, B ≈ 1.500–3.000 (test dahil). Her parça kendi testleriyle biter; sunucu parçalarında kuru deneme → push → testleri sen çalıştırırsın.

| Parça | İçerik | Boy | Bitti sayılır |
|---|---|---|---|
| **A13.1** Sunucu: oda ve lobi | tablolar, kur/katıl/ayrıl/hazır/kimlik/ayar/çıkar, kod sınırı, `get_room_state` (lobi), güvenlik assert | B | SQL testleri + katılma yarışı |
| **A13.2** Sunucu: oyun akışı | başlat, geçiş motoru, tahmin, kapanış ve puan, atla, bitiş, tekrar oyna | B | O1, O5, O8, O9 testleri |
| **A13.3** Sunucu: bağlantılar | kopya, `is_room`, silme, temizlik, `image_in_use`, cron, şema kontrolü, API hile betiği | O | eski SQL testleri de yeşil |
| **A13.4** Dart katmanı | API, modeller, hatalar, `RoomController` (sorgulama, sunucu saati, yeniden bağlanma) | O | ağsız testler |
| **A13.5** Sade giriş + lobi | `/oda`, `/oda/KOD`, QR/paylaş, misafir kimliği, yönlendirmeler, Sentry maskesi | O | iki tarayıcı aynı lobide |
| **A13.6** Sade oyun + sonuç + bitiş | masaüstü ve telefon; süssüz | B | **ilk uçtan uca oyun**, 2–3 cihaz |
| **A13.7** Canlı zil | Realtime izinleri, `realtime.send`, CSP, sorguya düşme | O | Realtime kapalıyken de oyun biter |
| **A13.8** Lobi tasarımı | senin tasarımın, katılma animasyonu, 3-2-1 | O | golden + azaltılmış hareket |
| **A13.9** Tur sonucu tasarımı | çoklu iğne, kamera, sıralama animasyonu, en yakın vurgusu | B | 10 kişiyle ≤ 6 sn |
| **A13.10** Tepkiler | hız sınırlı emoji (RPC dahil) | K | O12 |
| **A13.11** Oyun sonu | kürsü, konfeti (paketsiz), unvanlar, sonuç kartı | O | saf unvan testleri + golden |
| **A13.12** Yayına hazırlık | yasal metin, hile listesi, işletim belgesi, 20 odalık yük denemesi, gerçek telefonlar | O | ölçüm raporu |

**Canlıya geçiş (31 Ara 2026'da değişti):** A13.1–A13.6 canlıya alındı (10 migration + site). Sonraki parçalar dev'de temiz çıkınca ayrı ayrı alınır; A13.7'nin sırası `docs/ops/a13_7_realtime.md`'de. Açılış sırasında acil bir düzeltme gerekirse `main`'den ayrı dalla yapılır, bu dal karışmaz.

A13.12 bitene kadar menüde "Arkadaşlarına karşı" bağlantısı görünmez.

**Başlıca dosyalar:** yeni `supabase/migrations/*_a13_*`, `supabase/tests/a13_*`, `app/lib/features/room/`, `app/lib/core/api/models/room_models.dart`. Değişecek: `game_api.dart`, `supabase_game_api.dart`, `game_error.dart`, `app_router.dart`, `return_path.dart`, `sentry_scrubber.dart`, `map_overlay.dart`, `maplibre_guess_map.dart`, `tools/render_headers.py`, `landing/_redirects`, `landing/_headers`, `docs/security/anti-cheat-checklist.md`.

---

## g) İleride düello

Şema düelloyu şimdiden taşır, çünkü oyun akışı lobiden ayrıdır: düello, `max_players = 2` olan, kodu olmayan ve sahibi bulunmayan bir odadır. Bunun için üç şey baştan böyle kurulur: `rooms`'ta `kind` sütunu (`party`; ileride `duel`) ile kişi sınırı satırda durur, sabit 10 yazılmaz; kod ve sahip boş olabilir, geçişler sahibe bağlı değildir; başlatma mantığı tek bir private fonksiyondadır, düğme yerine eşleştirici de çağırabilir. Eşleştirme kuyruğu, derece puanı ve terk cezası ayrı tablolar olarak eklenir. Şimdi hiçbiri yapılmaz.

---

## Doğrulama

1. **SQL:** her sunucu parçası `begin … rollback` testleri, şema kontrolü ve tüm eski testler. Yarışlar tek oturumda denenemez; iki ayrı bağlantı açan betikle denenir.
2. **Hile denemesi:** `a3_4_api_cheat_check.py`'ye oda bölümü: iki gerçek misafir oturumu, biri tahmin eder, tur kapanmadan her yoldan cevap arar.
3. **Dart:** sahte API ve saatle `RoomController`; `flutter analyze`, `dart format .`, `flutter test`; mevcut golden'lar değişmemeli.
4. **Elle:** 3 cihazla tam oyun; sahibin sekmesini kapat, birini yenile, birinin internetini kes, Realtime'ı kapat. Oyun her durumda bitmeli.
5. **İlk kuru denemede bakılacak varsayımlar:** `postgres`'in `realtime.send` çağırabilmesi ve `realtime.messages`'a politika ekleyebilmesi (A13.7). Olmazsa oyun sorguyla çalışmaya devam eder.
