-- Accredited → Royal geçiş şartı ve pelerin fiyatları %50 düşürüldü (istek).
--   Royal Knight: 100.000.000 → 50.000.000 Noah, 25.000 → 12.500 Clan Point
--   Pelerin (pelerin_tbl): Noah ve Clan Point maliyetleri yarıya (eski değerler pelerin_tbl_yedek_1210 tablosunda)
create table if not exists pelerin_tbl_yedek_1210 as select * from pelerin_tbl;
alter table pelerin_tbl_yedek_1210 enable row level security;
update pelerin_tbl set fiyat = fiyat / 2, cp = cp / 2 where fiyat > 0 or cp > 0;   -- yalnız bir kez uygulanır (yedekten geri alınabilir)

do $$
declare d text; n text;
begin
  d := pg_get_functiondef('public.klan_royal_yap(bigint)'::regprocedure);
  n := replace(replace(replace(replace(d, '100000000', '50000000'), '100.000.000', '50.000.000'), '25000', '12500'), '25.000', '12.500');
  if n = d then raise exception 'klan_royal_yap: eşleşme yok'; end if;
  execute n;
  d := pg_get_functiondef('public.klan_derece_yukselt(bigint)'::regprocedure);
  n := replace(d, '100.000.000 Noah ve 25.000 Clan Point', '50.000.000 Noah ve 12.500 Clan Point');
  if n = d then raise exception 'klan_derece_yukselt: eşleşme yok'; end if;
  execute n;
end $$;
