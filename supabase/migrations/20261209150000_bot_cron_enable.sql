-- Bot worker zamanlayıcısı (10 sn) ve 10 Moradon devriye botunun açılması. Geri almak: cron.unschedule('asgard-bot-tick'); update bot_registry set enabled=false;
select cron.schedule('asgard-bot-tick', '10 seconds', $$
  select net.http_post(
    url := (select decrypted_secret from vault.decrypted_secrets where name = 'asgard_bot_project_url') || '/functions/v1/asgard-bot-tick',
    headers := jsonb_build_object('Content-Type', 'application/json',
      'x-asgard-worker-secret', (select decrypted_secret from vault.decrypted_secrets where name = 'asgard_bot_worker_secret')),
    body := '{}'::jsonb, timeout_milliseconds := 10000);
$$);
update public.bot_registry set enabled = true where id like 'bot:moradon:%';
