-- ASGARD — "Her şey 1299" (k318): yaratıklar, doğma noktaları, droplar ve NPC'ler birebir KO 1299 sunucu verisine (OpenKO KN_online:
--   K_MONSTER, K_MONSTER_ITEM, K_NPCPOS, K_NPC) döner. Kullanıcı isteği (27.12.2026): "Her şey 1299".
-- Bölgeler: karus2004, elmo2004, eslantzone, moradon, war_a, dungeon_b1th, dungeon_b2th, arena, clanfight_b, freezone_b.
--  * monsters: 1299'daki 723 yaratığın ad / model / seviye / can / savunma / saldırı / exp / para değerleri 1299'a döner (boss işareti korunur).
--    1299'da olmayan özel yaratıklar (Dragon Tooth Soldier/Commander vb.) silinmez, yalnız doğma noktaları kalkar.
--  * monster_drops: 1299 yaratıklarının dropları K_MONSTER_ITEM'den yeniden kurulur (özel yaratıklarınki kalır).
--  * spawners: bu bölgelerdeki tüm doğma noktaları (yumurta / klan görevi hariç) silinir, 1299 K_NPCPOS ile yeniden kurulur.
--  * npc_placements: bu bölgelerdeki NPC'ler 1299 K_NPCPOS + K_NPC ad ve modelleriyle yeniden kurulur; muhafız ayarları korunur.
--  * Yedek: ko98.y1299_* tabloları (geri dönüş için). items / npc_shop / zones tablolarına dokunulmaz.
set local search_path to ko98;
do $$ begin
  if to_regclass('ko98.y1299_monsters') is not null then raise exception 'DURDU: zaten uygulanmış (ko98.y1299_monsters var). Hiçbir şey değişmedi.'; end if;
end $$;

create temp table _bolge(zone text primary key) on commit drop;
insert into _bolge values ('karus2004'),('elmo2004'),('eslantzone'),('moradon'),('war_a'),('dungeon_b1th'),('dungeon_b2th'),('arena'),('clanfight_b'),('freezone_b');

-- 0) yedekler
create table y1299_monsters as select * from monsters;
create table y1299_monster_drops as select * from monster_drops;
create table y1299_spawners as select * from spawners where zone in (select zone from _bolge);
create table y1299_mob_instances as select * from mob_instances where zone in (select zone from _bolge);
create table y1299_npc_placements as select * from npc_placements where zone in (select zone from _bolge);
create table y1299_muhafizlar as select m.*, p.npc_id as _npc_id from muhafizlar m join npc_placements p on p.id = m.placement_id;
alter table y1299_monsters enable row level security; alter table y1299_monster_drops enable row level security; alter table y1299_spawners enable row level security;
alter table y1299_mob_instances enable row level security; alter table y1299_npc_placements enable row level security; alter table y1299_muhafizlar enable row level security;

-- 1) 1299 verisi
create temp table _km(sid int primary key, name text, pid int, size int, grp int, act int, lvl int, exp int, loy int, hp int, mp int, atk int, ac int, hit int, eva int, dmg int,
  sp1 int, sp2 int, fr int, cr int, lr int, mr int, dr int, pr int, arng int, srng int, trng int, money int, item int) on commit drop;
insert into _km values
--MON--
;
create temp table _kmi(idx int primary key, i1 int, p1 int, i2 int, p2 int, i3 int, p3 int, i4 int, p4 int, i5 int, p5 int) on commit drop;
insert into _kmi values
--MIT--
;
create temp table _ksp(zone text, sid int, x real, z real, rad real, num int, reg int) on commit drop;
insert into _ksp values
--SP--
;
create temp table _knp(zone text, npc_id int, model text, name text, x real, z real, size int) on commit drop;
insert into _knp values
--NP--
;

-- 2) yaratık değerleri
update monsters m set name = k.name, pid = k.pid, size = k.size, grp = k.grp, act_type = k.act, level = k.lvl, exp = k.exp, loyalty = k.loy, hp = k.hp, mp = k.mp,
  atk = k.atk, ac = k.ac, hitrate = k.hit, evade = k.eva, damage = k.dmg, speed1 = k.sp1, speed2 = k.sp2, fire_r = k.fr, cold_r = k.cr, lightning_r = k.lr,
  magic_r = k.mr, disease_r = k.dr, poison_r = k.pr, attack_range = k.arng, search_range = k.srng, tracing_range = k.trng, money = k.money,
  model = null, custom = false, updated_at = now()
