-- ASGARD — madencilik / balıkçılık eşyaları oyundan tamamen kaldırılır (kullanıcı onayı 20.12):
--   Mattock / Golden Mattock (kind 61), Fishing Rod (kind 63) ve adı mattock / fishing / Mysterious Ore / Mysterious gold mine olan eşyalar.
--   Oyuncu envanteri, depo, posta, pazar, NPC dükkânları, drop listeleri, başlangıç eşyaları vb. tablolardan silinir (her tablo önce
--   <tablo>_yedek_maden_1220 olarak yedeklenir), maden_tablo boşaltılır (yedekli), eşyanın kendisi items.silindi = true ile gizlenir.
create temp table _m on commit drop as
  select num from ko98.items where kind in (61, 63) or name ilike any (array['%mattock%', '%fishing%', 'mysterious ore%', 'mysterious gold mine%']);
select 'kaldırılacak eşya: ' || i.num || ' ' || i.name from ko98.items i join _m using (num) order by i.num;
do $$
declare t text; c text; n int;
begin
  foreach t in array array['inventory:item_num', 'depo:item_num', 'mail:esya_num', 'merchant_items:item_num', 'npc_shop:item_num', 'monster_drops:item_num',
    'item_grup:item_num', 'start_items:item_num', 'pus_esya:item_num', 'pus_esya_standart:item_num', 'kiralik_esya:item_num', 'sandik_degisim:item_num',
    'savas_ganimet_odul:item_num', 'chaotic_degisim:item_num', 'alim_items:item_num', 'esya_transit:item_num', 'geri_alim:item_num', 'drop_kaynak:item_num'] loop
    c := split_part(t, ':', 2); t := split_part(t, ':', 1);
    if to_regclass('ko98.' || t) is null then continue; end if;
    execute format('create table if not exists ko98.%I as select * from ko98.%I where %I in (select num from _m)', t || '_yedek_maden_1220', t, c);
    execute format('delete from ko98.%I where %I in (select num from _m)', t, c);
    get diagnostics n = row_count;
    if n > 0 then raise notice '% : % satır silindi', t, n; end if;
  end loop;
  if to_regclass('ko98.maden_tablo') is not null then
    create table if not exists ko98.maden_tablo_yedek_1220 as select * from ko98.maden_tablo;
    delete from ko98.maden_tablo; get diagnostics n = row_count; raise notice 'maden_tablo : % satır silindi', n;
  end if;
end $$;
update ko98.items set silindi = true where num in (select num from _m) and not silindi;
select 'kalan (envanter+depo): ' || (select count(*) from ko98.inventory where item_num in (select num from _m)) + (select count(*) from ko98.depo where item_num in (select num from _m));
