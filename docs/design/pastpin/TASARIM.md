# PastPin – yeni tasarım (A12)

Bu belge tasarımın tek kaynağıdır. Çelişki olursa sıra: bu belge → `html/` içindeki değerler → `ekranlar/` görüntüleri.
`html/*.dc.html` dosyaları yalnız ÖLÇÜ ve RENK kaynağıdır (inline CSS); çalıştırılmaz, koda kopyalanmaz.

## Uygulama parçaları

| Parça | İçerik |
|---|---|
| A12.1 | Tema (renk, yazı tipi, köşe) ve ürün adı: HistoGuessr → PastPin. Düzen değişmez. |
| A12.2 | Oyun ekranı ve tur sonucu: yeni düzen (masaüstü film karesi + sağ kart sütunu, telefon), dönen yıl tabelası |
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

## Tahmin ekranı, masaüstü (referans `ekranlar/06_masaustu_yeni_duzen.png`)

Genişlik ≥ 900 ve yükseklik ≥ 500. Üst bar ve alt şerit (dock) YOK; iki sütun pencere yüksekliğini tam doldurur. Zemin `film`. Kenar 18, sütun arası 16, kartlar arası 12.

- **Sol: film karesi** (`FilmFrame`, dekoratif, Semantics dışı). Fotoğraf 4 px beyaz çerçeveli, köşe `card`, kalan genişliğin tamamı. Üstünde ve altında birer sıra film deliği: 16×12, `background` rengi, adım 34 (bir deliğin başından diğerinin başına: delik 16 + boşluk 18; son delik sütunun sonuna tam yaslanacak şekilde adım hafifçe esner, sağ uçta yarım delik yok), sol pencere kenarından sütunun sonuna. Pencere yüksekliği < 600 ise delikler gizlenir, yeri fotoğrafa kalır. A12.3'te şerit kayacak (`FilmFrame.offset`).
- **Fotoğraf yerleşimi:** görünen pay (cover'da) = min(r, R) / max(r, R); ≥ %45 ise `cover` (çerçeveyi doldurur, kırpılan yer sürüklenerek görülür, kenardan dışarı kaymaz), değilse ve her zaman dikey fotoğrafta `contain` + boş yanlarda aynı fotoğrafın bulanık, koyultulmuş kopyası (ek ağ isteği yok). Çerçevede düz boş alan görünmez.
- **Fotoğraf üstü:** solda ad kutusu ve altında tür etiketi, sağ üstte "?" (öğretici tur), sol altta yakınlaştır / uzaklaştır / "Tamamını gör" (yatay). İpucu paneli (≤ 340) solda, ad kutusunun altında; içeride kayar, daraltılabilir.
- **Sağ sütun** genişliği clamp(pencere × 0,27, 330, 430); ayrı kartlar, yukarıdan aşağı:
  1. Beyaz kart: 5 tur kutusu + "Puan" tabelası (küçük tabela, en az 4 yaprak) + süreli turda süre: telefondaki gibi sarı (`accent`) kutu, `onAccent` yazı, tabela değil; puanla arasında en az 12 px (900 px genişlikte de sığar).
  2. Lacivert (`dock`) kart "Ne zaman?": başlık + "5.000 puan", dönem (MÖ/MS) + 4 yaprak (en çok 120 yükseklik), kaydırıcı ve cetvel, −10/−1/+1/+10.
  3. Beyaz kart "Nerede?": koordinat/yer adı + "5.000 puan", harita (kalan yüksekliği alır, en az 120).
  4. İpucu düğmesi (beyaz, "İpucu −500"; dar sütunda yalnız ikon) + "Tahmin et" (sarı). Devre dışı "Tahmin et" ve devre dışı ipucu (telefonda da): `dockRaised` zemin + `roundDone` yazı, soluklaştırma yok.
- **Harita büyütme:** üstüne gelince büyüme YOK. Yalnız büyüt düğmesi (harita sol üstü): harita sağ alttan sola/yukarı, fotoğraf alanının %65'ine açılır (yardım satırının altında kalır); ikinci basış ya da Esc küçültür, odak düğmeye döner. Kartta yer tutucu kalır. Tek harita örneği; animasyon boyunca harita sabit boyutta çizilir (yalnız kırpma açılır/kapanır).
- **Alçak pencere** (sırayla): boşluklar ve kart iç boşlukları küçülür → yaprak boyu küçülür → "5.000 puan" ve kart başlıkları gizlenir (Semantics'te kalır) → en küçük boylar. Harita en az 120. 900×500'de sayfa kaymaz, taşmaz.
- Harita yönlendirmesi: "Haritaya tıkla, iğneni bırak" (telefonda "Haritaya dokun…").

## Tur sonucu, masaüstü

Aynı iskelet ve film karesi.
- Fotoğrafın sol altında beyaz cevap kartı (en çok 460): "Doğru cevap" (`danger`), yer · yıl (Barlow Condensed), kaynak/lisans satırı, hikâyenin ilk 2 satırı + "Devamını oku" (diyalog), varsa "İpuçları" düğmesi (ipucu panelini açar/kapatır). Fotoğraf düğmeleri sonuçta sağ üstte.
- Sağ sütun: (1) tur kutuları + toplam puan; (2) lacivert kart: tur puanı tabelası ("7.590", yaprak en çok 0,8 × yükseklik genişlikte; süre dolunca tek "0") + "/ 10.000 puan" ve varsa "İpucu −500"; (3) beyaz "Zaman": başlığın yanında yıl farkı ("7 yıl fark", "Tam isabet", "Aralıkta"), sağda puan; çubuk, zaman çizgisi; (4) beyaz "Konum": puan, çubuk, iki iğneli harita (kalan yükseklik, en az 140); (5) "Sonraki tur" / "Sonuçları gör".
- Haritada tahmin iğnesi beyaz, gerçek iğne `marker`, kesik çizgi, uzaklık hapı sarı. Kamera payı etiket haplarının ölçüsünden hesaplanır (kenar başına en çok %35). Kamera durunca etiketler yerleştirilir: önce iğnenin üstü, sonra altı/sağı/solu; iki nokta çok yakınsa iki iğnenin üstüne/altına, gerekirse bir sıra daha dışarı; uzaklık hapı çizginin ortasında ya da yanında. Etiketler birbirine, iğnelere, büyüt ve +/− düğmelerine ve atfa binmez, haritadan taşmaz.
- Alçak pencerede önce boşluklar, yapraklar ve başlıklar küçülür; harita 140'ın altına inecekse zaman çizgisi gizlenir (1536×730'da görünür); "Sonraki tur" hep görünür.
- "Süre doldu": aynı iskelet, lacivert kartta "0", altında "Süre doldu" kartı "Sonraki tur"a kadar kalan yüksekliği doldurur; saat ikonu, başlık ve metin ortada.
- Şimdiki tur kutusu sonuçta da sarı kalır (referans 02/04).

## Telefon (390×844)

- Üst satır 60 px beyaz: tur kutuları, puan tabelası, süre (yalnız tahminde).
- A12.4b: geçerli referans `kalan_ekranlar/ekranlar/07_*.png`; fotoğraf denetimlerden kalan yüksekliğin tamamını alır, kırpılan kısım parmakla kaydırılır, harita düğmesi aynı haritayı tam ekran açar. Aşağıdaki ölçüler bununla değişti.
- Tahmin: (eski A12.2) fotoğraf ≈ %34 (390×844'te ≈ 290). Altında "Ne zaman? / Nerede?" sekmesi, sonra içerik. Tabelalar 114 px yüksek, −10/−1/+1/+10 48 px. Altta ipucu (66×62) ve "Tahmin et".
- Sonuç (A12.4b): cevap kartı fotoğrafın İÇİNDE sol altta, tek satır puan kartı, 212 px harita; etiketler ve km haritada, sığmazsa km "Yer" çubuğunda. Eski A12.2 hâli (referans `ekranlar/04_telefon_sonuc.png`): fotoğraf ≈ %23 (en az 140) + alt kenarından 12 px taşan beyaz cevap kartı ("Doğru cevap", yer · yıl, kaynak); lacivert puan kartı (yapraklar 50×70, kısa ekranda 52; "puan bu tur", varsa "İpucu −500"; Zaman ve Yer çubukları yan yana); harita kartı (en az 170, sığmazsa orta bölüm kayar); eylem satırı sabit: "Hikâye" (hikâye yoksa ampul "İpuçları") + sarı "Sonraki tur". Yatayda fotoğraf solda, kartlar sağda; puan kartı kompakt (tek satır: yapraklar ve ipucu cezası solda, Zaman/Yer çubukları sağda), harita kaydırmadan tam görünür (844×390).
- Süre telefonda ve masaüstünde aynı sarı kutu.

## Hareketler

- **Tabela:** değişen her hane `rotateX(-88°) → 0`, 220 ms, ease-out. Değişmeyen hane oynamaz.
- **Film geçişi (≈1,6 sn):** fotoğraf 0,8'e küçülür (0–320 ms); alt ve üstte film delikleri görünür; şerit bir kare kayar (330 ms'de başlar, 850 ms sürer, `cubic-bezier(.6,0,.25,1)`); fotoğraf 1'e büyür. Harita kartı bu sırada aşağı kayıp geri gelir.
- Şerit kayarken yıl tabelası 6 rastgele yıldan geçip başlangıç yılında durur.
- **İğne:** yukarıdan düşer, hafifçe seker, 320 ms.
- `disableAnimations` açıksa hepsi anında son hâline geçer.
- Geçiş, sunucu yanıtını beklemeyi uzatmaz; süreli turda sayaç, fotoğraf görünmeden akıyorsa oyuncu zarar görür (A12.3'te ele alınacak).

## Ana sayfa

`/` için geçerli tasarım `kalan_ekranlar/` 08 (A12.4b, film şeridi); `/nasil-oynanir` için `ana_sayfa/ANA_SAYFA.md` (A12.4a, oynanan sayfa); fotoğrafların lisansları doğrulandı, atıflar `landing/kaynaklar.html` "Ana sayfadaki fotoğraflar" bölümünde.
