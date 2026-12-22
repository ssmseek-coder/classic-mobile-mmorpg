-- (k229) Blessing Upgrade +7 %100 (379152000) örse başka bir yükseltme parşömeniyle (ör. Blessed Upgrade Scroll) birlikte konunca
--   "Tek tür parşömen kullanılabilir" hatası çıkıyordu. Artık Blessing varsa diğer yükseltme parşömenleri yok sayılır ve harcanmaz;
--   yalnız Blessing harcanır (Trina da harcanmaz: Blessing zaten %100). Tekrar çalıştırmak zararsız.
do $$
declare d text; y text;
  eski constant text := E'  if (rebirth and revers) or (select count(distinct x) from unnest(tur) x) > 1 then';
begin
  d := pg_get_functiondef('ko98.ors_yukselt(bigint,integer,integer[],boolean)'::regprocedure);
  if position('k229 Blessing tek' in d) > 0 then raise notice 'zaten uygulanmış'; return; end if;
  y := replace(d, eski,
       E'  if 379152000 = any(tur) then   /* k229 Blessing tek */\n'
    || E'    harca := array(select h from unnest(harca) h where not coalesce((select i.item_num from inventory i where i.char_id = c.id and i.slot = h) = any(YUKSELT || 700002000), false))\n'
    || E'      || (select i.slot from inventory i where i.char_id = c.id and i.slot = any(p_mats) and i.item_num = 379152000 order by i.slot limit 1);\n'
    || E'    tur := array[379152000]; parsomen := 1; kutsal := false;\n'
    || E'  end if;\n' || eski);
  if y = d then raise exception 'tek tür satırı bulunamadı (değişiklik yapılmadı)'; end if;
  execute y;
  raise notice 'Blessing tek parşömen kuralı etkin';
end $$;
