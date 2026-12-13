# A8.5 durum notu (taslak görsel silme)

## 1. Biten adımlar
- SQL: `supabase/migrations/20261128100000_a8_5_draft_delete.sql`, `..100100_a8_5_security_assert.sql` (3 RPC: `admin_delete_draft_images`, `admin_list_file_removals`, `admin_finish_file_removals`; kuyruk tablosu; RPC sayısı 28). Yerelde PG18'de geçti.
- SQL testleri: `supabase/tests/a8_5_draft_delete_tests.sql` (89/89, 8 bozuk varyantla doğrulandı), `a8_5_schema_check.sql` (0 problem); eski 5 test/şema kontrolü 25→28 güncellendi, regresyonlar temiz.
- Edge Function: `supabase/functions/admin-file-cleanup/` (+`_shared/r2.ts` `makeR2Delete`, `config.toml`); 12 test Node uyarlayıcısıyla geçti.
- Dart: API/model/hata kodu, `ImageCleanupApi`, `draft_delete.dart`, havuz seçim sütunu + silme çubuğu, form "Kalıcı olarak sil", l10n (TR/EN); `flutter analyze` temiz; yeni testler yazıldı.
- Belgeler: CLAUDE.md (A8.5 bölümü), tests/README, hile listesi 45–48 + sınır 20–21, ops belgesi 4b.

## 2. Yarım kalan
- Tam `flutter test --exclude-tags golden`: 1859 geçti, 1 hata (`admin_draft_delete_api_test` "missing field": `deleted` alanı isteğe bağlı okunuyor); testten `deleted` çıkarılarak düzeltildi, tek dosya yeniden koşuldu (sonuç yukarıdaki çıktıda). Tam takım yeniden koşulmadı.
- `dart format` son kez çalıştırılmadı (test dosyası sed ile değişti).

## 3. Kalan adımlar
1. `dart format .`, `flutter analyze`, `flutter test --exclude-tags golden` yeniden.
2. Golden'lar: `flutter test --tags golden` ile hangileri değişti bak (beklenen: admin_images, admin_pool, admin_pool_narrow, admin_form_ai_*, admin_form_conflict_*); kullanıcıya göster, ONAYSIZ `--update-goldens` yok.
3. Yerel PG: scratchpad'deki `pgdata` kümesini durdurup sil (`pg_ctl stop`), geçici dosyaları temizle (iz bırakma).
4. Kullanıcı: migration push, `supabase functions deploy admin-file-cleanup`, tek silmeyle R2 silme izni denemesi.

## 4. A / B sonucu
- A: form ve A8.4 toplu aktarma ikisi de `admin_create_image` çağırır, o koşulsuz `image.create` audit'i yazar → silinebilir (testte gerçek RPC yoluyla doğrulandı; audit'siz taslak reddedilir).
- B: yayınlama ve düzenleme `admin_lock_image` ile satırı `FOR UPDATE` kilitler; silme aynı kilidi önce alır → seri. İki oturumla denendi (silme ~3 sn bekledi, sonra `image_not_deletable`). Yayınlamaya kilit eklenmedi.
