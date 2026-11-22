# A9 tasarım değerleri (tasarım kanvasından aktarıldı)

Kaynak: tasarım 1 (Ana sayfa), tasarım 9 (Mobil tahmin, 390×844), tasarım 10 (Mobil tur sonucu, 390×844).
Renkler A1.1 tema token'larında var; burada hex olarak yazıldı, kodda token kullanılır.
Palet: zemin #15120E · yüzey #1F1A14 · yükseltilmiş #2A2116 · kenar #3A3127 · güçlü kenar #5A4527 · vurgu #E3A945 · açık vurgu #F0C072 · vurgu üstü yazı #1A140C · yazı #EFE7D6 / #CFC4AE / #B5A88F. Fontlar: Fraunces (başlık, büyük sayılar) + Inter.

**Not:** Tasarımlardaki örnek metin/sayılar (10.000 puan, 01:24, "İzmir civarı", "TR · EN" düğmesi vb.) yer tutucudur. Gerçek değerler koddaki gerçek kurallardan gelir (tur başına en yüksek puan, süre, desteklenen diller). Tasarım ile çalışan kod çelişirse kod esastır; çelişkiyi planda belirt.

---

## Tasarım 9 – Mobil tahmin ekranı (390×844)

Dikey sütun, sayfa kaymaz (taşma yok), yukarıdan aşağı:

1. **Üst çubuk** – yükseklik 56, yatay iç boşluk 16, altta 1px #3A3127.
   - Sol: "Tur 2 / 5" Inter 14/700.
   - Orta: "Puan" #B5A88F 14 + toplam puan #EFE7D6 kalın.
   - Sağ: süre hapı – iç boşluk 6/10, tam yuvarlak, zemin #2A2116, kenar #5A4527, 14/700 #F0C072, tabular rakam, solda 14px saat ikonu (#E3A945).
2. **Görsel** – yükseklik 250, tam genişlik, kenarsız.
   - Sol üst (10,10): tür rozeti ("Gerçek arşiv fotoğrafı" / AI) – iç boşluk 5/10, tam yuvarlak, zemin rgba(21,18,14,.85), kenar #5A4527, 11/600.
   - Sağ alt (10,10): tam ekran düğmesi 44×44, köşe 10, kenar #5A4527, zemin rgba(21,18,14,.85), 18px "genişlet" ikonu. Tam ekranda iki parmakla yakınlaştırma/kaydırma.
3. **Sekme anahtarı** – üstten 12, yan 16; 2 eşit sütun, aralık 6, iç boşluk 4, köşe 12, zemin #1F1A14, kenar #3A3127.
   - Her sekme: min yükseklik 52, köşe 9, iki satır: küçük etiket ("Ne zaman?" / "Nerede?") 11/500 %80 opak + değer 15/700 (seçilen yıl, ör. "MÖ 2600" / "1909"; seçilen yer ya da koordinat "38.4° K, 27.1° D").
   - Seçili: zemin #2A2116, kenar 1px #E3A945, yazı #EFE7D6. Seçili değil: şeffaf, yazı #CFC4AE.
   - Erişilebilirlik: tablist / tab / selected.
