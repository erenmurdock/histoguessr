# Hile kontrol listesi (A3.4)

Her satır: **hile riski → onu kapatan kontrol → onu kanıtlayan test**. Testler iki katmandır:

- **SQL**: `supabase/tests/*.sql` (SQL Editor'de rol değiştirerek; bkz. `supabase/tests/README.md`).
- **API**: `supabase/tests/api/a3_4_api_cheat_check.py` — hilekârın gerçek yolu (Auth + PostgREST, yalnızca publishable anahtar, anonim kullanıcılar). Bölüm harfleri betikteki `a)…i)` bölümleridir (`i)` admin RPC'leri, A8.1); `dN`, `eN` gibi kodlar çıktıdaki PASS/FAIL satırı öneklerdir.

SQL testlerinin bölüm kodları: `a3_2_game_rpc_tests.sql` → S1–S10, `a3_3_daily_rpc_tests.sql` → T1–T19, `a8_1_admin_tests.sql` → T1–T7 (satır 21–23).

| # | Hile riski | Kapatan kontrol | Kanıtlayan test |
|---|---|---|---|
| 1 | Doğru cevabı (yıl aralığı, koordinat, etiket) tablodan okumak | `images`, `image_answers`, `image_hints`, `daily_challenges`, `daily_challenge_images`: RLS açık, policy yok, `anon`/`authenticated` yetkisi yok (42501) | SQL: `a2_2_schema_check.sql` (erişim matrisi birebir), `a2_2_rls_tests.sql`. API: b1, b2 (okuma reddi) |
| 2 | Cevabı tahminden önce bir RPC yanıtında görmek | Cevap yalnızca `submit_guess` içinde, tahmin satırı yazıldıktan sonra okunur; diğer RPC'lerin yanıtları sabit anahtar kümesidir (`private.round_view/hint_view/game_view`) | SQL: S3, S4 (yanıt alanları birebir + gizli işaretçiler), T11. API: d1, d9, d14–d25, e3, e13 (anahtar kümesi, `API_SECRET`/yıl bandı/ondalık sayı taraması), d18 (REST `rounds`) |
| 3 | İpucu metnini açmadan görmek | İpucu yalnızca `reveal_hint` ile, sırayla, tek tek döner; `start_round` yalnızca açılmış ipuçlarını listeler | SQL: S4. API: d21–d25 (`API_HINT` işareti yalnızca açılan ipucunda) |
| 4 | Puanı, ipucu sayısını ya da puan ölçeğini (D) istemciden göndermek | Hiçbir RPC bunları parametre olarak almaz; ipucu sayısı `rounds.hints_revealed`, D oyunun bölgesinden | SQL: S5, S10 (imzalar). API: d32 (fazladan `p_score`, `p_hints_used`, `p_distance_scale_km`, `p_user_id` → PGRST202) |
| 5 | Puanı/tahmini doğrudan tabloya yazmak ya da tahmini silip yeniden tahmin etmek | `games/rounds/guesses/game_era_filters`: istemcide yalnızca SELECT; yazma yalnızca SECURITY DEFINER RPC'lerde | SQL: `a2_2_schema_check.sql`, `a2_2_rls_tests.sql`. API: b3–b5, b12–b16 (INSERT/UPDATE/DELETE hepsi 42501, satırlar değişmedi) |
| 6 | Aynı tura ikinci kez tahmin | Oyun ve tur satırı `FOR UPDATE`; `guesses` birincil anahtarı (round_id) yedek | SQL: S3, S6. API: d36 (`round_already_guessed`), h10. Eşzamanlılık: aşağıda "kabul edilen sınırlar" |
| 7 | Süre hilesi: süre bittikten sonra tahmin, ya da tur süresini istemciden uzatmak | Süre ve `deadline_at` yalnızca sunucu `now()`; +3 sn tolerans; geç/boş tahmin `timed_out`, 0 puan; boş "süre doldu" bildirimi yalnızca `deadline_at` sonrası | SQL: S6, T6. API: h1–h10 (30 sn'lik oyun, gerçek bekleme), d30 |
| 8 | Başkasının oyununa/turuna dokunmak ya da kimlik varlığını yoklamak | `lock_owned_round` / oyun sahibi kontrolü; yok ile başkasının aynı yanıtı (`P0002`, detail/hint boş, kimlik yok) | SQL: S8, T12. API: f1–f6, e19 |
| 9 | Başkasının profilini/oyununu/tahminini REST ile okumak ya da değiştirmek | RLS: yalnızca kendi satırları; `profiles` güncellemesi yalnızca `display_name`, `locale` sütunları | SQL: `a2_2_rls_tests.sql`. API: b6–b11, d38–d39 |
| 10 | Misafirin görünen ad koyması | `profiles_update_own` policy: anonim JWT'de `display_name` null olmalı | SQL: `a2_2_rls_tests.sql`. API: b6 |
| 11 | Oturumsuz ya da `anon` rolüyle RPC çalıştırmak | 7 oyun RPC'sinde EXECUTE yalnızca `authenticated`; `anon`, PUBLIC, `service_role`'den açıkça kaldırıldı; `require_uid` | SQL: `a3_3_schema_check.sql`, T13. API: c1–c3 (anahtarsız, geçersiz bearer, anahtar-yalnız) |
| 12 | `private` şemadaki fonksiyonları (`score_round`, `pick_image`, …) API'den çağırmak | `private` PostgREST'e açık değil; fonksiyonlarda EXECUTE kimsede yok | SQL: `a2_2_schema_check.sql`, `a3_1_scoring_tests.sql`, `a3_2_scoring_scale_tests.sql`. API: c4–c6 |
| 13 | Şema/gizli tablo adlarını OpenAPI'den keşfetmek | OpenAPI'de gizli tablo ve `private` yok (yetkisiz nesneler listelenmez) | API: g1–g5 (Supabase istemci anahtarına OpenAPI'yi kapatmışsa "kapalı" olarak geçer) |
| 14 | Günlükte tekrar oynamak / ikinci günlük oyun açmak | `games_one_daily_per_user_idx` + `start_daily_game` mevcut oyunu döndürür | SQL: T4, T17. API: e7, e20 |
| 15 | Günlükte ipucu almak | `reveal_hint` günlük turda `hints_disabled`; `hints_available = 0` | SQL: T5. API: e9, e11 |
| 16 | Günlük sete bakıp cevabı çıkarmak / görseli önceden görmek | Günün seti ilk istekte sunucuda üretilir; `get_daily_status` görsel, kimlik, cevap vermez; bugünün görselleri serbest oyunda çıkmaz | SQL: T9–T11. API: e13–e14, e18 |
| 17 | Görsel dosyasından yıl/yer çıkarmak | `storage_key` rastgele hex (DB kısıtı), yüklemede EXIF/metadata silinir (A8) | SQL: `a2_1_constraint_tests.sql`. API: d13 (`storage_key` kalıbı). Yükleme hattı henüz yok → A8'de ayrıca test edilecek |
| 18 | Hatalı girdiyle sistemi bozmak (yıl 99999, enlem 91, NaN) | RPC'lerde aralık doğrulaması, sabit hata kodları; geçersiz girdi turu tüketmez | SQL: S6, `a3_1_scoring_tests.sql`. API: d26–d33 |
| 19 | Puan hesabının tek yerde olması / formül sapması | Tek formül `private.score_round_with_scale`; bağımsız Python vektörleri | SQL: `a3_1_scoring_tests.sql`, `a3_2_scoring_scale_tests.sql`; `a3_1_scoring_vectors.py --check`. API: d34, d40, e12 (toplam = tur puanları toplamı: d41) |
| 20 | Service role anahtarının istemciye sızması | İstemci yalnızca publishable anahtar kullanır; betik secret/service_role anahtarı reddeder | API: betiğin ilk adımı (`REFUSED`, çıkış 2). Panel/anahtar yönetimi elle (A10) |
| 21 | Admin RPC'lerinden (görsel listesi + cevaplar) veri almak (A8.1) | `admin_list_images` ilk satırda `private.require_admin()`: admin rolü (`user_roles`) + kalıcı hesap (`auth.users.is_anonymous` tablodan) + JWT `aal = 'aal2'` (MFA). Admin olmayan HER oturum (oturumsuz, misafir, kalıcı, aal2'li kalıcı, admin satırı olan anonim) aynı `42501 admin_required`; yalnız gerçek admin aal1'de `mfa_required` görür. Yetki kontrolü argüman denetiminden önce. `get_admin_status` yalnızca `{is_admin, mfa_enrolled, aal}` döner (admin değilse `mfa_enrolled` hep false) | SQL: `a8_1_admin_tests.sql` T1–T4, `a8_1_schema_check.sql`, assert `20261121100100`. API: i1–i7 |
| 22 | Kendine admin rolü vermek | `user_roles`'a istemci yazma yetkisi yok (yalnız `user_roles_select_own` SELECT); rol veren/alan RPC yok, hiçbir public/private fonksiyon `user_roles`'a yazmaz (assert regex'i); roller yalnızca SQL Editor'den elle | SQL: T5, assert 4e. API: b3–b5 (`user_roles` INSERT/UPDATE/DELETE 42501), i9 |
| 23 | Admin denetim kaydını okumak/silmek | `private.admin_audit`: RLS açık, politika yok, sahip dışında hiçbir rolde (service_role dahil) yetki yok; yalnız `private.write_admin_audit` yazar (A8.3), okuma işlemleri loglanmaz | SQL: T6, T7. API: i8 |

## Bilinen kabul edilmiş sınırlar

Bunlar bilinçli kabul edilmiş ya da sonraki aşamada kapatılacak açıklardır; test başarısızlığı sayılmaz.

1. **Gece yarısını aşan açık tur (serbest oyun).** Tur başında seçilen görsel sonradan yeni günün setine girmiş olabilir; açık tur geri alınmaz (yeni tur seçiminde kontrol var). Etki: oyuncu bir görseli hem serbest oyunda hem günlükte görebilir.
2. **Serbest oyunda görülmüş görselin ileride günlüğe girmesi.** Dünün ve öncesinin görselleri serbest oyunda çıkar; bu görseller ilerleyen bir günlükte tekrar seçilebilir. Serbest oyunda görülen bir görselin cevabını bilen oyuncu günlükte avantaj kazanabilir. Havuz büyüdükçe olasılık düşer.
3. **Misafirin yeni anonim hesapla tekrar oynaması.** Günlük "bir kullanıcıya bir deneme" kuralı kullanıcı kimliğine bağlıdır; yeni anonim oturum açan yeni bir günlük oyun alır. Çözüm A5'te: anonim girişe Turnstile/CAPTCHA, ayrıca (isteğe bağlı) cihaz/IP bazlı hız sınırı. Dev'de CAPTCHA kapalı olmalıdır; betik anonim girişi bu yüzden kullanabilir.
4. **Eşzamanlılık elle test edilir.** İki eşzamanlı tahmin ve eşzamanlı günlük seti üretimi tek oturumlu SQL testlerinde yarıştırılamaz; `FOR UPDATE`, `guesses` PK ve `pg_advisory_xact_lock` varlığı security assert ile doğrulanır, gerçek yarış `supabase/tests/README.md`'deki elle iki-sekme denemeleriyle denenir (A5'te gerçek oturumla tekrar).
5. **Dünden kalan `in_progress` günlük oyun** kendi günündeki setle bitirilebilir ve kendiliğinden kapanmaz (kasıtlı).
6. **Betikle doğrulanamayanlar.** `service_role` ile RPC çağrısı (anahtar kullanılmaz) SQL testlerinde (T13, `a3_3_schema_check.sql`) doğrulanır. OpenAPI çıktısı Supabase tarafında istemci anahtarına kapalıysa g bölümü yalnızca "kapalı" olduğunu kanıtlar.
7. **Kaba kuvvet / hız sınırı yok.** RPC'ler çağrı sıklığını sınırlamaz; anonim giriş hız sınırı Supabase'in IP başına varsayılanıdır. Ölçeklenmeden önce (A10) gözden geçirilecek.
8. **İstemci tarafı hileler** (ekran görüntüsü alıp haritada yer aramak, dış arama/ters görsel arama) sunucudan engellenemez; ürün kararıdır (ipucu cezası ve süre sınırı dışında önlem yok).
9. **Admin oturumunun aal2'si JWT'den okunur.** Oturum başka yerden kapatılsa bile mevcut erişim jetonu süresi dolana kadar (≤ 1 saat) aal2 kalır (A7.1a `signOut(others)` sınırıyla aynı). İleride `auth.sessions` satırıyla çapraz kontrol eklenebilir. API betiği yalnızca misafir oturumuyla çalışır; kalıcı/admin/aal1/aal2 senaryoları SQL testinde (`a8_1_admin_tests.sql`).
