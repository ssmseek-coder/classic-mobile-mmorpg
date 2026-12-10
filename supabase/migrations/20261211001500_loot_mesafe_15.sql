-- Sandık alma mesafesi 8 m -> 15 m (Automatic Loot voucher istemcide 15 m'ye çıkarıldı)
do $$
declare d text;
begin
  select pg_get_functiondef(p.oid) into d from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='loot_take';
  if position('power(p_z - b.z, 2)) > 8 then' in d) = 0 then raise exception 'beklenen satir yok'; end if;
  d := replace(d, 'power(p_z - b.z, 2)) > 8 then', 'power(p_z - b.z, 2)) > 15 then');
  execute d;
end $$;
