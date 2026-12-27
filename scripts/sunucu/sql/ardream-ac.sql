-- (k336) Ardream açılışı: 1299 FreeZone haritası Ardream (freezone_a) olarak, iki ulusa, Lv 50-70. Ronark Land (freezone_b) kapanır.
--   * kapi_warp: kale kapılarındaki Ardream satırları açık, Lv 50-70; Ronark Land satırları kapalı.
--   * warp_git (Moradon kapısı): Ardream açık (Lv 50-70), Ronark Land kapalı; Ardream Karus kapısı 1299 haritasındaki yerine (833.5, 120.6).
--   * kapi_git / warp_git: "60'a ulaşan giremez" kuralı → "71'e ulaşan giremez". ardream_seviye_kontrol: 59 → 70.
--   * bot_pvp_attack / bot_tick: Ardream botları da (eskiden yalnız Ronark bölgeleri).
--   * zones: freezone_a açık (available), freezone_b kapalı.
--   * spawners: Ardream'e 81 doğma noktası / 303 yaratık (Ronark Land'in Lv 50-70 yaratıkları; ortaya yaklaştıkça güçlenir). source = 'ardream1299'.
-- Ronark Land'deki yaratıklar ve NPC'ler silinmez (yalnız giriş kapanır). Tekrar çalıştırmak zararsız.
set search_path to ko98;

create or replace function pg_temp._yama(p_ad text, eski text, yeni text, zorunlu boolean) returns int language plpgsql as $f$
declare r record; d text; n int := 0;
begin
  for r in select p.oid from pg_proc p join pg_namespace s on s.oid = p.pronamespace where s.nspname = 'ko98' and p.proname = p_ad loop
    d := pg_get_functiondef(r.oid);
    if position(eski in d) > 0 then execute replace(d, eski, yeni); n := n + 1; end if;
  end loop;
  if n = 0 and zorunlu and not exists (
      select 1 from pg_proc p join pg_namespace s on s.oid = p.pronamespace where s.nspname = 'ko98' and p.proname = p_ad and position(yeni in pg_get_functiondef(p.oid)) > 0) then
    raise exception '% yamasi uygulanamadi: %', p_ad, left(eski, 80);
  end if;
  return n;
end $f$;

