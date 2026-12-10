-- Tattoo (dövme) bonusları — korehberi.com/knight-online/rehberler/tattoo-dovme-sistemi
-- Solar +200 HP +40 DEF +%3 DMG +300 Weight · Lunar +150/+30/+%2/+200 · Stellar +100/+20/+%1/+150 · Nimbus +50 HP +10 DEF +100 Weight
-- Ağırlık: oyundaki ağırlık 0.1 birimli saklanır (ekranda /10) → ×10
alter table public.kostum_bonus add column if not exists ap int not null default 0, add column if not exists agirlik int not null default 0;

delete from public.kostum_bonus where num in (810930000,810930952,810931000,810931953,810932000,810932954,810933000,810933955);
insert into public.kostum_bonus (num, hp, ac, exp, noah, etiket, ap, agirlik) values
  (810930000, 200, 40, 0, 0, 'Solar Tattoo', 3, 3000), (810930952, 200, 40, 0, 0, 'Solar Tattoo', 3, 3000),
  (810931000, 150, 30, 0, 0, 'Lunar Tattoo', 2, 2000), (810931953, 150, 30, 0, 0, 'Lunar Tattoo', 2, 2000),
  (810932000, 100, 20, 0, 0, 'Stellar Tattoo', 1, 1500), (810932954, 100, 20, 0, 0, 'Stellar Tattoo', 1, 1500),
  (810933000,  50, 10, 0, 0, 'Nimbus Tattoo', 0, 1000), (810933955,  50, 10, 0, 0, 'Nimbus Tattoo', 0, 1000);

do $$
declare d text; o text;
begin
  d := pg_get_functiondef('public._recalc(bigint)'::regprocedure); o := d;
  d := replace(d, 'k_np int := 0; k_ad jsonb', 'k_np int := 0; k_wt int := 0; k_ad jsonb');
  d := replace(d, 'select kbn.hp, kbn.ac, kbn.exp, kbn.noah, i.name from inventory', 'select kbn.hp, kbn.ac, kbn.exp, kbn.noah, kbn.ap, kbn.agirlik, i.name from inventory');
  d := replace(d, 'k_noah := k_noah + kb.noah; k_ad', 'k_noah := k_noah + kb.noah; k_ap := k_ap + kb.ap; k_wt := k_wt + kb.agirlik; k_ad');
  d := replace(d, 'then 200 else 0 end,', 'then 200 else 0 end + k_wt,');
  if d = o or position('k_wt := k_wt + kb.agirlik' in d) = 0 or position('else 0 end + k_wt' in d) = 0 or position('kbn.ap, kbn.agirlik' in d) = 0 or position('k_wt int := 0' in d) = 0 then raise exception '_recalc yaması uygulanamadı'; end if;
  execute d;
end $$;
