# PastPin – kalan ekranlar (A12.4b)

`ekranlar/` = onaylı görünüm. `html/` + `s.css` = yalnız ÖLÇÜ ve RENK kaynağı (çalıştırılmaz, koda kopyalanmaz; fotoğraf ve font yolları kırıktır).
Renk ve yazı kuralları: `docs/design/pastpin/TASARIM.md`. Masaüstü görüntüleri 1536×730, telefon 390×844 (07'lerde ayrıca 390×664).
Fotoğraf, ad ve sayılar ÖRNEKTİR.

## Ortak kurallar
- **Boş yer yok.** Seçenekler eşit genişlikte ızgarada, satırı doldurur; yarım kalan satır olmaz. Fazla yükseklik kartlara ve kutulara dağılır.
- İçerik genişliği min(100% − 96 px, 1680 px); telefonda kenar 18 px.
- ≥ 900 px genişlik ve ≥ 650 px yükseklikte 01, 02, 03 ve 06 dikey kaydırmasız sığar. 04 ve 05 1536×730'da kaydırmasız; içerik uzarsa (uzun başlık, yedi haneli dil farkı) kaydırılabilir.
- Üst çubuk koyu (`film`): PastPin (→ ana sayfa), Oyna, Günlük, Giriş yap ya da avatar. Etkin sayfa sarı alt çizgi. Altında film delikleri (adım 34, delik 16×12, köşe 4).
- Sayılar dönen yaprakla (oyundaki bileşen); değer değişince yalnız değişen hane döner. Azaltılmış harekette dönüş ve kayma yok.
- Dokunma alanı ≥ 44 px, metin kontrastı ≥ 4,5, klavye odağı görünür.

## 01 Oyun kurma (/oyna)
- Solda beyaz kart: Dönem (7 eşit kutu), Bölge (8), Fotoğraf türü (3) ve Tur süresi (4) yan yana.
- Sağda lacivert kart: uyan fotoğraf sayısı yapraklarla (sayının hanesi kadar yaprak), seçim özeti, büyük "Oyunu başlat".
- 5'ten az uyan varsa düğme kapalı, nedeni yazılı. Sayım yüklenirken yapraklar soluk.
- Telefon: üstte 3 fotoğraflı film şeridi (kendiliğinden yavaşça yana kayar), seçenekler, altta SABİT çubuk (sayı + düğme). Şerit yalnız telefonda.

## 02 Günlük, başlamadı (/gunluk)
- 5 numaralı film karesi. GERÇEK FOTOĞRAF YOK, istek de yok (cevap sızar).
- Devam eden oyun: oynanan kareler 03'teki gibi puanlı, kalanlar numaralı; düğme "Devam et".

## 03 Günlük, bitti
- Karelerde tur puanı ve Yıl / Yer çubukları (yalnız get_daily_status verisi). Altta toplam, kısa metin, "Sonucu paylaş", "Cevapları gör". En altta geri sayım.

## 04 Oyun sonu
- Üstte koyu alan: toplam (yaprak), 10 puan karesi + 4 paylaşım düğmesi, "Yeniden oyna" ve misafirse "Skorunu kaydet".
- Altta oynanan 5 fotoğraf kart olarak: fotoğraf + tur puanı, doğru cevap, senin tahminin, yıl farkı, uzaklık, Yıl / Yer çubukları, "Hikâyesi" (diyalog). Eski tablo kalkar.
- Süre dolan tur: "Tahmin yok". İpucu cezası varsa kartta "İpucu −500".
- "İndir": skor kartı görselinin önizlemesi açılır, oradan indirilir.
- Günlük oyunda "Yeniden oyna" yerine "Günlük sayfasına dön".

## 05 Profil
- Üst: avatar, ad, "Adını ve avatarını değiştir" (mevcut kimlik formunu diyalogda / telefonda tam ekranda açar), 4 sayı yapraklarla.
- Alt: dönem çubukları, son oyunlar, ayarlar (dil, verilerimi indir, çıkış, hesabı sil, yasal bağlantılar; adminse yönetici paneli).

## 06 Giriş
- Masaüstü: solda taksi fotoğrafı ve kısa metin, sağda form. Telefon: üstte fotoğraf şeridi, altta form.
- Bütün mevcut durumlar aynı kabukta: gönderildi, hata, yeniden doğrulama, hesap çakışması.

## 07 Telefon oyun ekranı
- Denetimler doğal yüksekliğinde durur, KALAN YÜKSEKLİĞİN TAMAMI FOTOĞRAFIN. 390×844'te fotoğraf ≈ 412, 390×664'te ≈ 280 px.
- Yıl ve harita alanı aynı yükseklikte (≈ 226; alçak ekranda 178), sekme değişince hiçbir şey zıplamaz.
- Fotoğraf çerçeveyi kaplar; taşan kısım parmakla kaydırılarak görülür (yatay fotoğrafta yana). Tam ekran düğmesi kalır.
- Sonuç: fotoğraf ≈ 405 px, cevap kartı fotoğrafın İÇİNDE sol altta. Puan tek satırlık ince kart: küçük yapraklar + Zaman / Yer çubukları. Harita ≈ 212 px.

## 08 Ana sayfa (film şeritli, `/`)
- Masaüstü görüntünün AYNISI (kullanıcı onaylı). Tek ek: menüye "Nasıl oynanır?" (→ /nasil-oynanir).
- Film şeridi yavaşça kayar (kesintisiz döngü), yıl yaprakları 2,6 sn'de bir değişir: 1973, 1930, 1989, 1862, 1905.
- Bugünkü oynanan sayfa AYNEN `/nasil-oynanir` olur.
