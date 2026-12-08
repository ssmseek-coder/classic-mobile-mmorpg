# ASGARD — Knight Online esintili MMORPG

## Çalışma kuralı

- `main` projenin tek ana geliştirme dalıdır.
- Yeni özellikler ve düzeltmeler doğrudan `main` üzerinde yapılır; gereksiz kopya dallar ve taslak PR'lar açılmaz.
- Canlı Cloudflare deploy'u ve üretim Supabase değişiklikleri açık kullanıcı onayı gerektirir.

## Mimari

| Katman | Servis | Görev |
|---|---|---|
| Kaynak kod | GitHub `main` | Tek geliştirme kaynağı |
| Web istemcisi | Cloudflare Pages | Launcher ve tarayıcı oyun istemcisi |
| Veritabanı / API | Supabase | Auth, PostgreSQL, RPC ve Realtime |
| Büyük oyun varlıkları | Supabase Storage | Harita, NPC, eşya ve diğer ikili dosyalar |

## Canlı durum

- Web istemcisi, envanter etkileşimleri, mobil HUD, skill bar ve dokunmatik kontroller `main` içindedir.
- Premium migration'ı `supabase/migrations/20261208065324_account_premium.sql` üretim Supabase projesine uygulanmıştır.
- EXP / DISC / WAR hesap Premium sistemi, mod geçişi, Kayra aktivasyonu ve sunucu tarafı avantaj fonksiyonları canlı veritabanında oluşturulmuştur.
- Aktif Premium hesabı bulunması ayrı bir kullanıcı verisidir; migration uygulanması mevcut hesaplara otomatik Premium tanımlamaz.
- NPC satış +%50, tamir −%50 ve Premium türüne göre ölüm EXP kaybı sınırları veritabanı fonksiyonlarında doğrulanmıştır.
- Bot kayıt migration'ı `supabase/migrations/20261208065319_create_bot_registry.sql` uygulanmıştır; `asgard-bot-tick` Edge Function üretim projesine deploy edilmiştir.
- Bot tablosu şu an boş ve cron zamanlayıcısı kurulmamıştır; bu nedenle canlı oyunda bot henüz çalışmıyor. Güvenli etkinleştirme adımları `docs/bots/server-worker-setup.md` içindedir.
- Cloudflare Pages yayınının bu son `main` commit'inden sonra güncellendiği doğrulanmamıştır.

## Güvenlik ve yayın kuralları

1. Üretim veritabanına migration uygulamadan önce inceleme yapılır ve kullanıcı onayı alınır.
2. Supabase service-role anahtarı ve bot worker secret istemci koduna veya Git'e yazılmaz.
3. Botlar Auth kullanıcısı ya da `characters` satırı olarak oluşturulmaz.
4. Büyük varlıklar Supabase Storage'da tutulur; Cloudflare Pages dosya sınırları aşılmaz.
5. iPad Safari, mobil HUD, dokunmatik joystick ve beceri kullanımı yayın öncesi gerçek cihazda doğrulanır.
6. KO 1299 isimlendirmesi ve onaylanmış ASGARD oyun kuralları korunur.

## Geliştirme akışı

1. Değişiklikleri doğrudan `main` üzerinde yap.
2. İlgili dosya ve migration'ları statik olarak incele.
3. Mümkün olan otomatik kontrolleri çalıştır; test ortamı yoksa bunu raporda açıkça belirt.
4. Üretim veritabanı ve canlı yayın için ayrıca açık onay al.
