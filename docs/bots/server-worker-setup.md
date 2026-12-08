# ASGARD sunucu botları — güvenli ilk aşama

## Bu aşamada ne var?

- Bot kimlikleri ve devriye durumu `bot_registry` tablosunda tutulur; botlar Auth kullanıcısı veya `characters` satırı değildir.
- `asgard-bot-tick` Edge Function, Moradon'daki en fazla 10 etkin town / patrol botunun devriye konumunu sunucuda ilerletir.
- Worker, mevcut Realtime meta, pos ve kim protokolünü kullanır; oyuncu istemcisi açık olmasa da kayıtlı devriye durumu ilerler.
- İlk aşama yalnızca görsel şehir/devriye nüfusudur. farm, pk, priest rollerinin kayıt değerleri bulunur ama savaş, mob kesme, hasar, loot, EXP, ticaret veya PvP davranışı etkin değildir.

## Canlı ortam durumu

- Üretim Supabase projesinde `20261208065319_create_bot_registry` ve `20261208065324_account_premium` migration'ları uygulanmıştır.
- `asgard-bot-tick` Edge Function üretim projesine deploy edilmiştir.
- `bot_registry` şu an boş; cron görevi kurulmadığı için botlar oyunda aktif değildir.
- Botları etkinleştirmeden önce Edge Function secret'ı `ASGARD_BOT_WORKER_SECRET` olarak tanımla, aynı değeri Vault'a `asgard_bot_worker_secret` adıyla kaydet ve proje URL'sini `asgard_bot_project_url` adıyla Vault'a ekle.
- Yalnızca doğrulanmış Moradon koordinatları, yükseklik (`origin_y`), ırk/sınıf ve görünüm değerleriyle 1–2 bot ekle. Sonra cron'u 10 saniyelik aralıkla kurup iki ayrı oyun istemcisinde Realtime teslimini doğrula.

## Güvenlik

- Botlar `public.characters` içine yazılmaz; sahte Auth hesabı oluşturulmaz.
- `bot_registry` RLS açık; anon ve authenticated erişimi kapalıdır. Yalnız `service_role` okuyup yazabilir.
- Edge Function, ayrı `ASGARD_BOT_WORKER_SECRET` başlığını sabit-zamanlı karşılaştırmayla kontrol eder.
- `service_role` anahtarı ve worker secret asla `web/` altına veya Git'e konmaz.
- `supabase/config.toml` bu işlev için JWT doğrulamasını kapatır; işlev kendi yüksek entropili secret doğrulamasını yapar.

## Kontrollü worker zamanlayıcısı

1. Supabase Edge Function secrets bölümünde uzun, rastgele bir `ASGARD_BOT_WORKER_SECRET` tanımla.
2. Aynı secret'ı ve proje URL'sini Supabase Vault'a kaydet:
   ~~~sql
   select vault.create_secret('https://YOUR-PROJECT.supabase.co', 'asgard_bot_project_url');
   select vault.create_secret('YOUR_LONG_RANDOM_SECRET', 'asgard_bot_worker_secret');
   ~~~
3. `pg_net` ve `pg_cron` etkin olduğunda, 10 saniyelik worker çağrısını planla:
   ~~~sql
   select cron.schedule(
     'asgard-bot-tick',
     '10 seconds',
     $$
     select net.http_post(
       url := (select decrypted_secret from vault.decrypted_secrets where name = 'asgard_bot_project_url')
         || '/functions/v1/asgard-bot-tick',
       headers := jsonb_build_object(
         'Content-Type', 'application/json',
         'x-asgard-worker-secret',
         (select decrypted_secret from vault.decrypted_secrets where name = 'asgard_bot_worker_secret')
       ),
       body := '{}'::jsonb,
       timeout_milliseconds := 10000
     );
     $$
   );
   ~~~
4. `cron.job_run_details`, Edge Function logları ve iki ayrı oyun istemcisinde Realtime teslimini kontrol et. Sonra bot sayısını kademeli artır.

## Doğrulama sınırları

- Migration'lar ve Edge Function canlı Supabase projesine taşınmıştır; cron kurulmamış ve bot satırı eklenmemiştir.
- Gerçek Realtime kanal izinleri ve botun zemin yüksekliği, botlar etkinleştirilmeden önce doğrulanmalıdır.
- Devriye hareketi basit dairesel patikadır; engelden kaçınma/terrain pathfinding sonraki adımdır.
- Worker 10 saniyede bir konum yayınlar; istemci bot konumunu bu aralıkta en fazla 10 saniye doğrusal kestirir ve bot meta bilgisini 25 saniyeye kadar sessiz kalmada korur. İnsan oyuncuların normal 250 ms kestirim / 4 saniye sessizlik kuralları değişmez.
- Savaş, mob saldırısı, drop, EXP, item taşıma, merchant veya PK hasarı yoktur. Bunları eklemek için mevcut server-authoritative combat ve PvP RPC'lerine bot kimlikleri için güvenli, servis taraflı bir kimlik modeli eklenmesi gerekir.
