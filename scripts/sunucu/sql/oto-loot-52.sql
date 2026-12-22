-- (k214) Voucher of Automatic Loot: otomatik toplama mesafesi 40 m → 52 m (+%30). Tekrar çalıştırmak zararsız.
do $$
declare f record; d text; y text;
begin
  for f in select p.oid from pg_proc p join pg_namespace s on s.oid = p.pronamespace where s.nspname = 'ko98' and p.proname = 'loot_oto' loop
    d := pg_get_functiondef(f.oid); y := replace(d, ', 2)) > 40 then', ', 2)) > 52 then');
    if y <> d then execute y; raise notice 'güncellendi: %', f.oid::regprocedure; else raise notice 'değişiklik yok (zaten 52 ya da farklı tanım): %', f.oid::regprocedure; end if;
  end loop;
end $$;
