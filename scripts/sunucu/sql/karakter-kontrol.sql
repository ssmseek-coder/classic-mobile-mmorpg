-- (k255) Salt okuma: bir karakterin statları, dağıtılmış / beklenen stat puanı, silahı ve saldırı hesabı. Hiçbir şeyi değiştirmez.
--   Karakter adı aşağıda (IZZDIRRAP).
set search_path to ko98;
with c as (select * from characters where lower(name) = lower('IZZDIRRAP')),
 b as (select coalesce(r.str, 60) str, coalesce(r.sta, 60) sta, coalesce(r.dex, 60) dex, coalesce(r.intel, 60) intel, coalesce(r.cha, 50) cha from c left join race_bases r on r.race = c.race),
 w as (select v.slot, i.name, i.kind, i.damage from c join inventory v on v.char_id = c.id and v.slot in (6, 8) join items i on i.num = v.item_num),
 k as (select x.* from c join coefficient x on x.class = c.nation * 100 + c.class)
select 'karakter: ' || c.name || ' sv ' || c.level || ' sınıf ' || c.class || ' ırk ' || c.race from c
union all select 'ham stat: STR ' || c.str || ' STA ' || c.sta || ' DEX ' || c.dex || ' INT ' || c.intel || ' MP ' || c.cha || ' | ırk başlangıcı: ' || b.str || '/' || b.sta || '/' || b.dex || '/' || b.intel || '/' || b.cha from c, b
union all select 'puan: dağıtılmış ' || ((c.str - b.str) + (c.sta - b.sta) + (c.dex - b.dex) + (c.intel - b.intel) + (c.cha - b.cha)) || ', boşta ' || c.points
  || ', toplam ' || ((c.str - b.str) + (c.sta - b.sta) + (c.dex - b.dex) + (c.intel - b.intel) + (c.cha - b.cha) + c.points) || ' | olması gereken ' || ((c.level - 1) * 3 + 10) from c, b
union all select 'silah yuva ' || w.slot || ': ' || w.name || ' (tür ' || w.kind || ', hasar ' || w.damage || ')' from w
union all select 'yay katsayısı: ' || k.bow || ', hançer: ' || k.short_sword from k;
select 'hesaplanan: ' || coalesce((select ability::text from ko98.characters where lower(name) = lower('IZZDIRRAP')), '-');
