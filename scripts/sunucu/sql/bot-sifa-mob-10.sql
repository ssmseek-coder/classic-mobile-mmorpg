-- (k260) 1) Partideki rahip bot oyuncuyu gerçekten iyileştirir (oyun sunucusu çağırır; yalnız service_role).
--        2) Tüm yaratıkların HP ve savunması bir kez daha %10 azaltılır (bir kez uygulanır; eski değerler monsters_yedek_k260'ta).
set search_path to ko98;

create or replace function ko98.bot_sifa(p_char bigint, p_miktar int) returns jsonb language plpgsql security definer set search_path to 'ko98' as $$
declare c characters; once int;
begin
  select * into c from characters where id = p_char for update;
  if c.id is null or coalesce(c.dead, false) or c.hp <= 0 or c.hp >= c.max_hp then return jsonb_build_object('iyilesti', 0); end if;
  once := c.hp;
  update characters set hp = least(max_hp, hp + greatest(0, least(p_miktar, 5000))) where id = c.id returning * into c;
  return jsonb_build_object('iyilesti', c.hp - once, 'hp', c.hp, 'max_hp', c.max_hp);
end $$;
revoke all on function ko98.bot_sifa(bigint, int) from public, anon, authenticated;
grant execute on function ko98.bot_sifa(bigint, int) to service_role;

do $$
begin
  if to_regclass('ko98.monsters_yedek_k260') is not null then raise notice 'yaratık %%10 zaten uygulanmış'; return; end if;
  create table ko98.monsters_yedek_k260 as select sid, hp, ac from ko98.monsters;
  alter table ko98.monsters_yedek_k260 enable row level security;
  update ko98.monsters set hp = greatest(1, round(hp * 0.9)), ac = round(ac * 0.9) where true;
  update ko98.mob_instances i set hp = m.hp from ko98.monsters m where m.sid = i.sid and i.hp > m.hp;
  raise notice 'yaratık HP / savunma %%10 azaltıldı';
end $$;
select 'örnek: ' || string_agg(m.name || ' HP ' || y.hp || '→' || m.hp || ' AC ' || y.ac || '→' || m.ac, ', ')
from (select * from ko98.monsters where name in ('Atross', 'Riote', 'Lycaon') order by sid limit 3) m join ko98.monsters_yedek_k260 y using (sid);
-- GERİ ALMAK (yalnız bu %10): update ko98.monsters m set hp = y.hp, ac = y.ac from ko98.monsters_yedek_k260 y where y.sid = m.sid; drop table ko98.monsters_yedek_k260;
