-- ASGARD — yeni karakter başlangıç eşyaları (envantere): sınıfına göre +5 Full Plate seti (büyücü: Crystal seti),
--   HP Scroll 500 (10 kullanım), Speed-Up Potion (10 kullanım), 500 HP iksiri (Water of favors), 500 MP iksiri (Potion of soul).
-- create_character: kullanımlı (sayılamayan, kind 255) parşömenlerde start_items.count = kullanım hakkı (önceden hep eşyanın varsayılanı: 30).
-- Mevcut karakterlere dokunulmaz; yalnız bundan sonra açılanlar alır.
do $patch$
declare d text; e text := 'select v_id, s.slot, s.item_num, s.count, i.duration, s.sure_sn,';
begin
  d := pg_get_functiondef('ko98.create_character'::regproc);
  if strpos(d, 'and s.count > 1 then s.count else i.duration end') > 0 then raise notice 'create_character zaten yamalı'; return; end if;
  if strpos(d, e) = 0 then raise exception 'BULUNAMADI: create_character başlangıç eşyası satırı'; end if;
  execute replace(d, e, 'select v_id, s.slot, s.item_num, case when i.kind = 255 and coalesce(i.countable, 0) = 0 and s.count > 1 then 1 else s.count end, case when i.kind = 255 and coalesce(i.countable, 0) = 0 and s.count > 1 then s.count else i.duration end, s.sure_sn,');
end
$patch$;

create table if not exists ko98.start_items_yedek_1220 as select * from ko98.start_items;
insert into ko98.start_items (class, slot, item_num, count)
select v.class, v.slot, v.item_num, v.count from (values
  -- savaşçı (1): Full Plate Armor (+5)
  (1, 16, 204001005, 1), (1, 17, 204002005, 1), (1, 18, 204003005, 1), (1, 19, 204004005, 1), (1, 20, 204005005, 1),
  -- rogue (2): Rogue Full Plate Armor (+5)
  (2, 16, 244001005, 1), (2, 17, 244002005, 1), (2, 18, 244003005, 1), (2, 19, 244004005, 1), (2, 20, 244005005, 1),
  -- büyücü (3): Crystal (+5) — Robe, Pants, Helmet, Gloves, Boots
  (3, 16, 264001005, 1), (3, 17, 264002005, 1), (3, 18, 264003005, 1), (3, 19, 264004005, 1), (3, 20, 264005005, 1),
  -- priest (4): Priest Full Plate Armor (+5)
  (4, 16, 284001005, 1), (4, 17, 284002005, 1), (4, 18, 284003005, 1), (4, 19, 284004005, 1), (4, 20, 284005005, 1)
) v(class, slot, item_num, count)
union all
select c, x.slot, x.item_num, x.count from unnest(array[1, 2, 3, 4]) c,
  (values (21, 389082000, 500), (22, 389014000, 500), (23, 800011000, 10), (24, 800015000, 10)) x(slot, item_num, count)
on conflict (class, slot) do update set item_num = excluded.item_num, count = excluded.count, sure_sn = null;

select s.class || ' / ' || s.slot || ': ' || i.name || ' x' || s.count from ko98.start_items s join ko98.items i on i.num = s.item_num where s.slot between 16 and 24 order by s.class, s.slot;
