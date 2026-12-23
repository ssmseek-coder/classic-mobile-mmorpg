-- (k258) Tüm yaratıkların HP ve savunması (ac) %25 azaltılır. Bir kez uygulanır (ikinci çalıştırmada değişmez).
--   Eski değerler ko98.monsters_yedek_k258 tablosunda saklanır; geri almak için bu dosyanın altındaki yorumdaki komut.
set search_path to ko98;
do $$
begin
  if to_regclass('ko98.monsters_yedek_k258') is not null then raise notice 'zaten uygulanmış, değişiklik yok'; return; end if;
  create table ko98.monsters_yedek_k258 as select sid, hp, ac from ko98.monsters;
  alter table ko98.monsters_yedek_k258 enable row level security;
  update ko98.monsters set hp = greatest(1, round(hp * 0.75)), ac = round(ac * 0.75) where true;
  update ko98.mob_instances i set hp = m.hp from ko98.monsters m where m.sid = i.sid and i.hp > m.hp;   -- yaşayan moblar yeni azamiyi aşmasın
  raise notice 'uygulandı';
end $$;
select 'yaratık: ' || count(*) || ', örnek: ' || (select string_agg(m.name || ' HP ' || y.hp || '→' || m.hp || ' AC ' || y.ac || '→' || m.ac, ', ') from (select * from ko98.monsters where name in ('Atross', 'Riote', 'Lycaon') order by sid limit 3) m join ko98.monsters_yedek_k258 y using (sid))
from ko98.monsters;
-- GERİ ALMAK: update ko98.monsters m set hp = y.hp, ac = y.ac from ko98.monsters_yedek_k258 y where y.sid = m.sid; drop table ko98.monsters_yedek_k258;