4. **İçerik alanı** – kalan yüksekliği doldurur (flex 1), iç boşluk üst 12, yan 16.
   - **Yıl sekmesi:** kart (zemin #1F1A14, kenar #3A3127, köşe 14, iç boşluk 18, öğeler arası 14):
     - Satır: dönem etiketi "MÖ"/"MS" 14/600 #E3A945 + yıl Fraunces 52/700, satır yüksekliği 1, tabular.
     - "Yıl kaydırıcısı" etiketi 12 #B5A88F, altında mevcut A5.1 eşit aralıklı olmayan kaydırıcı (yükseklik 32, vurgu #E3A945); altında ölçek etiketleri 11 #B5A88F (MÖ 3000 · 1500 · 1900 · 2026 – mevcut ölçekteki konumlarıyla).
     - En altta 4 eşit düğme: −10, −1, +1, +10 – yükseklik 48, köşe 10, zemin #2A2116, kenar #3A3127, 15/600.
   - **Harita sekmesi:** harita (mevcut MapLibre) kalan alanı doldurur, köşe 14, kenar #5A4527.
     - Sağ üstte (8,8) dikey +/− düğmeleri 44×44, köşe 10, kenar #5A4527, zemin rgba(21,18,14,.9), 20/700; aralık 6.
     - Haritanın altında ortalı ipucu satırı 12 #B5A88F: "İki parmakla yakınlaştır, dokunarak iğne bırak · <koordinat>".
     - Dokunarak iğne bırakma; iki parmakla yakınlaştırma; iğne vurgu renginde.
5. **Alt düğme** – iç boşluk 12 üst / 16 yan / 24 alt (+ cihaz güvenli alanı): "Tahmini gönder" – yükseklik 54, köşe 14, zemin #E3A945, yazı #1A140C 17/700, tam genişlik.

**Mobilde ipuçları:** masaüstünde sağ sütunda duruyor; mobilde ayrı bir alt sayfa (bottom sheet) / düğme ile açılır (aşağıdaki sonuç ekranındaki ampul düğmesi kalıbı). Planda nasıl çözüleceğini öner.

---

## Tasarım 10 – Mobil tur sonucu (390×844)

1. **Üst çubuk** – 56, iç boşluk 16, altta 1px #3A3127: sol "Tur 2 / 5 tamamlandı" 14/700; sağ "Puan" #B5A88F + toplam kalın.
2. **Görsel** – yükseklik 190; altta degrade bant (aşağıdan rgba(21,18,14,.95) → şeffaf, iç boşluk 36 üst / 16 yan / 12 alt):
   - "DOĞRU CEVAP" 11/700, harf aralığı 1, büyük harf, #E3A945.
   - Cevap başlığı Fraunces 22/700 (ör. "Haliç, İstanbul · 1912").
3. **İçerik** (flex 1, iç boşluk 16, aralık 12):
   - Tur puanı ortalı: sayı Fraunces 48/700 #F0C072 + "/ <tur maks.>" 14 #B5A88F.
   - Döküm kartı (zemin #1F1A14, kenar #3A3127, köşe 14, iç boşluk 14, aralık 12), iki satır:
     - "Zaman · N yıl fark" (etiket 14/700, açıklama 500 #B5A88F) ve sağda puan 14/700; altında 8px çubuk (zemin #3A3127, dolu #E3A945, tam yuvarlak), dolu oran = puan / bileşen maks.
     - "Konum · N km" aynı düzen.
   - Harita (flex 1, köşe 14, kenar #5A4527): tahmin iğnesi (açık renk) ve doğru iğne (vurgu), aralarında kesikli çizgi + ortada mesafe hapı ("≈ 329 km", zemin #15120E, kenar #5A4527, 10/700), iğne etiketleri ("Tahminin · …", "Gerçek · …" #F0C072). Masaüstündeki A5.4 düz çizgi kararı burada da geçerli; iki iğne de görünecek şekilde otomatik sığdır.
4. **Alt düğmeler** – iç boşluk 0/16/24 (+ güvenli alan), aralık 10:
   - Sol: ipuçları düğmesi 54×54, köşe 14, kenar #5A4527, zemin #1F1A14, 20px ampul ikonu #E3A945 → ipuçlarını alt sayfada açar.
   - Sağ: "Sonraki tur" (son turda "Sonuçları gör") – flex 1, yükseklik 54, köşe 14, zemin #E3A945, yazı #1A140C 17/700.

Diğer ekranlar (oyun kur, günlük, oyun sonu, giriş, profil, admin): ayrı mobil tasarım yok; mevcut tasarımların tek sütuna inen hali, 360 px'te taşmasız, dokunma hedefleri ≥ 44 px.

---

## Tasarım 1 – Ana sayfa (masaüstü 1440; mobilde tek sütun)

Genel: zemin #15120E, içerik en fazla 1440 genişlik, yan boşluk 32 (mobilde 16–20). Linkler #E3A945, üstüne gelince #F0C072.

1. **Üst menü** – iç boşluk 20/32, altta 1px #3A3127.
   - Sol: logo "Histo" + "Guessr" (#E3A945) Fraunces 28/700, harf aralığı −0.5.
   - Sağ (aralık 8): "Oyna", "Günlük", "Nasıl oynanır" (#nasil) linkleri – iç boşluk 12/14, 15/500 #EFE7D6; dil düğmesi (44 yükseklik, köşe 10, kenar #3A3127, 13/600 #B5A88F) – yalnız gerçekten EN desteği varsa; "Giriş yap" düğmesi (44, iç boşluk 0/18, köşe 10, kenar #5A4527, 15/600).
2. **Kahraman bölümü** – iç boşluk 72 üst / 80 alt, iki sütun (sarmalı), aralık 56, dikey ortalı.
   - Sol sütun (aralık 24):
     - Hap etiket "Tarih ve coğrafya tahmin oyunu": iç boşluk 6/12, tam yuvarlak, kenar #5A4527, zemin #2A2116, #F0C072 13/600.
     - H1 "Bu fotoğraf ne zaman, nerede çekildi?" Fraunces 64/700, satır 1.05, harf aralığı −1 (mobilde ~40).
     - Paragraf (en fazla 540 genişlik) 19/1.55 #CFC4AE: "Tarihi bir kareye bak, yılı seç, haritaya iğneni bırak. Ne kadar yaklaşırsan o kadar çok puan alırsın."
     - Düğmeler (aralık 12): "Günün oyununu oyna →" (56 yükseklik, iç boşluk 0/26, köşe 12, zemin #E3A945, #1A140C 17/700, sağ ok ikonu) ve "Serbest oyun" (56, köşe 12, kenar #5A4527, 17/600).
     - Not 14 #B5A88F: "Hesap açmadan oynayabilirsin." (+ dil bilgisi yalnız doğruysa).
   - Sağ sütun: 3:2 görsel, köşe 18, kenar #3A3127, gölge 0 30 80 rgba(0,0,0,.45). Üzerinde:
     - Sol üst (16,16) "Gerçek arşiv fotoğrafı" hapı (zemin rgba(21,18,14,.85), kenar #5A4527, 12/600).
     - Sol alt (16,16) kutu: "Senin tahminin" 11 #B5A88F + "1909" Fraunces 28/700 (iç boşluk 12/16, köşe 12, zemin rgba(21,18,14,.9), kenar #5A4527).
     - Sağ alt (16,16) kutu: vurgu renkli iğne ikonu + "İstanbul civarı" 15/600.
     - Görsel: oyunda KULLANILMAYAN, lisansı uygun bir tanıtım görseli (cevap sızdırmasın).
3. **"Nasıl oynanır?"** (id="nasil") – H2 Fraunces 40/700; 3 kart grid (min 280, aralık 20). Kart: zemin #1F1A14, kenar #3A3127, köşe 16, iç boşluk 28, aralık 12; numara kutusu 44×44 köşe 12 zemin #2A2116 kenar #5A4527 Fraunces 20/700 #E3A945; başlık 20/700; metin 15/1.55 #CFC4AE.
   1. "Kareyi incele" – Kıyafetler, binalar, araçlar, tabelalar ve fotoğrafın dokusu sana ipucu verir. Yakınlaştırıp ayrıntılara bak.
   2. "Yılı ve yeri tahmin et" – Kaydırıcıyla MÖ 3000 ile bugün arasında bir yıl seç, sonra dünya haritasına iğneni bırak.
   3. "Puanını gör, öğren" – Her tur en fazla <gerçek maks. puan>. Doğru cevapla birlikte karedeki ipuçlarını da görürsün.
4. **"Modlar"** – H2 40/700; 3 kart (min 300, aralık 20), kart iç boşluk 28, köşe 16, aralık 10; üst etiket 12/700 harf aralığı 1 büyük harf; başlık Fraunces 26/700; metin 15/1.55 #CFC4AE.
   - "HER GÜN YENİ" (#E3A945) · "Günlük Meydan Okuma" · "Herkese aynı 5 kare. Skorunu arkadaşlarınla paylaş, kim daha yakın görsün." – zemin #2A2116, kenar #5A4527, link.
   - "SINIRSIZ" (#B5A88F) · "Serbest Oyun" · "Dönemi ve bölgeyi sen seç: Antik Anadolu'dan Cumhuriyet'in ilk yıllarına." – zemin #1F1A14, kenar #3A3127, link.
   - "YAKINDA" · "Anakronizm Avcısı" · "Karede zamanına ait olmayan detayı bul. Roma lejyonerinin kolunda saat gibi." – şeffaf, kesikli kenar #3A3127, başlık #CFC4AE, metin #B5A88F, link değil.
5. **"MÖ 3000'den bugüne"** – kart (zemin #1F1A14, kenar #3A3127, köşe 20, iç boşluk 40, aralık 24).
   - Üst satır: H2 Fraunces 36/700 + sağda paragraf (en fazla 520) 15 #CFC4AE: "Fotoğraf öncesi dönemler AI ile canlandırılır ve her zaman etiketlenir. Fotoğraf çağı gerçek arşiv kareleriyle oynanır."
   - Zaman şeridi: yükseklik 56, köşe 12, kenar #3A3127, 4 parça (oran 20/25/25/30): "Antik" #3A2E20 · "Orta Çağ" #45372A · "Erken modern ve Osmanlı" #574430 · "Fotoğraf çağı · 1900–bugün" #E3A945 (yazı #1A140C 700); diğerleri 13/600, iç boşluk 0/14.
   - Açıklama hapları: "Gerçek arşiv fotoğrafı" (zemin #2A2116, kenar #5A4527, 8px dolu vurgu nokta) ve "AI canlandırma" (zemin #15120E, kesikli kenar #B5A88F, 8px içi boş halka); iç boşluk 8/14, tam yuvarlak, 13/600.
6. **Çağrı bandı** – kart zemin #2A2116, kenar #5A4527, köşe 20, iç boşluk 48/40; sol: H2 Fraunces 36/700 "Bugünün 5 karesi seni bekliyor" + 16 #CFC4AE "Yaklaşık 5 dakika sürer."; sağ: "Hemen oyna" (56, iç boşluk 0/28, köşe 12, vurgu zemin, 17/700).
7. **Alt bilgi** – üstte 1px #3A3127; iç boşluk 28/32; 14 #B5A88F; sol "© 2026 HistoGuessr"; sağ linkler (aralık 20): "Görsel kaynakları", "KVKK aydınlatma metni", "Gizlilik ve çerezler", "İletişim" (+ A9.3'te eklenecek "Kullanım koşulları").
