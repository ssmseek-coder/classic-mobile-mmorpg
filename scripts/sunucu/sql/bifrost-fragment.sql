-- (k245) Bifrost taşları (Fragment): 7 eşya, orijinal KO numaraları ve simgeleriyle.
--   Fragment of Gluttony'nin simgesi oyunun simge atlasında olmadığından özel simge (ozel:fragment-gluttony).
--   Satır Abyss Gem'den kopyalanır (çanta eşyası, üst üste biner); varsa dokunulmaz.
--   Ayrıca CR ödülündeki %30 taş listesine (cr_tas) eklenir.
set search_path to ko98;

insert into ko98.items
select (jsonb_populate_record(null::ko98.items, to_jsonb(i) || jsonb_build_object(
  'num', v.num, 'name', v.ad, 'kind', 97, 'countable', 1, 'buy_price', v.fiyat, 'sell_price', v.fiyat / 10, 'icon', -1, 'icon_key', v.ikon,
  'approx_icon', false, 'custom', true, 'org_num', v.num, 'kaynak_num', null,
  'aciklama', format('Bifrost taşı (%s, %s). Değer sırası: %s / 7.', v.renk, v.mob, v.sira)))).*
from ko98.items i,
  (values (389166000, 'Fragment of Avarice',   700000, '3_8916_60_0',           'mor',     'Greed',    1),
          (389165000, 'Fragment of Jealousy',  600000, '3_8916_50_0',           'mavi',    'Envy',     2),
          (389164000, 'Fragment of Lechery',   500000, '3_8916_40_0',           'turkuaz', 'Lust',     3),
          (389163000, 'Fragment of Sloth',     400000, '3_8916_30_0',           'siyah',   'Sloth',    4),
          (389162000, 'Fragment of Rage',      300000, '3_8916_20_0',           'sarı',    'Wrath',    5),
          (389161000, 'Fragment of Gluttony',  200000, 'ozel:fragment-gluttony', 'yeşil',   'Gluttony', 6),
          (389160000, 'Fragment of Arrogance', 100000, '3_8916_00_0',           'kırmızı', 'Pride',    7)) v(num, ad, fiyat, ikon, renk, mob, sira)
where i.num = 379106000
on conflict do nothing;

-- CR ödülündeki %30 taş: 7 Fragment'ten biri (cr-odul-2.sql çalıştırıldıysa)
do $$ begin
  if to_regclass('ko98.cr_tas') is not null then
    insert into ko98.cr_tas (item_num, ad) select num, name from ko98.items where num between 389160000 and 389166000 and num % 1000 = 0 on conflict do nothing;
    raise notice 'CR taş listesi: % eşya', (select count(*) from ko98.cr_tas);
  else raise notice 'cr_tas yok (CR ödül betiği çalıştırılmamış)'; end if;
end $$;

select 'Fragment eşyası: ' || count(*) from ko98.items where num between 389160000 and 389166000 and num % 1000 = 0;