-- 1) Moradon kapısı (warp_git)
select pg_temp._yama('warp_git', $a$  if p_hedef = 'ardream' and not gm then return jsonb_build_object('ok', false, 'mesaj', 'Ardream is currently closed.'); end if;
$a$, '', false);
select pg_temp._yama('warp_git', $a$hz_zone := 'freezone_a'; smin := 30; smax := 59;$a$, $a$hz_zone := 'freezone_a'; smin := 50; smax := 70;$a$, true);
select pg_temp._yama('warp_git', $a$if p_hedef in ('ardream', 'ronarkbase', 'folk') and not gm then$a$, $a$if p_hedef in ('ronark', 'ronarkbase', 'folk') and not gm then$a$, true);
select pg_temp._yama('warp_git', $a$power(p_x - 840.5, 2) + power(p_z - 125.5, 2)$a$, $a$power(p_x - 833.5, 2) + power(p_z - 120.6, 2)$a$, true);
select pg_temp._yama('warp_git', $a$Karus 840.5/125.5$a$, $a$Karus 833.5/120.6$a$, false);
-- 2) "seviyeye ulaşan giremez" kuralı (warp_git + kale kapıları kapi_git)
select pg_temp._yama(f, $a$coalesce(c.en_yuksek_seviye, c.level) >= 60$a$, $a$coalesce(c.en_yuksek_seviye, c.level) > 70$a$, true) from unnest(array['warp_git', 'kapi_git']) f;
select pg_temp._yama(f, $a$'Characters that have reached level 60 cannot enter Ardream.'$a$, $a$'Characters that have reached level 71 cannot enter Ardream.'$a$, true) from unnest(array['warp_git', 'kapi_git']) f;
-- 3) Ardream'de kalma sınırı (her 10 sn istemci sorar)
select pg_temp._yama('ardream_seviye_kontrol', $a$(c.level <= 59 and coalesce(c.en_yuksek_seviye, c.level) <= 59)$a$, $a$(c.level <= 70 and coalesce(c.en_yuksek_seviye, c.level) <= 70)$a$, true);
-- 4) botlar Ardream'de de PvP yapar / can yeniler
--    (canlıdaki liste farklı olabilir: ('freezone_b', 'freezone_c', 'in_dungeon04') vb. → listenin başına freezone_a eklenir; bulunamazsa atlanır, özette görünür)
select pg_temp._yama(f, $a$in ('freezone_b', $a$, $a$in ('freezone_a', 'freezone_b', $a$, false) from unnest(array['bot_pvp_attack', 'bot_tick']) f;
select pg_temp._yama(f, $a$in ('freezone_b','$a$, $a$in ('freezone_a','freezone_b','$a$, false) from unnest(array['bot_pvp_attack', 'bot_tick']) f;

-- 5) kale kapıları, bölge listesi
update kapi_warp set kilit = null, seviye_min = 50, seviye_max = 70 where hedef_zone = 'freezone_a';
update kapi_warp set kilit = 'kapali' where hedef_zone = 'freezone_b';
update zones set available = true where id = 'freezone_a';
update zones set available = false where id = 'freezone_b';

-- 6) Ardream yaratıkları (sid, x, z, yarıçap, adet, yeniden doğma sn)
create temp table _ard(sid int, x real, z real, rad real, num int, reg int) on commit drop;
insert into _ard values
  (2221, 440, 488, 12, 3, 45),
  (1741, 544, 612, 12, 3, 40),
  (1311, 420, 596, 12, 3, 120),
  (2022, 648, 544, 12, 3, 40),
  (2122, 592, 408, 12, 3, 40),
  (2221, 432, 416, 12, 3, 45),
  (1741, 500, 380, 12, 3, 40),
  (1311, 640, 616, 12, 3, 120),
  (2022, 664, 472, 12, 3, 40),
  (2122, 496, 680, 12, 3, 40),
  (2221, 368, 484, 12, 3, 45),
  (1741, 376, 656, 12, 3, 40),
  (1311, 604, 708, 12, 3, 120),
  (2022, 312, 532, 12, 3, 40),
  (2122, 736, 540, 12, 3, 40),
  (2221, 528, 752, 12, 3, 45),
  (1741, 400, 728, 12, 3, 40),
  (1311, 296, 612, 12, 3, 120),
  (2022, 760, 432, 12, 3, 40),
  (2122, 764, 608, 12, 3, 40),
  (2221, 264, 424, 12, 3, 45),
  (1206, 724, 312, 12, 4, 120),
  (608, 216, 536, 12, 4, 120),
  (1310, 824, 488, 12, 4, 40),
  (2121, 536, 216, 12, 4, 40),
  (2021, 612, 220, 12, 4, 40),
  (2802, 788, 352, 12, 4, 60),
  (2805, 796, 688, 12, 4, 60),
  (2808, 464, 196, 12, 4, 60),
  (1207, 836, 416, 12, 4, 120),
  (1305, 216, 668, 12, 4, 120),
  (1106, 856, 556, 12, 4, 120),
  (1206, 240, 336, 12, 4, 120),
  (608, 692, 232, 12, 4, 120),
  (1310, 192, 432, 12, 4, 40),
  (2121, 848, 628, 12, 4, 40),
  (2021, 360, 832, 12, 4, 40),
  (2802, 176, 604, 12, 4, 60),
  (2805, 424, 872, 12, 4, 60),
  (2808, 308, 228, 12, 4, 60),
  (1207, 788, 268, 12, 4, 120),
  (1305, 144, 524, 12, 4, 120),
  (1106, 576, 900, 12, 4, 120),
  (1206, 804, 784, 12, 4, 120),
  (608, 236, 788, 12, 4, 120),
  (1310, 908, 488, 12, 4, 40),
  (2121, 216, 268, 12, 4, 40),
  (2021, 652, 908, 12, 4, 40),
  (2802, 460, 124, 12, 4, 60),
  (2801, 472, 928, 12, 4, 40),
  (2804, 692, 156, 12, 4, 40),
  (2807, 864, 744, 12, 4, 40),
  (507, 928, 572, 12, 4, 120),
  (512, 912, 400, 12, 4, 40),
  (1203, 556, 112, 12, 4, 120),
  (612, 160, 740, 12, 4, 40),
  (613, 100, 600, 12, 4, 120),
  (1204, 112, 388, 12, 4, 120),
  (1304, 384, 116, 12, 4, 120),
  (508, 724, 908, 12, 4, 120),
  (607, 236, 196, 12, 4, 120),
  (1205, 316, 140, 12, 4, 120),
  (2801, 904, 304, 12, 4, 40),
  (2804, 636, 96, 12, 4, 40),
  (2807, 76, 472, 12, 4, 40),
  (507, 104, 692, 12, 4, 120),
  (512, 136, 292, 12, 4, 40),
  (1203, 344, 940, 12, 4, 120),
  (612, 828, 864, 12, 4, 40),
  (613, 880, 236, 12, 4, 120),
  (1204, 952, 692, 12, 4, 120),
  (1304, 52, 540, 12, 4, 120),
  (508, 152, 196, 12, 4, 120),
  (607, 948, 772, 12, 4, 120),
  (1205, 116, 816, 12, 4, 120),
  (2801, 912, 836, 12, 4, 40),
  (2804, 204, 112, 12, 4, 40),
  (2807, 276, 60, 12, 4, 40),
  (507, 104, 136, 12, 4, 120),
  (512, 84, 908, 12, 4, 40),
  (1203, 144, 72, 12, 4, 120);
delete from mob_instances where spawner_id in (select id from spawners where zone = 'freezone_a' and source = 'ardream1299');
delete from spawners where zone = 'freezone_a' and source = 'ardream1299';
insert into spawners (zone, sid, x, z, radius, max_count, regen_sec, enabled, source)
select 'freezone_a', a.sid, a.x, a.z, a.rad, a.num, a.reg, true, 'ardream1299' from _ard a where exists (select 1 from monsters m where m.sid = a.sid);
do $$ declare r record; begin
  for r in select id from spawners where source = 'ardream1299' order by id loop perform _sync_spawner(r.id); end loop;
end $$;

notify pgrst, 'reload schema';

-- 7) özet (beklenen: 81 / 303 / 14 / 0 ...)
select 'Ardream doğma noktası' ne, count(*)::text sayi from spawners where source = 'ardream1299'
union all select 'Ardream canlı yaratık', count(*)::text from mob_instances where zone = 'freezone_a'
union all select 'Ardream kale kapısı (açık, Lv 50-70)', count(*)::text from kapi_warp where hedef_zone = 'freezone_a' and kilit is null and seviye_min = 50 and seviye_max = 70
union all select 'Ronark Land kale kapısı açık kalan', count(*)::text from kapi_warp where hedef_zone = 'freezone_b' and kilit is distinct from 'kapali'
union all select 'başka Ardream doğma noktası', count(*)::text from spawners where zone = 'freezone_a' and source is distinct from 'ardream1299'
union all select 'Ronark Land''de bulunan oyuncu', count(*)::text from characters where zone = 'freezone_b'
union all select 'Ardream botlara açık: ' || p.proname, (position('freezone_a' in pg_get_functiondef(p.oid)) > 0)::text
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'ko98' and p.proname in ('bot_pvp_attack', 'bot_tick');
