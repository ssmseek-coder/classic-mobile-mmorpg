-- ASGARD — Ronark Land'e Dragon Tooth Soldier (8002, Lv58) ve Dragon Tooth Commander (8003, Lv68)
--   * Ronark'a özel: can ve savunma KO değerinin %30 fazlası (DTS 7571 HP / 542 AC, DTC 13724 HP / 651 AC)
--   * Diğer değerler KO K_MONSTER'dan (istemci mob-db/moblar.json); model Dragon Tooth Knight ile aynı (pid 1102). EXP mevcut DTK oranıyla ölçeklenir.
--   * Doğma: Ronark Land'deki El Morad ve Karus kasabalarına en yakın Ancient / Treant noktalarının yerine (o noktalar kapatılır, silinmez).
--     Ancient → DTS, Treant → DTC; tek tür varsa en yakın nokta DTC, sonraki DTS. Nokta başına 5 mob (Ronark düzeni).
--   * Drop (her satır ayrı zar, gruptan rastgele 1 parça): savaşçı / rogue / priest Chitin Shell %10'ar; Raptor, Shard, Iron Impact, Iron Bow, Mirage %5.
-- Yeni satır ekler; mevcut items / monsters / npcs satırlarına dokunmaz.
do $dt$
declare f numeric; g int; z record; ust record; n int := 0; nokta record; kul int[] := '{}'; s_yeni int; tur text;
begin
  if exists (select 1 from ko98.monsters where sid in (8002, 8003)) then raise exception 'Zaten uygulanmış (sid 8002/8003 var). Hiçbir şey değişmedi.'; end if;
  select * into z from ko98.zones where id = 'freezone_b';
  if z.elmo_x is null or z.karus_x is null then raise exception 'Ronark Land kasaba koordinatları bulunamadı.'; end if;

  f := coalesce((select exp from ko98.monsters where sid = 1114)::numeric / 33338, 1);
  insert into ko98.monsters (sid, name, level, hp, exp, atk, damage, ac, hitrate, evade, money, boss, pid, size, attack_range, search_range, tracing_range,
                             fire_r, cold_r, lightning_r, magic_r, disease_r, poison_r, loyalty, mp, grp, act_type, speed1, speed2, custom)
  values (8002, 'Dragon Tooth Soldier', 58, round(5824 * 1.3), round(37282 * f), 3, 564, round(417 * 1.3), 124, 268, 1080, 0, 1102, 110, 5, 7, 45, 76, 500, 146, 100, 146, 146, 0, 5491, 0, 1, 3, 6, true),
         (8003, 'Dragon Tooth Commander', 68, round(10557 * 1.3), round(29672 * f), 3, 805, round(501 * 1.3), 168, 367, 2100, 0, 1102, 170, 5, 10, 45, 70, 500, 70, 130, 130, 180, 0, 5491, 0, 1, 3, 6, true);

  -- eşya grupları (MAKE_ITEM_GROUP): 4 yeni grup
  g := greatest(coalesce((select max(grp) from ko98.item_grup), 0), 13007) + 1;
  insert into ko98.item_grup (grp, item_num)
    select g, num from ko98.items where num in (206001000, 206002000, 206003000, 206004000, 206005000)      -- savaşçı Chitin Shell
    union all select g + 1, num from ko98.items where num in (246001000, 246002000, 246003000, 246004000, 246005000)   -- rogue
    union all select g + 2, num from ko98.items where num in (286001000, 286002000, 286003000, 286004000, 286005000)   -- priest
    union all select g + 3, num from ko98.items where num in (156210000, 111210000, 146210000, 168410000, 126410000);  -- Raptor, Shard, Iron Impact, Iron Bow, Mirage
  if (select count(*) from ko98.item_grup where grp between g and g + 3) <> 20 then raise exception 'Eşyaların bir kısmı items tablosunda yok (20 bekleniyordu).'; end if;
  insert into ko98.monster_drops (sid, item_num, chance)
    select s, x.i, x.c from unnest(array[8002, 8003]) s, (values (-g, 10), (-(g + 1), 10), (-(g + 2), 10), (-(g + 3), 5)) x(i, c);

  -- doğma noktaları: her kasaba için en yakın Ancient / Treant noktaları
  for ust in select * from (values ('El Morad', z.elmo_x::real, z.elmo_z::real), ('Karus', z.karus_x::real, z.karus_z::real)) v(ad, bx, bz) loop
    for nokta in
      select s.*, m.name mad, row_number() over (order by (sqrt(power(s.x - 1024, 2) + power(s.z - 1024, 2)) > sqrt(power(ust.bx - 1024, 2) + power(ust.bz - 1024, 2))) desc, sqrt(power(s.x - ust.bx, 2) + power(s.z - ust.bz, 2))) sira
      from ko98.spawners s join ko98.monsters m on m.sid = s.sid
      where s.zone = 'freezone_b' and s.enabled and not s.egg and (m.name ilike 'ancient%' or m.name ilike 'treant%')
        and sqrt(power(s.x - ust.bx, 2) + power(s.z - ust.bz, 2)) <= 600 and not (s.id = any(kul))
      order by (sqrt(power(s.x - 1024, 2) + power(s.z - 1024, 2)) > sqrt(power(ust.bx - 1024, 2) + power(ust.bz - 1024, 2))) desc, sqrt(power(s.x - ust.bx, 2) + power(s.z - ust.bz, 2)) limit 2   -- önce kasabanın arka tarafı (harita merkezinden uzak), sonra en yakın
    loop
      tur := case when nokta.mad ilike 'ancient%' and exists (select 1 from ko98.spawners s2 join ko98.monsters m2 on m2.sid = s2.sid
                    where s2.zone = 'freezone_b' and s2.enabled and m2.name ilike 'treant%' and sqrt(power(s2.x - ust.bx, 2) + power(s2.z - ust.bz, 2)) <= 600) then 'DTS'
                  when nokta.mad ilike 'treant%' and exists (select 1 from ko98.spawners s2 join ko98.monsters m2 on m2.sid = s2.sid
                    where s2.zone = 'freezone_b' and s2.enabled and m2.name ilike 'ancient%' and sqrt(power(s2.x - ust.bx, 2) + power(s2.z - ust.bz, 2)) <= 600) then 'DTC'
                  when nokta.sira = 1 then 'DTC' else 'DTS' end;
      update ko98.spawners set enabled = false, updated_at = now() where id = nokta.id;
      perform ko98._sync_spawner(nokta.id);
      insert into ko98.spawners (zone, sid, x, z, radius, max_count, regen_sec, enabled, egg, source)
        values ('freezone_b', case tur when 'DTS' then 8002 else 8003 end, nokta.x, nokta.z, greatest(nokta.radius, 12), 5, greatest(coalesce(nokta.regen_sec, 30), 30), true, false, 'server')
        returning id into s_yeni;
      perform ko98._sync_spawner(s_yeni);
      kul := kul || nokta.id; n := n + 1;
      raise notice '% kasabası: % (spawner %, %,%) yerine % (spawner %)', ust.ad, nokta.mad, nokta.id, round(nokta.x), round(nokta.z), tur, s_yeni;
    end loop;
  end loop;
  if n = 0 then
    raise exception 'Ronark Land''de kasabalara yakın etkin Ancient / Treant noktası yok. Hiçbir şey değişmedi. Bölgedeki Ancient/Treant: %',
      coalesce((select string_agg(m.name || ' #' || s.id || ' (' || round(s.x) || ',' || round(s.z) || ', ' || s.enabled || ')', '; ')
                from ko98.spawners s join ko98.monsters m on m.sid = s.sid where s.zone = 'freezone_b' and (m.name ilike 'ancient%' or m.name ilike 'treant%')), 'hiç yok');
  end if;
end
$dt$;
