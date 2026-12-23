-- (k251) GM'in eşya penceresinden verirken eklenen boş şablon satırlarını (surum = 'gm-ice', …000, özelliksiz takı / set) temizler:
--   oyuncuların elindeki bu eşyalar aynı adlı gerçek eşyaya çevrilir (yoksa silinir), sonra şablon satırları items'tan silinir.
set search_path to ko98;
create temp table _sab on commit drop as
select i.num, i.name, (select r.num from ko98.items r where lower(r.name) = lower(i.name) and r.num <> i.num and coalesce(r.surum, '') <> 'gm-ice' and not coalesce(r.silindi, false)
                       order by (r.item_type = 4) desc, r.num limit 1) yerine
from ko98.items i
where i.surum = 'gm-ice' and i.num % 1000 = 0 and coalesce(i.item_type, 0) = 0 and coalesce(i.countable, 0) = 0
  and coalesce(i.damage, 0) = 0 and coalesce(i.ac, 0) = 0 and coalesce(i.str_b, 0) + coalesce(i.sta_b, 0) + coalesce(i.dex_b, 0) + coalesce(i.intel_b, 0) + coalesce(i.cha_b, 0)
      + coalesce(i.max_hp_b, 0) + coalesce(i.max_mp_b, 0) + coalesce(i.fire_r, 0) + coalesce(i.cold_r, 0) + coalesce(i.lightning_r, 0) + coalesce(i.magic_r, 0) + coalesce(i.poison_r, 0) + coalesce(i.curse_r, 0) = 0;
select 'şablon: ' || num || ' ' || name || ' → ' || coalesce(yerine::text, 'silinecek') from _sab;
update ko98.inventory v set item_num = s.yerine, durability = greatest((select duration from ko98.items where num = s.yerine), 1) from _sab s where v.item_num = s.num and s.yerine is not null;
delete from ko98.inventory v using _sab s where v.item_num = s.num;
delete from ko98.items i using _sab s where i.num = s.num and not exists (select 1 from ko98.depo d where d.item_num = s.num);
select 'temizlendi: ' || count(*) from _sab;
