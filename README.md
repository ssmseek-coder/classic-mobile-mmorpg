# ASGARD — Knight Online esintili MMORPG

## Çalışma kuralı

- `main` projenin tek ana geliştirme dalıdır.
- Yeni özellikler ve düzeltmeler doğrudan `main` üzerinde yapılır; gereksiz kopya dallar ve taslak PR'lar açılmaz.
- Canlı Cloudflare deploy'u ve üretim Supabase değişiklikleri açık onay olmadan yapılmaz.

## Mimari

| Katman | Servis | Görev |
|---|---|---|
| Kaynak kod | GitHub `main` | Tek geliştirme kaynağı |
| Web istemcisi | Cloudflare Pages | Launcher ve tarayıcı oyun istemcisi |
| Veritabanı / API | Supabase | Auth, PostgreSQL, RPC ve Realtime |
| Büyük oyun varlıkları | Supabase Storage | Harita, NPC, eşya ve diğer ikili dosyalar |

## Mevcut durum

- Web istemcisi ve mobil kontroller `web/` altında bulunur.
- Premium temel migration'ı `supabase/migrations/20261208090000_account_premium.sql` dosyasındadır.
- KO/PUS ortak Premium avantajları (NPC satış +%50, tamir −%50, EXP kaybı sınırları) `20261208100000_premium_shared_benefits.sql` dosyasında tamamlanmıştır.
- Premium migration'ları kaynakta hazırdır; üretim Supabase veritabanına henüz uygulanmamıştır.
- Sunucu bot altyapısı `bot_registry` ve `asgard-bot-tick` Edge Function ile kaynakta hazırdır. İlk aşama Moradon'da en fazla 10 görsel şehir/devriye botudur; savaş veya mob kesme yapmaz.
- Bot migration'ı, Edge Function deploy'u ve cron zamanlayıcısı üretim projesinde etkinleştirilmemiştir.
- Cloudflare canlı yayını kontrollü ve manuel kalır.

## Güvenlik ve yayın kuralları

1. Üretim veritabanına migration uygulamadan önce test/inceleme yapılır ve kullanıcı onayı alınır.
2. Supabase service-role anahtarı ve bot worker secret istemci koduna veya Git'e yazılmaz.
3. Botlar Auth kullanıcısı ya da `characters` satırı olarak oluşturulmaz.
4. Büyük varlıklar Supabase Storage'da tutulur; Cloudflare Pages dosya sınırları aşılmaz.
5. iPad Safari, mobil HUD, dokunmatik joystick ve beceri kullanımı yayın öncesi gerçek cihazda doğrulanır.
6. KO 1299 isimlendirmesi ve onaylanmış ASGARD oyun kuralları korunur.

## Geliştirme akışı

1. Değişiklikleri doğrudan `main` üzerinde yap.
2. İlgili dosya ve migration'ları statik olarak incele.
3. Mümkün olan otomatik kontrolleri çalıştır; test ortamı yoksa bunu raporda açıkça belirt.
4. Üretim veritabanı ve canlı yayın için ayrıca onay al.
