# PastPin – Oda modu çizimleri (kullanıcı onaylı, 25 Aralık 2026)

Her ekranın `.png` görüntüsü ve değerlerin okunacağı `.html` dosyası var. Renk, ölçü, yazı ve metin için HTML esas alınır.
HTML'deki `img/...` görselleri pakette yok: avatarlar uygulamada zaten var, fotoğraf ve harita örnektir.

| Dosya | Ekran | Boyut |
|---|---|---|
| `Giris` | 1 · Oda kur ya da kodla gir | 1536×730 |
| `Main` | 2 · Lobi | 1536×730 |
| `Geri` | 3 · Geri sayım (3-2-1) | 1536×730 |
| `Oyun` | 4 · Oyun | 1536×730 |
| `Bekle` | 5 · Tahmin ettin, bekliyorsun | 1536×730 |
| `Sonuc` | 6 · Tur sonucu | 1536×730 |
| `Bitis` | 7 · Kürsü | 1536×730 |
| `TGiris`, `TLobi`, `TOyun`, `TSonuc`, `TBitis` | 8–12 · Telefon | 390×844 |

## Bilerek böyle
- Oda oyununda ipucu düğmesi yok.
- Hikâyeler tur sonucunda değil, oyun sonunda.
- Boş koltuklar "Arkadaşını çağır" olarak görünür; ekranda göze batan boş alan bırakılmaz (kullanıcının değişmez isteği).
- "Hazır" yalnız bilgidir; sahip herkesi beklemeden başlatabilir.
- Örneklerdeki kişi adları, puanlar, kod ve QR uydurmadır.

## Çizilmeyen durumlar (aynı görünüm diliyle türetilir, planda gösterilir)
- Telefonda geri sayım ve "bekliyorsun" ekranı.
- Bağlanıyor / yeniden bağlanıyor.
- Kod bulunamadı ya da oda kapandı, oda dolu, çok deneme, başka odadasın, oyun sürüyor (bekleme), çıkarıldın, oda kapandı.
- Ad ve avatar değiştirme, ayar değiştirme, oyuncu çıkarma onayı.
- Sahip olmayan oyuncunun lobisi (başlat düğmesi yerine "Hazırım").