from _km k where k.sid = m.sid;
-- 1299'da olup tabloda olmayan yaratıklar eklenir
insert into monsters (sid, name, pid, size, grp, act_type, level, exp, loyalty, hp, mp, atk, ac, hitrate, evade, damage, speed1, speed2, fire_r, cold_r, lightning_r,
  magic_r, disease_r, poison_r, attack_range, search_range, tracing_range, money, boss, custom)
select sid, name, pid, size, grp, act, lvl, exp, loy, hp, mp, atk, ac, hit, eva, dmg, sp1, sp2, fr, cr, lr, mr, dr, pr, arng, srng, trng, money, 0, false
from _km k where not exists (select 1 from monsters m where m.sid = k.sid);

-- 3) droplar (gruplar: < 1000 → -grup, item_grup'ta varsa; eşya: items'ta varsa)
delete from monster_drops where sid in (select sid from _km);
-- (aynı eşya bir satırda iki kez geçebiliyor, ör. sid 3001 → şansları toplanır, en çok %100)
insert into monster_drops (sid, item_num, chance)
select k.sid, case when d.i < 1000 then -d.i else d.i end, least(100, round(sum(d.p) / 100.0, 3))
from _km k join _kmi x on x.idx = k.item
cross join lateral (values (x.i1, x.p1), (x.i2, x.p2), (x.i3, x.p3), (x.i4, x.p4), (x.i5, x.p5)) d(i, p)
where d.i > 0 and d.p > 0
  and ((d.i < 1000 and exists (select 1 from item_grup g where g.grp = d.i)) or (d.i >= 1000 and exists (select 1 from items t where t.num = d.i)))
group by 1, 2;

-- 4) doğma noktaları
delete from spawners where zone in (select zone from _bolge) and coalesce(egg, false) = false;
insert into spawners (zone, sid, x, z, radius, max_count, regen_sec, enabled, source)
select zone, sid, x, z, greatest(rad, case when num > 1 then 8 else 0 end), greatest(1, least(num, 50)), greatest(3, least(reg, 86400)), true, 'ko1299'
from _ksp where exists (select 1 from monsters m where m.sid = _ksp.sid);
do $$ declare r record; begin
  for r in select id from spawners where source = 'ko1299' order by id loop perform _sync_spawner(r.id); end loop;
end $$;

-- 5) NPC'ler (muhafız ayarları npc_id'ye göre yeniden bağlanır)
delete from muhafizlar where placement_id in (select id from npc_placements where zone in (select zone from _bolge));
delete from npc_placements where zone in (select zone from _bolge);
insert into npc_placements (zone, npc_id, model, name, x, z, dir, size)
select zone, npc_id, model, name, x, z, 0, size from _knp;
insert into muhafizlar (placement_id, zone, ulus, hasar, menzil, max_hp, hp, dogma_sn, updated_at)
select p.id, p.zone, a.ulus, a.hasar, a.menzil, a.max_hp, a.max_hp, a.dogma_sn, now()
from npc_placements p
join (select distinct on (_npc_id, zone) _npc_id, zone, ulus, hasar, menzil, max_hp, dogma_sn from y1299_muhafizlar order by _npc_id, zone) a
  on a._npc_id = p.npc_id and a.zone = p.zone;

-- 6) özet
select 'yaratık (1299)' as ne, count(*)::text as sayi from monsters m join _km k on k.sid = m.sid
union all select 'drop', count(*)::text from monster_drops where sid in (select sid from _km)
union all select 'doğma noktası', count(*)::text from spawners where source = 'ko1299'
union all select 'canlı mob', count(*)::text from mob_instances where zone in (select zone from _bolge)
union all select 'NPC', count(*)::text from npc_placements where zone in (select zone from _bolge)
union all select 'muhafız', count(*)::text from muhafizlar;
