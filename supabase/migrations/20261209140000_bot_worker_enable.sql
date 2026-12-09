-- ASGARD bot worker: pg_cron / pg_net, Vault-held worker secret (never in Git or client), 10 Moradon patrol bots (disabled until cron is verified).
create extension if not exists pg_net with schema extensions;
create extension if not exists pg_cron;

-- project URL + random worker secret live only in Vault
select vault.create_secret('https://vjduauwcxpnlxztvjdin.supabase.co', 'asgard_bot_project_url')
 where not exists (select 1 from vault.secrets where name = 'asgard_bot_project_url');
select vault.create_secret(encode(extensions.gen_random_bytes(32), 'hex'), 'asgard_bot_worker_secret')
 where not exists (select 1 from vault.secrets where name = 'asgard_bot_worker_secret');

create or replace function public.bot_worker_secret_ok(p_secret text) returns boolean
language sql security definer set search_path = '' stable as $$
  select exists (select 1 from vault.decrypted_secrets where name = 'asgard_bot_worker_secret' and decrypted_secret = p_secret);
$$;
revoke all on function public.bot_worker_secret_ok(text) from public, anon, authenticated;
grant execute on function public.bot_worker_secret_ok(text) to service_role;

-- 10 visual patrol bots around the Moradon spawn plaza (816, 536). Height comes from the client terrain (bot y is ignored there).
insert into public.bot_registry (id, name, nation, race, cls, level, face, hair, origin_x, origin_y, origin_z, radius, speed, phase, enabled) values
  ('bot:moradon:01','Aldrion',1,2,1,60,0,0,806,0,526,6,0.30,0.0,false),
  ('bot:moradon:02','Selvara',2,13,4,58,1,2,826,0,526,8,0.25,0.6,false),
  ('bot:moradon:03','Kragmar',1,3,5,72,2,1,806,0,546,7,0.35,1.2,false),
  ('bot:moradon:04','Ysolde',2,13,3,64,3,3,826,0,546,9,0.20,1.8,false),
  ('bot:moradon:05','Thorvald',2,12,6,70,0,1,816,0,516,10,0.30,2.4,false),
  ('bot:moradon:06','Nerissa',1,4,2,55,1,0,816,0,556,6,0.28,3.0,false),
  ('bot:moradon:07','Bjornar',2,11,1,80,2,2,796,0,536,8,0.32,3.6,false),
  ('bot:moradon:08','Liriel',1,1,4,62,3,1,836,0,536,7,0.22,4.2,false),
  ('bot:moradon:09','Dravik',2,12,7,66,0,3,816,0,536,12,0.26,4.8,false),
  ('bot:moradon:10','Maelis',1,2,3,52,1,2,816,0,546,5,0.34,5.4,false)
on conflict (id) do nothing;
