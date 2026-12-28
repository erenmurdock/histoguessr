# PastPin – oynanan ana sayfa (A12.4)

Statik sayfa (`landing/index.html`). Amaç: ziyaretçi okumadan, ilk ekranda oynayarak oyunu anlasın.
Referans: `ekranlar/` (görünüm) ve `ana_sayfa.html` (ölçü ve metinler; şablon dilinde, çalıştırılmaz ve kopyalanmaz).
Renk ve yazı kuralları: `docs/design/pastpin/TASARIM.md`.

## Bölümler
1. **Mini oyun** (film #0C1530): başlık "Bu fotoğraf hangi yıl çekildi?", üstte ve altta film delikleri (adım 34 px, delik 16×12). Solda beyaz çerçeveli fotoğraf, sağda lacivert kart: 4 yaprak, 1900–2026 kaydırıcı, "Tahmin et".
   Tahminden sonra: doğru yıl yapraklarda döner, "N yıl fark", puan çubuğu, fotoğrafın üstünde yer · yıl ve kaynak, "Gerçek oyuna geç" (→ /oyna) ve "Bir fotoğraf daha" (yalnız ilk fotoğrafta).
2. **Her fotoğraf kendini ele verir** (#E6EBF4): Berlin fotoğrafı üstünde 3 işaret + 3 açıklama + kaynak satırı.
3. **İğneni bırak, mesafeni gör** (beyaz): örnek puan 8.197 (A3.5 yıl eğrisiyle; ekran görüntülerinde eski 6.878) ve harita (524 km).
4. **Nasıl oynamak istersin?** (#172A5C): Günlük oyun (→ /gunluk, gerçek geri sayım) ve Serbest oyun (→ /oyna).
5. **Sonucunu at, cevabı ele verme** (#E6EBF4): örnek skor kartı.
6. **İlk kare seni bekliyor** + alt bilgi.

## Mini oyun kuralları
- Sıra: New York (1973), Sidney (1930). Başlangıç yılı 1950.
- Puan oyundaki formülle: k = max(12, (2026 − yıl) × 0,10), x = fark / k, puan = round(5000 × e^(−x·√x)) (A3.5; ekran görüntüleri eski eğriyi gösterir).
- Yorum: 0 "Tam isabet!", ≤3 "Çok yaklaştın!", ≤12 "Fena değil.", üstü "Zor kareydi. Oyunda ipuçların da var."
- Tamamen tarayıcıda çalışır: sunucuya istek, çerez, kayıt yok.
- Bu üç fotoğraf OYUN HAVUZUNA GİRMEZ (cevapları burada yazıyor).

## Fotoğraflar ve atıf (`fotolar/`, 1600 ve 800 px WebP)
| Dosya | Satır | Lisans |
|---|---|---|
| ny | Dan McCoy, EPA / NARA (ARC 554293), New York, 1973 | Kamu malı |
| sidney | Sidney Limanı Köprüsü yapılırken, 1 Ekim 1930, Wikimedia Commons | Kamu malı (Avustralya) |
| berlin | Aad van der Drift (avddrift), 28 Aralık 1989, https://flickr.com/photos/26365338@N05/14285486046 | CC BY 2.0 (https://creativecommons.org/licenses/by/2.0/) – kırpıldı, işaretler eklendi |

Berlin için ad, lisans bağlantısı ve "değiştirildi" bilgisi ZORUNLU: fotoğrafın altında kısa satır, Kaynaklar sayfasında tam bilgi.
