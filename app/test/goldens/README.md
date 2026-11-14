# Golden testler

## Golden nedir?

Golden test, bir widget'ı gerçekten çizip çıkan görüntüyü (PNG) daha önce kaydedilmiş
"altın" görüntüyle piksel piksel karşılaştırır. Bir bileşenin rengi, boşluğu, yazısı ya da
köşesi istemeden değişirse test kırılır. Bu klasördeki `*.png` dosyaları o altın görüntülerdir;
`components_golden_test.dart` onları üretir ve karşılaştırır.

Görüntüler `lib/dev/gallery/sections/` altındaki galeri bölümlerinden çizilir. Yani galeride
gördüğün şey, golden'da kilitlenen şeydir.

## Hangi görüntüler var?

- Bileşen grupları: `app_bar_parts`, `buttons`, `icon_buttons`, `selection`, `cards`, `badges`,
  `photo_frame`, `score`
- Etkileşim durumları: `button_primary_hover`, `button_secondary_hover`,
  `button_primary_focus`, `button_secondary_focus` (klavye odak halkası)

## Nasıl çalıştırılır? (PowerShell, `app/` klasöründe)

```powershell
# Yalnızca golden testleri
flutter test --tags golden

# Golden'lar hariç tüm testler
flutter test --exclude-tags golden

# Her şey (golden'lar dahil)
flutter test
```

Bir golden kırılırsa `test/failures/` altında beklenen, çıkan ve fark görüntüleri oluşur.

## Ne zaman güncellenir?

**Yalnızca bilinçli bir tasarım değişikliğinde.** Bir golden kırıldıysa önce görüntülerin
neden farklı olduğunu incele:

- Değişiklik istediğin bir tasarım değişikliğiyse görüntüyü güncelle.
- Değişiklik istemediğin bir şeyse bu bir hatadır; görüntüyü güncelleme, kodu düzelt.

Güncelleme komutu (tüm golden'ları yeniden üretir):

```powershell
flutter test --update-goldens --tags golden
```

Güncellemeden sonra `git diff` ile hangi PNG'lerin değiştiğine bak; beklemediğin bir görüntü
değiştiyse commit'leme. Bu projede Claude Code, `--update-goldens` çalıştırmadan önce hangi
görüntünün neden değiştiğini sana bildirir ve onay ister.

## Yeni golden nasıl eklenir?

1. `components_golden_test.dart` içine yeni bir test yaz: `expectGolden(tester, widget, name:
   'yeni_ad', size: Size(...))`. Test `tags: ['golden']` ile işaretli olmalı.
2. `flutter test --update-goldens --tags golden` ile görüntüyü üret.
3. PNG'yi aç, doğru göründüğünden emin ol. Boyut içeriğe sığmıyorsa taşma hatası alırsın;
   `size` değerini büyüt.

## Önemli uyarı: işletim sistemi

Bu görüntüler **Windows'ta üretildi**. Yazı tiplerini (Fraunces, Inter) ve Lucide ikon fontunu
projeden yüklüyoruz, yine de farklı işletim sistemlerinde (macOS, Linux) yazı kenarlarının
çizimi birkaç pikselde farklı çıkabilir ve golden'lar kırılabilir. Başka bir işletim sisteminde
ya da CI'da çalıştırmadan önce görüntüleri o ortamda yeniden üretmek gerekebilir.
