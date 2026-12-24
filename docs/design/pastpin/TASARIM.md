# PastPin – yeni tasarım (A12)

Bu belge tasarımın tek kaynağıdır. Çelişki olursa sıra: bu belge → `html/` içindeki değerler → `ekranlar/` görüntüleri.
`html/*.dc.html` dosyaları yalnız ÖLÇÜ ve RENK kaynağıdır (inline CSS); çalıştırılmaz, koda kopyalanmaz.

## Uygulama parçaları

| Parça | İçerik |
|---|---|
| A12.1 | Tema (renk, yazı tipi, köşe) ve ürün adı: HistoGuessr → PastPin. Düzen değişmez. |
| A12.2 | Oyun ekranı ve tur sonucu: yeni düzen (masaüstü + telefon), dönen yıl tabelası, köşe haritası |
| A12.3 | Geçişler: film şeridi, sonraki fotoğrafı önceden yükleme, puan tabelası |
| A12.4 | Ana sayfa (`landing/`) ve kalan ekranlar |

## Karakter

Açık zemin, beyaz kartlar, koyu lacivert şeritler. Sarı YALNIZ birincil düğme, seçili öğe ve işaretlerdedir; büyük alan zemini olmaz.
Köşeler keskince, düğmeler düz. Kalın renkli alt kenar, degrade, parlama yok.

## Renkler

Eski tema koyu zeminliydi, yenisi AÇIK zeminli. Sarı, açık zeminde yazı ya da ikon rengi OLAMAZ (beyazda kontrast 1,63).

