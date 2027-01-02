# A13.7 – Odaların canlı zili (Supabase Realtime)

Zil yalnız "bir şey değişti" der: `{"v": 57}`. Odanın durumu her zaman `get_room_state`'ten okunur. Zil kapalıyken, koparken ya da mesaj kaybolurken oyun 2 saniyelik sorguyla aynen sürer.

Zilin iki parçası vardır ve ayrı ayrı gelir:

| Parça | Ne yapar | Tek başına |
|---|---|---|
| Veritabanı (A13.7 1. aşama) | Oda değişince özel kanala zil gönderir | Kimse dinlemez, mevcut site aynen çalışır |
| Site (A13.7 2. aşama) | Kanalı dinler, zil gelince hemen sorar | Veritabanı parçası olmadan oda AÇILMAZ: önce migration, sonra site |

## 1. Panel ayarı (her projede bir kez)

Supabase paneli → **Realtime** → **Settings**:

1. **Enable Realtime service**: açık.
2. **Allow public access to channels**: **kapalı**. Açık kalırsa biri aynı adla herkese açık bir kanal açabilir. Bizim zillerimizi duyamaz, ama kotayı harcayabilir.
3. Kaydet. Kayıt, o an bağlı istemcileri bir kez düşürür; kendileri yeniden bağlanır.

Bizim kanallar yalnız `realtime.messages` üzerindeki `room_bell_listen` politikasıyla açılır: bir kişi yalnız o an içinde olduğu odayı dinleyebilir. Gönderme politikası yoktur ve eklenmez.

## 2. Aç, kapat, bak (SQL Editor)

Migration'dan sonra zil KAPALIDIR.

```sql
update private.room_bell_config set enabled = true;    -- aç
update private.room_bell_config set enabled = false;   -- kapat
select enabled from private.room_bell_config;          -- durum
```

- Kapatınca hemen hiç zil gönderilmez ve kimse yeni kanala giremez. Açık sayfalar bir sonraki sorguda (en geç ~10 sn) bunu öğrenir ve 2 saniyelik sorguya döner. Site derlemesi gerekmez.
- Açınca sayfalar bir sonraki sorguda kanalı öğrenir.
- Veritabanına ulaşılamıyorsa aynı sonucu panelde **Enable Realtime service** ayarını kapatmak verir.

## 3. İzleme

Son bir saatte kaç zil gitti (içerikte oda ya da kişi yoktur):

```sql
select date_trunc('minute', inserted_at) as dakika, count(*) as zil, count(distinct topic) as kanal
from realtime.messages
where event = 'room' and inserted_at > (now() at time zone 'utc') - interval '1 hour'
group by 1 order by 1 desc;
```

- Supabase mesajları 72 saat tutar, sonra kendisi siler.
- Kota: panel → Reports → Realtime ve organizasyonun Usage sayfası. Ücretsiz planda sınırlar (2 Oca 2027): 200 bağlantı, saniyede 100 mesaj (bir dakikanın ortalaması), ayda 2 milyon mesaj.
- Hesap: 10 kişilik dolu bir oyun lobisiyle birlikte yaklaşık 760 mesajdır (bir zil = 1 gönderim + dinleyen başına 1 alım). 2 milyon mesaj yaklaşık 2.600 dolu oyundur. Önce 200 bağlantı dolar; fazlası 2 saniyelik sorguda kalır.

## 4. Sorun giderme

| Belirti | Bakılacak yer |
|---|---|
| Hiç zil gelmiyor | Madde 2'deki durum `true` mu? `a13_7_schema_check.sql`'de `13 bell` satırları |
| Zil açık, `realtime.messages`'ta `room` satırı yok | Panel → Logs → Postgres'te `WarnSendingBroadcastMessage`. "no partition of relation" yazıyorsa bugünün bölümü henüz yok: bölümü Supabase, o gün ilk kanala bağlanan istemciyle açar. Zararsızdır, ilk bağlantıdan sonra düzelir |
| Satır var, sayfa duymuyor | `a13_7_channel_check.py` (yalnız dev). Tarayıcı konsolunda CSP hatası var mı (`wss://<ref>.supabase.co`) |
| Kanala giriş reddediliyor (`Unauthorized`) | Oyuncu odada değilse doğru davranıştır. Odadaysa: zil açık mı, `authenticated` rolünün `private.room_can_listen` üzerinde EXECUTE yetkisi duruyor mu (şema kontrolü) |
| Kota doldu | Zili kapat (madde 2). Oyun sürer |

Zil gönderilemezse oda işlemi geri alınmaz; işlem en çok 0,5 sn bekler. Kaybolan zilin yerini bir sonraki zil ya da 10 saniyelik sorgu alır.

## 5. Kanal betiği (yalnız dev)

`supabase/tests/api/a13_7_channel_check.py` gerçek bağlantılarla dinler ve dinlememesi gerekenleri dener. Koşulları ve beklenen çıktısı: `supabase/tests/README.md`, "A13.7 kuru deneme ve test sırası".

## 6. Canlıya alma sırası

Yalnız iki aşama da dev'de temizken:

1. Yedek al.
2. Panel → **Realtime** → **Inspector**: herhangi bir kanala katıl (ör. `deneme`; **Join a channel**). Bu, `realtime.messages`'ın o güne ait bölümünü açar. Bölüm yoksa kuru denemedeki SQL testi hiçbir zili göremez ve "needs a channel first" diyerek durur (dev'deki ilk denemede öyle oldu); zil açılınca da o günün ilk bağlantısına kadar giden ziller kaybolur. Gün UTC'ye göredir: katılma ile gönderme aynı UTC gününde (Türkiye saatiyle 03.00'ten 03.00'e) olmalı.
3. İki A13.7 migration'ını gönder. Zil kapalıdır, mevcut site aynen çalışır.
4. Madde 1'deki panel ayarı. Bu ayardan sonra Inspector'daki herkese açık kanal denemesi reddedilir; bu doğrudur.
5. Yeni siteyi derle ve yayınla. Oda açılıyor mu bak; hâlâ 2 saniyelik sorgudur.
6. Zili aç, bir oyun oyna. Tarayıcının ağ sekmesinde `wss://<ref>.supabase.co` bağlantısı görünmeli, konsolda CSP hatası olmamalı.

Kanal betiği canlıda ÇALIŞMAZ (bilerek).

Yeni site eski veritabanında oda açamaz. Geri dönmek gerekirse önce zili kapat (madde 2); site de geri alınacaksa migration'lar yerinde kalabilir, eski site onlarla çalışır.

## 7. Bilinen sınırlar

- Zil bağlıyken sayfalar 10 saniyede bir sorduğu için "bağlantı yok" işareti en geç ~35 saniyede görünür (zilsiz ~27).
- Kullanıcının ağı WebSocket'i engelliyorsa oyun 2 saniyelik sorguyla oynanır, hata görünmez.
- Ayrılan ya da çıkarılan kişi, ayrılmasını bildiren son zili de duyar (yalnız sürüm numarası). Sonrakileri duymaz: kanalın adı aynı işlemde değişir.
- Bir hesap panelden ya da elle SQL ile silinirse (uygulamadaki "Hesabımı sil" değil) kanal adı değişmez. O kişinin açık bağlantısı jetonu bitene kadar (en çok 1 saat) sürüm numaralarını duyabilir.
- Supabase her mesaja rastgele bir `id` ekler (mesajın kendi kimliği).
- `statement_timeout` zil gönderilirken dolarsa oda işlemi de geri alınır; Postgres bunu yakalatmaz.
