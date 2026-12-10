-- Tek el / çift el kuralı: çift el silah (Slot 3) yalnız sağ ele, yay (Slot 4) yalnız sol ele takılır.
do $$
declare d text;
begin
  select pg_get_functiondef(p.oid) into d from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='_can_equip';
  if position('when 3 then pos in (6, 8) when 4 then pos in (6, 8)' in d) = 0 then raise exception 'beklenen satir yok'; end if;
  d := replace(d, 'when 3 then pos in (6, 8) when 4 then pos in (6, 8)', 'when 3 then pos = 6 when 4 then pos = 8');
  execute d;
end $$;
