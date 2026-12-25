-- (k301) Pelerinler şimdilik ücretsiz: klan_pelerin_al Noah, Clan Point ve boya bedeli istemez; Caitharos şartı aranmaz.
--   Fonksiyonun geri kalanı (yetki, derece, ulus şartları) aynen kalır. Tekrar çalıştırmak zararsız.
do $$
declare f regprocedure; d text; y text;
begin
  select p.oid::regprocedure into f from pg_proc p where p.pronamespace = 'ko98'::regnamespace and p.proname = 'klan_pelerin_al';
  if f is null then raise exception 'klan_pelerin_al yok'; end if;
  d := pg_get_functiondef(f);
  y := replace(d, 'fiyat := t.fiyat;', 'fiyat := 0;');
  y := replace(y, 'cp := ceil(t.cp / 36.0)::int;', 'cp := 0;');
  y := replace(y, 'boya := 1000;', 'boya := 0;');
  y := replace(y, 'if not k.caitharos then raise', 'if false then raise');
  if y <> d then execute y; end if;
end $$;
notify pgrst, 'reload schema';
select 'Pelerin ücretsiz: ' || case when position('t.fiyat;' in d) = 0 and position('ceil(t.cp' in d) = 0 and position('boya := 1000' in d) = 0 then 'tamam' else 'EKSİK' end
from (select pg_get_functiondef(p.oid) d from pg_proc p where p.pronamespace = 'ko98'::regnamespace and p.proname = 'klan_pelerin_al') x;
