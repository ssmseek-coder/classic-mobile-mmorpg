-- Ronark Land botları 10 → 50 (yük testi). Kapatmak: update bot_registry set enabled=false where zone='freezone_b' and id > 'bot:freezone_b:10';
with names(n, nm) as (select ord + 10, v from unnest(array['Tolga','Emirhan','Sarp','Koray','Ufuk','Kaan','Murat','Burak','Cem','Efe','Altay','Onur','Tuna','Arda','Mete','Ilker','Ruzgar','Bora','Taner','Hakan','Savas','Yusuf','Deniz','Eren','Furkan','Gokhan','Ismail','Levent','Metin','Nihat','Orhan','Polat','Rasim','Selim','Turgut','Umut','Vedat','Yavuz','Zafer','Mirac']) with ordinality as t(v, ord)),
sp as (select x, z, row_number() over (order by random()) rn from public.spawners where zone='freezone_b' and enabled and coalesce(egg,false)=false)
insert into public.bot_registry(id, name, zone, channel, role, enabled, nation, race, cls, level, face, hair, sr, gear, origin_x, origin_y, origin_z, radius, speed, phase, state)
select 'bot:freezone_b:'||lpad(nm.n::text,2,'0'), nm.nm, 'freezone_b', 1, case when nm.n <= 30 then 'farm' else 'pk' end,
  true, 2 - (nm.n % 2),
  case when nm.n % 2 = 1 then (case (array[6,8,10,12])[1 + nm.n % 4] when 6 then 1 when 12 then 2 else 3 end) else (case (array[6,8,10,12])[1 + nm.n % 4] when 6 then 11 else 12 end) end,
  (array[6,8,10,12])[1 + nm.n % 4], 74 + nm.n % 7, nm.n % 8, nm.n % 7, 0, '[]'::jsonb,
  case when nm.n <= 30 then sp.x when nm.n % 2 = 1 then 1350 + (nm.n % 7) * 5 else 650 + (nm.n % 7) * 5 end, 0,
  case when nm.n <= 30 then sp.z when nm.n % 2 = 1 then 1085 + (nm.n % 5) * 6 else 895 + (nm.n % 5) * 6 end,
  25, 0.3, 0, '{}'::jsonb
from names nm left join sp on sp.rn = nm.n
where not exists (select 1 from public.characters c where lower(c.name) = lower(nm.nm)) on conflict (id) do nothing;

-- yeni botlara +7 Chitin seti + sınıf silahı (20261209182000 / 183000 ile aynı kurallar)
update public.bot_registry b set state = state - 'announced', gear = (
  (case
  when cls in (1,5,6) then '[[1,20500300,0,0,205003000,0,0],[4,20500100,0,0,205001000,0,0],[10,20500200,0,0,205002000,0,0],[12,20500400,0,0,205004000,0,0],[13,20500500,0,0,205005000,0,0]]'::jsonb
  when cls in (2,7,8) then '[[1,24500300,0,0,245003000,0,0],[4,24500100,0,0,245001000,0,0],[10,24500200,0,0,245002000,0,0],[12,24500400,0,0,245004000,0,0],[13,24500500,0,0,245005000,0,0]]'::jsonb
  when cls in (3,9,10) then '[[1,26500300,0,0,265003000,0,0],[4,26500100,0,0,265001000,0,0],[10,26500200,0,0,265002000,0,0],[12,26500400,0,0,265004000,0,0],[13,26500500,0,0,265005000,0,0]]'::jsonb
  else '[[1,28500300,0,0,285003000,0,0],[4,28500100,0,0,285001000,0,0],[10,28500200,0,0,285002000,0,0],[12,28500400,0,0,285004000,0,0],[13,28500500,0,0,285005000,0,0]]'::jsonb end) ||
  case
    when cls in (1,5,6) and (right(id, 2)::int % 2 = 1) then '[[6,15621000,0,12070,156210000,0,0]]'::jsonb
    when cls in (1,5,6) then '[[6,14621000,0,12130,146210000,0,0]]'::jsonb
    when cls in (2,7,8) then '[[6,11121000,0,0,111210000,0,0],[8,11121000,0,0,111210000,0,0]]'::jsonb
    when cls in (3,9,10) then '[[6,18111000,0,0,181110000,0,0]]'::jsonb
    else '[[6,111335100,0,0,1113351000,0,0],[8,17910200,0,0,179102000,0,0]]'::jsonb end)
where zone = 'freezone_b' and id > 'bot:freezone_b:10';
