# Tasarım 12 – Admin görsel formu (A8.3c)

Kaynak: tasarım kanvası, `project/AdminEdit.dc.html` (1440×1240, masaüstü). Değerler kanvastan birebir çıkarıldı.
Kanvas ile A8.3a/b gerçekliği arasındaki farklar **§9**'da; çelişkide **§9 ve veritabanı kazanır**, kanvas değil.

## 1. Token eşlemesi (yeni renk YOK)

| Kanvas | Token |
|---|---|
| #15120E | zemin (sayfa + input dolgusu) |
| #1F1A14 | yüzey (bölüm kartları) |
| #2A2116 | yükseltilmiş (seçili menü, ikincil düğme) |
| #3A3127 | kenar (kartlar, ayırıcı, pasif segment) |
| #5A4527 | güçlü kenar (input, seçili menü, dashed yükle düğmesi) |
| #E3A945 / #1A140C | vurgu / vurgu üstü yazı |
| #F0C072 | vurgu açık (bağlantı hover, durum rozet yazısı) – token'da yoksa **ekleme, sor** |
| #EFE7D6 / #CFC4AE / #B5A88F | yazı birincil / ikincil / soluk |

Fontlar: başlıklar Fraunces 700, geri kalan Inter.

## 2. Sayfa iskeleti