| Rol | Değer | Not |
|---|---|---|
| background | `#E6EBF4` | sayfa zemini |
| surface | `#FFFFFF` | kart |
| surfaceRaised | `#F3F6FB` | kart içi yükseltilmiş alan, pasif çip |
| border | `#D3DAE8` | dekoratif kenar |
| borderStrong | `#717FA1` | giriş alanı ve denetim kenarı (A12.1: zeminde 3,34, beyazda 4,00, surfaceRaised'de 3,69; testli) |
| text | `#111D3F` | beyazda 16,5 |
| textSecondary | `#475480` | zeminde 6,2 |
| textMuted | `#586385` | |
| accent (dolgu) | `#F6C445` | birincil düğme, seçili öğe |
| onAccent | `#111D3F` | sarı üstünde yazı, 10,2 |
| accentText (YENİ) | `#172A5C` | açık zeminde bağlantı, etkin gezinme, vurgu yazısı ve ikonu |
| dock (YENİ) | `#172A5C` | lacivert şerit, alt çubuk, tanıtım alanı |
| dockRaised (YENİ) | `#2A407C` | lacivert üstünde ikincil düğme |
| onDock (YENİ) | `#FFFFFF` | |
| track (YENİ) | `#637BB8` | lacivert üstünde kaydırıcı izi (A12.1: dock üstünde 3,32; testli. `scoreLow` `#5A72B0` olarak kalır) |
| film (YENİ) | `#0C1530` | film şeridi, fotoğraf arkası, alt bilgi |
| flap / flapText / flapSplit (YENİ) | `#FFFFFF` / `#111D3F` / `#CDD4E3` | dönen tabela |
| roundDone (YENİ) | `#A9C3E6` | oynanmış tur kutusu |
| marker (YENİ) | `#E4573D` | gerçek konum iğnesi ve gerçek yıl işareti; üstünde yazı `#111D3F` |
| success | `#1B7246` | |
| danger | `#A8321B` | |
| puan kareleri (≥4000 / ≥2500 / ≥1000 / altı) | `#F6C445` / `#A9C3E6` / `#5A72B0` / `#34416B` | lacivert kart (`#111D3F`) üstünde |
| harita deniz / kara / kıyı | `#9CC4FF` / `#FFFFFF` / `#1C3FA8` | yalnız yedek harita stili |

QR kutusu her zaman saf beyaz üstüne saf siyah kalır.

### İğne kuralı (A12.1)

- Oyun sırasındaki tahmin iğnesi: sarı (`accent`) dolgu + belirgin lacivert (`#111D3F`) kenar; açık haritada ve sarı yolların üstünde seçilsin diye.
- Kırmızı (`marker`) YALNIZ gerçek konum içindir (tur sonucu). Tasarım görüntüsünde oyun sırasındaki iğnenin kırmızı görünmesi dikkate alınmaz.
- Tur sonucunda tahmin iğnesi beyaz + lacivert kenar; uzaklık hapı sarı dolgu + lacivert yazı.

### Paylaşım kareleri (A12.1)

Paylaşım metnindeki emoji kareleri puan karelerinin sırasını izler: ≥ 4000 🟨, ≥ 2500 🟦, ≥ 1000 🟪, altı ⬛.
Metin kontrastı en az 4,5; büyük yazı, ikon ve denetim kenarı en az 3.

## Yazı tipleri

Dosyalar `fontlar/` içinde (OFL). Fraunces ve Inter kalkar.
- Başlık, düğme, büyük sayı: **Barlow Condensed** 700 (gerekirse 600)
- Metin: **Barlow** 500 (normal), 600, 700
- Barlow dar bir yazıdır: gövde metni Inter 14 ise Barlow 15–16 olmalı. En küçük yazı 13.
- `→` işareti bu yazı tiplerinde YOK: ok için Lucide ikonu kullan.

| Kullanım | Boy |
|---|---|
| Ana başlık | 60–104 |
| Sayfa başlığı | 42–46 |
| Kart başlığı | 24–29 |
| Birincil düğme | 32 (büyük), 24 (orta) |
| Yıl tabelası | 126 (masaüstü), 110 (telefon) |
| Gövde | 16–18 |
| Yardımcı metin | 14–15 |

## Köşe ve boşluk

Kart 8 · düğme 8 · giriş alanı 6 · küçük kutu 5 · tabela 5 (küçük tabela 3) · hap biçimi yalnız kaydırıcı izinde ve ilerleme çubuğunda.
Kart gölgesi yok. Fotoğraf üstünde duran kartlarda da yok, beyaz zemin yeterli.

## Tahmin ekranı, masaüstü (1440×900)

- Fotoğraf: üstte tam genişlik, yükseklik = pencere − 172; `cover`, odak %50 %62.
- Fotoğraf üstünde, 28 px kenar ve 24 px üst boşluk: solda ad, ortada 5 tur kutusu (42×32), sağda puan ve süre tabelası. Kutu yüksekliği 52.
- Sol altta "Tamamını gör" düğmesi (48 px): `cover` ↔ `contain`; `contain` iken zemin `film`.
- Sağ altta harita kartı: genişlik 316, üstüne gelince ya da odak alınca 520 (280 ms). Altında "Nerede?" ve yer adı. Dokunmatikte büyütme düğmesi gerekir.
- Alt şerit 172 px, `dock`: dönem (MÖ/MS), 4 tabela (88×128, aralık 7), "Ne zaman?" + −10/−1/+1/+10 (44 px), kaydırıcı ve cetvel, ipucu (112×72), "Tahmin et" (178×72).

## Tur sonucu, masaüstü

- Solda 804 px fotoğraf, üstünde beyaz cevap kartı ("Doğru cevap", yer · yıl, kaynak satırı).
- Sağda 580 px sütun: harita kartı (1240:760), zaman çizgisi, hikâye.
- Haritada tahmin iğnesi beyaz, gerçek iğne `marker`, kesik çizgi, uzaklık hapı sarı.
- Alt şerit aynı yerde kalır; tabela bu sefer tur puanını gösterir. Zaman ve Yer çubukları, "Sonraki tur".

## Telefon (390×844)

- Üst satır 60 px beyaz: tur kutuları, puan tabelası, süre.
- Fotoğraf 292 px. Altında "Ne zaman? / Nerede?" sekmesi, sonra içerik.
- Tabelalar 114 px yüksek. −10/−1/+1/+10 düğmeleri 48 px. Altta ipucu (66×62) ve "Tahmin et".

## Hareketler

- **Tabela:** değişen her hane `rotateX(-88°) → 0`, 220 ms, ease-out. Değişmeyen hane oynamaz.
- **Film geçişi (≈1,6 sn):** fotoğraf 0,8'e küçülür (0–320 ms); alt ve üstte film delikleri görünür; şerit bir kare kayar (330 ms'de başlar, 850 ms sürer, `cubic-bezier(.6,0,.25,1)`); fotoğraf 1'e büyür. Harita kartı bu sırada aşağı kayıp geri gelir.
- Şerit kayarken yıl tabelası 6 rastgele yıldan geçip başlangıç yılında durur.
- **İğne:** yukarıdan düşer, hafifçe seker, 320 ms.
- `disableAnimations` açıksa hepsi anında son hâline geçer.
- Geçiş, sunucu yanıtını beklemeyi uzatmaz; süreli turda sayaç, fotoğraf görünmeden akıyorsa oyuncu zarar görür (A12.3'te ele alınacak).

## Ana sayfa

Bölümler: lacivert tanıtım (başlık, "Oynamaya başla", dönen yıl) → kayan film şeridi (3 fotoğraf) → "Bir tur nasıl geçer?" → "Her gün 5 yeni kare" → alt bilgi.
Fotoğraflar `fotolar/` içinde, 1800 px. Yanlarına yer ve yıl YAZILMAZ. Kaynakları "Kaynaklar" sayfasında yer alır:

| Dosya | Eser | Lisans |
|---|---|---|
| berlin.jpg | Berlin Duvarı, 28 Aralık 1989, Aad van der Drift | CC BY 2.0 (yayından önce dosya sayfasından doğrulanacak) |
| sidney.jpg | Sidney vapurları ve köprü, 1 Ekim 1930 | yayından önce doğrulanacak |
| ny.jpg | 6. Cadde ve 32. Sokak, New York, Nisan 1973, Dan McCoy (EPA / NARA 554293) | yayından önce doğrulanacak |
