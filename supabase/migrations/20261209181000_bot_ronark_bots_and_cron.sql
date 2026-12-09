-- Ronark Land botları (5 farm, 5 PK) + saniyelik muharebe döngüsü. Kapatmak: update bot_registry set enabled=false where zone='freezone_b'; select cron.unschedule('asgard-bot-combat');
with sp as (select x, z, row_number() over (order by random()) rn from public.spawners where zone='freezone_b' and enabled and coalesce(egg,false)=false),
def(n, nm, role, nation, race, cls, lvl) as (values
 (1,'Kaplan','farm',1,1,6,79),(2,'Mertcan','farm',2,12,8,78),(3,'Yagiz','farm',1,3,10,79),(4,'Berkay','farm',2,11,1,80),(5,'Oguzhan','farm',1,2,12,77),
 (6,'Dragos','pk',2,11,1,80),(7,'Alpay','pk',2,12,8,79),(8,'Cenk','pk',1,1,6,80),(9,'Batuhan','pk',1,3,8,79),(10,'Kuzey','pk',2,12,10,78))
insert into public.bot_registry(id, name, zone, channel, role, enabled, nation, race, cls, level, face, hair, sr, gear, origin_x, origin_y, origin_z, radius, speed, phase, state)
select 'bot:freezone_b:'||lpad(d.n::text,2,'0'), d.nm, 'freezone_b', 1, d.role, true, d.nation, d.race, d.cls, d.lvl, (d.n % 8), (d.n % 7), 0, '[]'::jsonb, sp.x, 0, sp.z, 20, 0.3, 0, '{}'::jsonb
from def d join sp on sp.rn = d.n on conflict (id) do nothing;
-- PK botları savaşçıların giriş kapılarının yakınında beklesin
update public.bot_registry set radius = 25,
  origin_x = case id when 'bot:freezone_b:06' then 665 when 'bot:freezone_b:07' then 640 when 'bot:freezone_b:10' then 655 when 'bot:freezone_b:08' then 1340 when 'bot:freezone_b:09' then 1365 end,
  origin_z = case id when 'bot:freezone_b:06' then 880 when 'bot:freezone_b:07' then 915 when 'bot:freezone_b:10' then 905 when 'bot:freezone_b:08' then 1075 when 'bot:freezone_b:09' then 1100 end
 where id in ('bot:freezone_b:06','bot:freezone_b:07','bot:freezone_b:10','bot:freezone_b:08','bot:freezone_b:09');
select cron.schedule('asgard-bot-combat', '1 seconds', 'select public.bot_tick()');