- Sol menü: mevcut admin kabuğu (A8.1/A8.2) aynen; "Görseller" seçili. Yeni kabuk yazılmaz.
- `main` padding: 24 üst, 32 yan, 40 alt; dikey boşluk 20.
- Üst şerit (wrap, space-between, gap 16):
  - Breadcrumb: 13 px, #B5A88F, "Görseller / HG-0146" (Görseller bağlantı).
  - Başlık: Fraunces 32/700 + durum rozeti (yükseklik 26, yatay 10, radius 999, 1 px #E3A945 kenar, yazı #F0C072 12/700).
  - Durum düğmeleri (gap 10, yükseklik 46, radius 10, 14 px):
    - "Taslak olarak kaydet": şeffaf, kenar #3A3127, 600.
    - "Kontrole gönder": #2A2116 zemin, kenar #5A4527, 600.
    - "Yayınla": #E3A945 zemin, #1A140C yazı, 700, yatay 20.
- İki sütun (wrap, gap 20, üstten hizalı):
  - Sol: flex 1 1 420 (görsel sütunu), iç gap 14.
  - Sağ: flex 999 1 560 (form sütunu), iç gap 16.
  - Dar ekranda sol sütun üstte, form altta.

## 3. Sol sütun

1. Görsel önizleme: oran 3:2, radius 14, kenar 1 px #3A3127, `cover`.
2. "Görseli değiştir" düğmesi: yükseklik 48, radius 10, **1 px dashed #5A4527**, şeffaf, 14/600, solda 16 px yükleme ikonu (yukarı ok + taban çizgisi), gap 8.
3. "Dosya kontrolleri" kartı: yüzey, radius 14, padding 16, gap 10; başlık 15/700 (Inter); liste 14 px, gap 8, her satırda 16 px vurgu renkli onay ikonu (stroke 2.5).
4. "Oyuncu gözünden önizle" bağlantısı: min 44 yükseklik, 14/600, vurgu rengi, sağda ok ikonu.

## 4. Bölüm kartı (sağ sütundaki tüm bölümler)

- Yüzey #1F1A14, kenar 1 px #3A3127, radius 14, padding 20, iç gap 14.
- Başlık: Fraunces 20/700. Sağında isteğe bağlı açıklama: 12 px #B5A88F (baseline hizalı, space-between).
- Alan grid'i: 2 eşit sütun, gap 12 (ipucu kartları: 3 sütun, gap 10). Dar ekranda tek sütun.

## 5. Form öğeleri

| Öğe | Değer |
|---|---|
| Etiket | 13/600, #EFE7D6, alanla arası 6 |
| Text/number input | yükseklik 44, yatay padding 12, radius 10, kenar 1 px #5A4527, dolgu #15120E, 14/500 (yıl alanları 15/600) |
| Select | input ile aynı, yatay padding 10 |
| Textarea | padding 10×12, radius 10, 14/500, satır 1.5, dikey büyür |
| Segment (tür seçimi) | 2 eşit sütun, gap 6, min yükseklik 44, radius 10, 13/600. Seçili: #E3A945 zemin + kenar, #1A140C yazı. Pasif: şeffaf, kenar #3A3127, #EFE7D6 yazı. Radyo semantiği |
| Onay kutusu | 20×20, accent #E3A945, satır min 40 (Flutter'da dokunma alanı ≥44), gap 10, 14 px |
| Fieldset | padding 12×14, radius 10, kenar #3A3127, legend 13/600 |
| Kaydırıcı | accent #E3A945, tam genişlik |
| Yardım metni | 12 px, satır 1.5, #B5A88F |
| Bilgi kutusu | padding 12×14, radius 10, zemin #15120E, kenar #3A3127, 13 px #CFC4AE, değerler kalın #EFE7D6; wrap, gap 6×20 |

## 6. Bölümler (kanvastaki sıra)

1. **Temel bilgiler**: Başlık ("oyuncu görmez"), Görsel türü (Gerçek fotoğraf / AI canlandırma segmenti), Dönem (select), Bölge (select).
2. **Zaman**: sağ açıklama "MÖ yıllar astronomik sayıyla girilir: MÖ 1 = 0, MÖ 500 = −499."; En erken yıl / En geç yıl; altında canlı bilgi kutusu: "Tolerans k", "Aralık içi", "5 yıl dışarıda", "20 yıl dışarıda" puanları.
3. **Konum**: solda harita (oran 11:6, radius 10, kenar #5A4527; flex 1 1 280), sağda (flex 1 1 200) Enlem/Boylam (2 sütun, gap 8, padding 10), "Kabul yarıçapı: N km" kaydırıcısı (1–100) ve yardım metni. Haritada pin vurgu rengi, yarıçap dairesi vurgu %20 dolgu + 1 px kenar.
4. **Kaynak ve lisans**: tür = gerçek ise: Kaynak bağlantısı (2 sütun kaplar), Eser sahibi, Lisans (select). Tür = AI ise: Model, Üretim tarihi, Prompt (textarea, 3 satır), "Tarihsel kontrol (yayından önce zorunlu)" fieldset'i (3 onay: kıyafet / mimari / araç-eşya-yazı).
5. **İpucu kartları**: sağ açıklama "Sonuç ekranında gösterilir"; 3 sütun; her kart: etiket 12/600 #B5A88F, başlık input (yükseklik 40, radius 8, 13/600), açıklama textarea (2 satır, radius 8, kenar #3A3127, 13/500 #CFC4AE).

## 7. Mikro metinler (kanvastan)

Sayfa: "Görseller", "Görseli değiştir", "Dosya kontrolleri", "Oyuncu gözünden önizle", "Taslak olarak kaydet", "Kontrole gönder", "Yayınla", durum rozeti "Kontrolde".
Yardım: "Bu yarıçap içindeki tahminler tam puan alır. Şehir meydanı için 1 km, belirsiz kırsal sahne için 50 km önerilir."
Tüm metinler l10n'a (TR/EN) gider.

## 8. Erişilebilirlik

Her alanın görünür etiketi; segment radyo grubu olarak duyurulur; ikon-yalnız öğe yok; dokunma hedefleri ≥44; klavye ile tüm alanlar ve düğmeler sırayla gezilebilir.

## 9. Kanvasta OLMAYAN ya da GÜNCEL OLMAYANLAR (A8.3a/b'ye göre)

Kanvas A8.3a'dan önce çizildi. Eksikler aynı bölüm kartı ve form öğeleriyle (§4–5) eklenir, yeni görsel dil icat edilmez:

| Konu | Karar |
|---|---|
| Dönem / bölge seçenekleri | Kanvastaki listeler örnek. **Veritabanındaki değerler** kullanılır (enum/check ne diyorsa). |
| Ülke alanı | Kanvasta yok. "Temel bilgiler"e, Bölge'nin yanına eklenir (DB'deki biçimle). |
| Tolerans/puan önizlemesi | Kanvastaki formül (`k = max(5, (2026−orta)·0,05)`) örnek. **A3'teki gerçek puanlama** (Dart tarafında varsa o fonksiyon) kullanılır; yoksa önizleme şimdilik çıkarılır, uydurulmaz. |
| Dosya kontrolleri listesi | "480, 1280, 2048 px" eski. Gerçek: A8.3b işlem hattı (`full/` + `thumb/` WebP, EXIF/ICCP temizliği, gerçek boyutlar). Satırlar A8.3b sonucundan gelir; yayın eşiği uzun kenar ≥1600 (taslak ≥1000) burada görünür. |
| Hikâye (tr zorunlu, en isteğe bağlı) + hikâye kaynağı linki | Yeni bölüm kartı "Hikâye", İpucu kartları'ndan sonra. TR/EN iki textarea. |
| Etiketler (serbest slug, ≤10) | Yeni bölüm kartı "Etiketler": input + çip listesi; çip = yükseltilmiş zemin, kenar #5A4527, radius 999, kaldır düğmesi `aria-label`'lı ve ≥44 dokunma alanı. |
| AI `ai_prompt` | Kanvastaki "Prompt" alanı = `ai_prompt`. |
| Kaynak adı (kurum) | A8.3a'daki kaynak adı alanı "Kaynak ve lisans"a eklenir. |
| "Yayın kontrolü" kartı | Yeni; **sol sütunda, Dosya kontrolleri'nin altında**, aynı görünüm. Her yayın şartı satırı: karşılanıyorsa vurgu onay ikonu, karşılanmıyorsa soluk renkte boş daire/çarpı + kısa neden. "Yayınla" şartlar tamamlanmadan devre dışı. Şartların doğrusu sunucu (RPC hatası); kart yalnız yol gösterir. |
| Durum düğmeleri | DB'deki durum geçişlerine göre gösterilir (`admin_set_image_status`). Arşivle düğmesi ikincil stilde. Yayındaki/oynanmış görselde çekirdek alanlar salt okunur (K4) + açıklama "Değiştirmek için arşivle ve yenisini ekle". |
| Çakışma (`revision`) | Kaydetmede çakışma hatası → sayfa üstünde uyarı kutusu (bilgi kutusu stili, kenar #E3A945) + "Yeniden yükle". |
| Harita | Kanvastaki SVG yer tutucu. Gerçekte maplibre + OpenFreeMap (oyundaki harita bileşeni), tıklayınca pin, enlem/boylam alanlarıyla iki yönlü. |
| Saydam PNG zemini | **[KARAR BEKLİYOR]** — §10. |
| Yeni görsel (`/admin/gorsel/yeni`) | Aynı düzen; görsel yokken sol sütunda 3:2 boş alan (dashed #5A4527) + "Görsel seç"; breadcrumb "Görseller / Yeni görsel"; durum rozeti yok. |

## 10. Açık kararlar

1. Saydam PNG hangi zemine düzleştirilir: siyah / beyaz.
2. Türkçe hikâye yayın için zorunlu mu (şimdiki DB kuralı) yoksa yalnız uyarı mı.
