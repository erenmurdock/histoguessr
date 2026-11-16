# Veritabanı kontrol betikleri

Tüm betikler Supabase Dashboard → SQL Editor'de, ilgili migration'lar `supabase db push --remote` ile gönderildikten sonra çalıştırılır. Hiçbiri veriyi kalıcı olarak değiştirmez.

| Betik | Ne kontrol eder | Ne zaman | Beklenen çıktı |
|---|---|---|---|
| `a2_1_schema_check.sql` | A2.1 sonrası şema: tablolar, RLS açık, **policy yok, istemci yetkisi yok** | Yalnızca A2.1 gönderildikten sonra, A2.2'den önce | İlk satır `00 SUMMARY … OK` |
| `a2_1_constraint_tests.sql` | Tablo içi kısıtlar (CHECK, FK, UNIQUE) | A2.1'den sonra her zaman (A2.2 sonrası da) | `A2.1 constraint tests: 63 passed, 0 failed` |
| `a2_2_schema_check.sql` | A2.2 sonrası şema: erişim matrisi (policy, tablo ve sütun yetkileri birebir), private şema, trigger'lar, profil eksiksizliği | A2.2 gönderildikten sonra | İlk satır `00 SUMMARY … OK` |
| `a2_2_rls_tests.sql` | Gerçek RLS davranışı (A, B, misafir, anon), otomatik profil, yayın/günlük/dönem filtresi kuralları | A2.2 gönderildikten sonra | `A2.2 RLS tests: N passed, 0 failed, 0 skipped` |
| `a3_1_scoring_vectors.py` | Puan formülünün bağımsız Python (yalnızca stdlib) uygulaması; beklenen değerleri `a3_1_scoring_tests.sql` içindeki üretilmiş bloğa yazar | Yerelde, push'tan önce: `python supabase\tests\a3_1_scoring_vectors.py --check` | `up to date, 33 vectors` |
| `a3_1_scoring_tests.sql` | `private.score_round` / `private.haversine_km`: beklenen değerler, özellikler, geçersiz girdi (22023), anon/authenticated/service_role çağıramaz (42501) | A3.1 gönderildikten sonra | `A3.1 scoring tests: 80 passed, 0 failed, 0 skipped` |

## A3.1 kuru deneme (push öncesi, SQL Editor)

Migration'ı veritabanını değiştirmeden denemek için SQL Editor'e şunu yapıştırın:

```sql
begin;
-- 1) supabase/migrations/20261116100000_a3_1_scoring_functions.sql içeriğinin tamamı
-- 2) supabase/migrations/20261116100100_a3_1_security_assert.sql içeriğinin tamamı
select * from private.score_round(1900, 1910, 41.0082, 28.9784, 25, 1905, 41.0082, 28.9784, 0);
-- beklenen: 5000 | 5000 | 0 | 10000 | 0 | 0
rollback;
```

Hata çıkarsa işlem zaten geri alınır. Çıktıda (Messages) `A3.1 security assertion passed.` görülmelidir. Ardından `supabase db push --remote` kullanıcı tarafından çalıştırılır.

## A3.1 test sırası (push sonrası)

1. `python supabase\tests\a3_1_scoring_vectors.py --check` → `up to date, 33 vectors`
2. `supabase db push --remote` → `A3.1 security assertion passed.`
3. `a2_2_schema_check.sql` → `00 SUMMARY … OK` (yeni private fonksiyonlar da kurala uyar)
4. `a3_1_scoring_tests.sql` → `A3.1 scoring tests: 80 passed, 0 failed, 0 skipped`
5. İsteğe bağlı: `a2_2_rls_tests.sql` → değişmeden geçer

## Önemli notlar

- **`a2_1_schema_check.sql` A2.2'den sonra beklenen şekilde hata verir**: policy sayısının 0 olmasını ve istemciye hiç yetki verilmemiş olmasını bekler. A2.2'den sonra bunun yerine `a2_2_schema_check.sql` kullanılır. Eski betik değiştirilmez.
- Şema kontrolleri yalnızca SELECT içerir; sonuç tek tablodur (SQL Editor yalnızca son sonucu gösterir). `ok = false` olan satırlar sorundur.
- Test betikleri (`*_tests.sql`) tek bir işlem içinde test verisi oluşturur ve **her zaman bilinçli bir hatayla biter**; böylece her şey geri alınır. Hata mesajı rapordur: `FAIL` satırı varsa bir kural eksik ya da yanlıştır.
- `a2_2_rls_tests.sql` raporu `UYARI: gerçek kayıt yolu test edilemedi` ile başlıyorsa, SQL Editor rolü `supabase_auth_admin` rolüne geçemedi demektir. Bu test SKIP sayılır, PASS sayılmaz. Kayıt yolu o durumda uygulamadan gerçek bir (anonim) oturum açarak elle doğrulanmalıdır.
- Deferred (commit anında çalışan) kurallar testlerde `SET CONSTRAINTS ALL IMMEDIATE` ile hemen tetiklenir. A2.1 kısıt testleri bu komutu kullanmadığı ve hiç commit etmediği için A2.2 kurallarından etkilenmez.
