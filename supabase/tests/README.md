# Veritabanı kontrol betikleri

Tüm betikler Supabase Dashboard → SQL Editor'de, ilgili migration'lar `supabase db push --remote` ile gönderildikten sonra çalıştırılır. Hiçbiri veriyi kalıcı olarak değiştirmez.

| Betik | Ne kontrol eder | Ne zaman | Beklenen çıktı |
|---|---|---|---|
| `a2_1_schema_check.sql` | A2.1 sonrası şema: tablolar, RLS açık, **policy yok, istemci yetkisi yok** | Yalnızca A2.1 gönderildikten sonra, A2.2'den önce | İlk satır `00 SUMMARY … OK` |
| `a2_1_constraint_tests.sql` | Tablo içi kısıtlar (CHECK, FK, UNIQUE) | A2.1'den sonra her zaman (A2.2 sonrası da) | `A2.1 constraint tests: 63 passed, 0 failed` |
| `a2_2_schema_check.sql` | A2.2 sonrası şema: erişim matrisi (policy, tablo ve sütun yetkileri birebir), private şema, trigger'lar, profil eksiksizliği | A2.2 gönderildikten sonra | İlk satır `00 SUMMARY … OK` |
| `a2_2_rls_tests.sql` | Gerçek RLS davranışı (A, B, misafir, anon), otomatik profil, yayın/günlük/dönem filtresi kuralları | A2.2 gönderildikten sonra | `A2.2 RLS tests: N passed, 0 failed, 0 skipped` |

## Önemli notlar

- **`a2_1_schema_check.sql` A2.2'den sonra beklenen şekilde hata verir**: policy sayısının 0 olmasını ve istemciye hiç yetki verilmemiş olmasını bekler. A2.2'den sonra bunun yerine `a2_2_schema_check.sql` kullanılır. Eski betik değiştirilmez.
- Şema kontrolleri yalnızca SELECT içerir; sonuç tek tablodur (SQL Editor yalnızca son sonucu gösterir). `ok = false` olan satırlar sorundur.
- Test betikleri (`*_tests.sql`) tek bir işlem içinde test verisi oluşturur ve **her zaman bilinçli bir hatayla biter**; böylece her şey geri alınır. Hata mesajı rapordur: `FAIL` satırı varsa bir kural eksik ya da yanlıştır.
- `a2_2_rls_tests.sql` raporu `UYARI: gerçek kayıt yolu test edilemedi` ile başlıyorsa, SQL Editor rolü `supabase_auth_admin` rolüne geçemedi demektir. Bu test SKIP sayılır, PASS sayılmaz. Kayıt yolu o durumda uygulamadan gerçek bir (anonim) oturum açarak elle doğrulanmalıdır.
- Deferred (commit anında çalışan) kurallar testlerde `SET CONSTRAINTS ALL IMMEDIATE` ile hemen tetiklenir. A2.1 kısıt testleri bu komutu kullanmadığı ve hiç commit etmediği için A2.2 kurallarından etkilenmez.
