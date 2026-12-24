-- (k284) Tüm yaratıkların HP'si, savunması (ac) ve vurduğu hasar (damage, atk) %50 azaltılır. Bir kez uygulanır (ikinci çalıştırmada değişmez).
--   Eski değerler ko98.monsters_yedek_k284 tablosunda; geri almak için en alttaki yorumdaki komut.
set search_path to ko98;
do $$
begin
  if to_regclass('ko98.monsters_yedek_k284') is not null then raise notice 'zaten uygulanmış, değişiklik yok'; return; end if;
  create table ko98.monsters_yedek_k284 as select sid, hp, ac, damage, atk from ko98.monsters;
  alter table ko98.monsters_yedek_k284 enable row level security;
  update ko98.monsters set hp = greatest(1, round(hp * 0.5)), ac = round(ac * 0.5), damage = round(coalesce(damage, 0) * 0.5), atk = round(coalesce(atk, 0) * 0.5) where true;
  update ko98.mob_instances i set hp = m.hp from ko98.monsters m where m.sid = i.sid and i.hp > m.hp;   -- yaşayan moblar yeni azamiyi aşmasın
  raise notice 'uygulandı';
end $$;
select 'yaratık: ' || count(*) || ' | örnek: ' || (select string_agg(m.name || ' HP ' || y.hp || '→' || m.hp || ', AC ' || y.ac || '→' || m.ac || ', hasar ' || greatest(y.damage, y.atk / 4) || '→' || greatest(m.damage, m.atk / 4), ' / ') from (select * from ko98.monsters where name in ('Atross', 'Riote', 'Lycaon') order by sid limit 3) m join ko98.monsters_yedek_k284 y using (sid))
from ko98.monsters;
-- GERİ ALMAK: update ko98.monsters m set hp = y.hp, ac = y.ac, damage = y.damage, atk = y.atk from ko98.monsters_yedek_k284 y where y.sid = m.sid; drop table ko98.monsters_yedek_k284;
