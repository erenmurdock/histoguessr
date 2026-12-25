# E-posta ile girişte 6 haneli kod (A12.6)

Postada bağlantı yok, yalnız 6 haneli kod var; kod giriş ekranına yazılır. Böylece kod bilgisayarda istenip telefondaki postadan okunabilir. Google girişi değişmedi.

Kod ve bağlantı Supabase'de aynı tek kullanımlık jetondur: bağlantı açılırsa (posta tarayıcıları kendiliğinden de açabilir) kod da harcanır. Bu yüzden şablonda `{{ .ConfirmationURL }}` **olmamalı**.

SQL, migration, Edge Function yok. Sıra önemli: eski uygulamada kod alanı, yeni şablonda bağlantı yoktur. 4. ve 5. adımın arası kısa olsun. İstersen önce aynı ayarı dev projesinde yapıp `flutter run` ile 6. adımı dene.

## 1. Eski şablonların kopyasını al

Panelde hiçbir şeyi değiştirmeden önce: Supabase (canlı) → **Authentication → Emails → Templates**. **Magic link or OTP**, **Confirm sign up** ve **Change email address** için konu satırını ve gövdenin tamamını (Source görünümü) `content/_local/backups/eposta_sablonlari_<tarih>.txt` dosyasına kopyala. Geri almak için bunlar gerekir.

## 2. Kod uzunluğu ve süresi

**Authentication → Sign In / Providers → Email**:

- **Email OTP length**: `6` (uygulama tam 6 hane bekler; başka değerde kimse giremez)
- **Email OTP expiration**: `900` saniye (ekranda "15 dakika geçerli" yazar)

## 3. Uygulamayı derle, henüz yayınlama

`a10_3_canli_kurulum.md` 11. adımdaki `tools\build_site.ps1` komutu. 0 hata ile bittiğini gör.

## 4. Üç şablonu değiştir

Üçüne de aynı konu ve gövde. Kod konu satırına yazılmaz (kilit ekranında görünür).

Konu:

```
PastPin giriş kodun / Your PastPin sign-in code
```

Gövde:

```html
<div style="font-family:Arial,sans-serif;font-size:16px;line-height:1.5;color:#111D3F;max-width:480px">
  <p>PastPin giriş kodun:</p>
  <p style="font-size:32px;font-weight:bold;letter-spacing:6px;margin:16px 0">{{ .Token }}</p>
  <p>Kodu giriş ekranına yaz. 15 dakika geçerli.<br>
  Kodu kimseyle paylaşma; bu isteği sen yapmadıysan görmezden gel.</p>
  <hr style="border:0;border-top:1px solid #D3DAE8;margin:24px 0">
  <p>Your PastPin sign-in code is above. Type it on the sign-in screen. It is valid for 15 minutes.<br>
  Do not share it with anyone; if you did not ask for it, ignore this e-mail.</p>
</div>
```

Kaydettikten sonra üçünde de `{{ .Token }}` olduğuna, `ConfirmationURL` olmadığına bak. Biri unutulursa yalnız o durumdaki kullanıcılar etkilenir:

| Şablon | Ne zaman gider |
|---|---|
| Change email address | Misafir, hiçbir hesapta olmayan bir adres yazınca |
| Magic link or OTP | Adres kayıtlıysa ve hesap silmeden önceki yeniden girişte |
| Confirm sign up | Oturumsuz ziyaretçi yeni bir adres yazınca |

**Change email address** için panelde **Secure email change** açık olabilir; misafirin eski adresi olmadığından yine tek kod gider.

## 5. Hemen yayınla

`a10_3_canli_kurulum.md` 9. adımdaki `npx wrangler pages deploy site …` komutu. Yayından önce açılmış sekmeler yenilenene kadar eski ekranı gösterir.

## 6. Elle deneme

- [ ] Gizli pencere, misafir, yeni adres → kod gelir, giriş olur, takma ad ekranı açılır, misafir oyunları profilde.
- [ ] Gizli pencerede birkaç tur oyna, kayıtlı bir adres yaz → giriş olur, "Misafir oyunlarından N tanesi hesabına aktarıldı".
- [ ] Profil → Hesabımı sil → "Güvenlik için tekrar giriş yap" → kod iste, gir → profile döner (silmeyi onaylama).
- [ ] Bilgisayarda iste, kodu telefondaki postadan oku.
- [ ] Telefonda iste, posta uygulamasına geç, geri dön → kod ekranı yerinde. Sayfayı yenile → yine yerinde.
- [ ] Yanlış kod → "Kod yanlış ya da süresi dolmuş". Ardından doğru kod → giriş olur.
- [ ] "Tekrar gönder" sonrası yalnız son gelen kod çalışır.
- [ ] iPhone/Android klavyesi sayı klavyesi.

## Geri alma

1. adımda sakladığın üç şablonu (konu + gövde, `{{ .ConfirmationURL }}` ile) geri koy, hemen ardından Cloudflare Pages'te önceki dağıtıma dön (**Deployments → … → Rollback**). İkisi birlikte yapılır: eski uygulama kod kabul etmez. Uzunluk ve süre ayarı kalabilir.

## Bilinen sınırlar

- Supabase kod denemelerini IP başına sınırlar (varsayılan 5 dakikada 30). Uygulama "çok fazla deneme" yanıtında düğmeyi 30 saniye kilitler.
- Adres, kodun gönderildiği zaman ve dönüş sayfası sekmenin sessionStorage'ında en çok 15 dakika durur; kod hiçbir yere yazılmaz.
