-- (k290) Border Defence War: oyuncuların BDW botlarına yeteneği ve R vuruşu işlemiyordu — bot_pvp_skill / bot_pvp_attack yalnız Ronark (freezone_b / c) botlarını kabul ediyordu.
--   İkisine de BDW haritası (in_dungeon04) eklenir. Fonksiyonların geri kalanı aynen kalır.
do $$
declare f regprocedure; d text; eski text := 'zone in (''freezone_b'', ''freezone_c'')'; n int := 0;
begin
  for f in select p.oid::regprocedure from pg_proc p where p.pronamespace = 'ko98'::regnamespace and p.proname in ('bot_pvp_skill', 'bot_pvp_attack') loop
    d := pg_get_functiondef(f);
    if position('in_dungeon04' in d) > 0 then continue; end if;
    if position(eski in d) = 0 then raise warning '%: bölge satırı bulunamadı', f; continue; end if;
    execute replace(d, eski, 'zone in (''freezone_b'', ''freezone_c'', ''in_dungeon04'')');
    n := n + 1;
  end loop;
  raise notice '% fonksiyon güncellendi', n;
end $$;
notify pgrst, 'reload schema';
select 'BDW bot vuruşu: ' || string_agg(p.proname || case when position('in_dungeon04' in pg_get_functiondef(p.oid)) > 0 then ' tamam' else ' EKSİK' end, ', ')
from pg_proc p where p.pronamespace = 'ko98'::regnamespace and p.proname in ('bot_pvp_skill', 'bot_pvp_attack');
