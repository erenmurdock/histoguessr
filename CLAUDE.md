# HistoGuessr – Proje Kuralları (Claude Code için)

Bu dosyayı her oturumun başında oku. Buradaki kurallar, kullanıcının o anki promptuyla çelişmediği sürece her zaman geçerlidir.

## Proje

HistoGuessr yalnızca web sitesi olarak çalışan bir tahmin oyunudur. Oyuncu tarihi bir görsel görür (gerçek arşiv fotoğrafı ya da AI canlandırması), görselin yılını ve haritaya iğne bırakarak konumunu tahmin eder. Puanı sunucudaki bir algoritma hesaplar.

İlk sürümün kapsamı: giriş ve profil, Günlük Meydan Okuma, Serbest Oyun (dönem, bölge, görsel türü, süre filtreleri), yönetici paneli.
İlk sürümde OLMAYACAKLAR: Anakronizm Avcısı modu, abonelik ve ödeme, Düello, Sınıf Modu.

## Kesinleşmiş kararlar

- Arayüz: Flutter Web (`app/` klasörü). Flutter 3.47.9 stable.
- Backend: Supabase (Postgres, Auth, Edge Functions). Geliştirme projesi: `histoguessr-dev` (Frankfurt). Canlı proje yayına yakın açılacak.
- Görsel depolama: Cloudflare R2.
- Harita: Protomaps (PMTiles, R2'de barındırılır), Flutter tarafında flutter_map.
- Yayınlama: Cloudflare Pages.
- Yerel Supabase/Docker kullanılmıyor; geliştirme buluttaki dev projesine karşı yapılır.
- Site ileride ticari olacak (abonelik). Seçilen tüm servis ve paketlerin lisansı ticari kullanıma uygun olmalı.

## Klasör yapısı

- `app/` – Flutter web uygulaması
- `supabase/` – migration dosyaları ve Edge Functions
- `landing/` – statik tanıtım sayfası (HTML)
- `content/` – görsel listesi, lisans kayıtları, yükleme betiği

## Mimari ve güvenlik kuralları

1. Puan YALNIZCA sunucuda hesaplanır. Doğru cevap (yıl aralığı, koordinat) tahmin gönderilmeden istemciye hiçbir yanıtta gitmez.
2. Doğru cevaplar ayrı bir tabloda tutulur; istemcinin bu tabloya hiçbir erişimi yoktur.
3. Her tabloda RLS açıktır. Yeni bir tablo için RLS kuralı yazılmadan iş bitmiş sayılmaz.
4. Görsel dosyalarının adında ve EXIF verisinde tarih ya da konum bilgisi bulunmaz.
5. Her tura yalnızca bir tahmin kabul edilir; tur süresi sunucuda kontrol edilir.

## Puanlama (değiştirmeden önce kullanıcıya sor)

- Tur başına en fazla 10.000 puan: 5.000 yıl + 5.000 konum.
- Yıl: hata = tahminin [yearMin, yearMax] aralığına uzaklığı (aralık içindeyse 0). k = max(5, (2026 − aralığın ortası) × 0,05). Puan = round(5000 × e^(−hata / k)).
- Konum: haversine mesafesi (km). Etkili hata = max(0, mesafe − kabul yarıçapı). Puan = round(5000 × e^(−etkili hata / D)). Dünya modunda D = 1500.
- İpucu başına 500 puan düşülür; toplam puan 0'ın altına inmez.
- Yıllar astronomik numaralandırmayla saklanır (MÖ 1 = 0, MÖ 500 = −499); arayüzde "MÖ 500" olarak gösterilir.

## Tasarım

- Ekranların tasarımı hazırdır; uygulama tasarıma birebir benzemelidir. Tasarım değerleri promptlarda verilir.
- Renk, yazı tipi, boşluk ve köşe değerleri yalnızca tema dosyasında tanımlanır. Ekran kodunda doğrudan renk kodu ya da ölçü yazılmaz.
- Ana renkler: zemin #15120E, kart #1F1A14, kenarlık #3A3127, vurgu #E3A945, metin #EFE7D6, ikincil metin #B5A88F. Yazı tipleri: başlıklar Fraunces (projede yalnızca 700/Bold var; başka ağırlık kullanma), metin Inter (400, 500, 600, 700).
- Arayüz metinleri Türkçe ve İngilizce olarak dil dosyalarında tutulur; kodda sabit metin yazılmaz.
- İkonlar yalnızca Lucide'dan kullanılır.
- Ekranlar yalnızca lib/core/widgets bileşenleriyle kurulur; yeni bir ortak görünüm gerekirse önce bileşen olarak eklenir.

## Çalışma kuralları

- Kullanıcıyla Türkçe konuş. Kod, değişken ve dosya adları İngilizce olsun.
- Yalnızca promptta istenen kapsamda çalış. Kapsam dışı bir şeyi gerekli görürsen yapma, öner ve sor.
- Büyük işlerde koda başlamadan önce plan çıkar ve belirsiz noktaları sor.
- Her parçada test yaz ve çalıştır. İş bitmeden önce şunlar temiz olmalı: `flutter analyze` (uyarı yok), `dart format .`, `flutter test`.
- Kullanıcı Windows ve PowerShell kullanıyor; komutları buna göre ver.
- lib/dev/ altındaki geliştirici sayfaları dil dosyası kuralından muaftır ve yayında gösterilmez.
- Golden testler kırılırsa --update-goldens çalıştırmadan önce kullanıcıya hangi görüntünün neden değiştiğini bildir ve onay al.
- Golden komutları (app/ içinde): `flutter test --tags golden` · `flutter test --exclude-tags golden` · `flutter test --update-goldens --tags golden`

## ASLA YAPMA

- Canlıya gönderme (deploy) yapma.
- Veritabanına şema ya da migration gönderme (`supabase db push` ve benzerleri). Migration dosyasını yazarsın, kullanıcı çalıştırır.
- Gizli anahtar, şifre ya da token isteme, okuma, yazma, koda gömme. `.env` dosyalarını açma.
- `git commit`, `git push`, `git merge` çalıştırma. Git işlemlerini kullanıcı yapar.
- Proje klasörü dışındaki dosyalara dokunma.

## Mevcut durum

- A0 (kurulum) tamamlandı: Supabase histoguessr-dev, Cloudflare hesabı, GitHub reposu, Flutter web projesi, bu dosya.
- A1 – Tasarım sistemi tamamlandı (A1.1 tema, A1.2 ortak bileşenler, A1.3 galeri ve golden testler; dal: a1-tasarim-sistemi).
- Sıradaki parça: A2 – Veri modeli ve güvenlik.

## Bilinen eksikler ve açık sorular

- Protomaps'in flutter_map ile çalışması A5.2'de küçük bir denemeyle doğrulanacak.
- AI görsel üretimi için kullanılacak araç ve maliyeti belli değil.
- Alan adı henüz seçilmedi.