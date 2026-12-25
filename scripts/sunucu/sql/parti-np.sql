-- (k294) Partide ulus puanı (NP):
--   1) Oyuncu düşman öldürünce (oyuncu ya da bot) aynı partideki, aynı haritada 50 m içindeki üyeler de aynı NP'yi alır.
--      _pvp_oldurme, bot_pvp_attack, bot_pvp_skill fonksiyonlarındaki NP satırının ardına _parti_np çağrısı eklenir (geri kalanı aynen kalır).
--   2) Oyuncunun partisindeki bot bir düşmanı öldürünce NP o oyuncuya (ve yakındaki parti üyelerine) gelir: bot_parti_np (yalnız oyun sunucusu).
set search_path to ko98;

create or replace function ko98._parti_np(p_char bigint, p_np int) returns int language plpgsql security definer set search_path to 'ko98' as $$
declare k characters; n int := 0; ay int := to_char(now() at time zone 'Europe/Istanbul', 'YYYYMM')::int;
begin
  if coalesce(p_np, 0) <= 0 then return 0; end if;
  select * into k from characters where id = p_char; if k.id is null then return 0; end if;
  update characters c set ulus_puani = c.ulus_puani + p_np,
      ulus_puani_ay = case when c.ulus_puani_donem = ay then c.ulus_puani_ay else 0 end + p_np, ulus_puani_donem = ay
    from parti_uye x join parti_uye y on y.parti_id = x.parti_id
    where x.char_id = k.id and y.char_id = c.id and c.id <> k.id and c.nation = k.nation and c.zone = k.zone
      and coalesce(c.dead, false) = false and abs(c.x - k.x) <= 50 and abs(c.z - k.z) <= 50;
  get diagnostics n = row_count;
  return n;
end $$;
revoke all on function ko98._parti_np(bigint, int) from public, anon, authenticated;

create or replace function ko98.bot_parti_np(p jsonb) returns jsonb language plpgsql security definer set search_path to 'ko98' as $$
declare e jsonb; k characters; kazanc int; ay int := to_char(now() at time zone 'Europe/Istanbul', 'YYYYMM')::int; n int := 0;
begin
  for e in select * from jsonb_array_elements(coalesce(p, '[]'::jsonb)) loop
    select * into k from characters where id = (e->>'c')::bigint for update;
    if k.id is null or k.nation = (e->>'h')::int or not _savas_bolgesi(k.zone) then continue; end if;
    kazanc := 32;
    if exists (select 1 from towers where zone = k.zone and kind = 'anit' and sahip_ulus = k.nation) then kazanc := round(kazanc * 1.1); end if;
    kazanc := floor(kazanc * (100 + _etkinlik_oran('np', k.server_id)) / 100.0) + _premium_np_ek(k.owner) + _klan_prem(k.klan_id, 'np');
    update characters set ulus_puani = ulus_puani + kazanc,
      ulus_puani_ay = case when ulus_puani_donem = ay then ulus_puani_ay else 0 end + kazanc, ulus_puani_donem = ay where id = k.id;
    perform _parti_np(k.id, kazanc);
    n := n + 1;
  end loop;
  return jsonb_build_object('ok', true, 'n', n);
end $$;
revoke all on function ko98.bot_parti_np(jsonb) from public, anon, authenticated;
grant execute on function ko98.bot_parti_np(jsonb) to service_role;

-- NP satırının ardına parti paylaşımı
do $$
declare f regprocedure; d text; y text; n int := 0;
begin
  for f in select p.oid::regprocedure from pg_proc p where p.pronamespace = 'ko98'::regnamespace and p.proname in ('_pvp_oldurme', 'bot_pvp_attack', 'bot_pvp_skill') loop
    d := pg_get_functiondef(f);
    if position('_parti_np' in d) > 0 then n := n + 1; continue; end if;
    y := regexp_replace(d, '(update characters set ulus_puani = ulus_puani \+ kazanc,[^;]*?where id = (\w+)\.id;)', '\1 perform _parti_np(\2.id, kazanc);', 'g');
    if y = d then raise warning '%: NP satırı bulunamadı', f; continue; end if;
    execute y; n := n + 1;
  end loop;
  raise notice '% fonksiyon parti NP ile', n;
end $$;

notify pgrst, 'reload schema';
select 'Parti NP: ' || string_agg(p.proname || case when position('_parti_np' in pg_get_functiondef(p.oid)) > 0 then ' tamam' else ' EKSİK' end, ', ' order by p.proname)
  || ' | bot_parti_np: ' || (select count(*) from pg_proc where pronamespace = 'ko98'::regnamespace and proname = 'bot_parti_np')
from pg_proc p where p.pronamespace = 'ko98'::regnamespace and p.proname in ('_pvp_oldurme', 'bot_pvp_attack', 'bot_pvp_skill');
