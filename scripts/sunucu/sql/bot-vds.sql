-- ASGARD — oyun sunucusu (VDS) botları için veritabanı tarafı (k179). Yalnız service_role çağırabilir.
--   bot_vds_kayit(p): Ronark Land botlarını bot_registry'ye yazar (rol 'vds'; oyuncu bunlara bot_pvp_attack ile vurabilir, NP kazanır).
--   bot_vds_tick(p): saniyede bir — bot öldürdüğü moblar, botun oyuncuya / karşı bota vuruşları, kapıda dirilme; Ronark botlarının can durumunu döndürür.
-- Var olan bot_tick (cron) 'vds' rolündeki botlara dokunmaz. Geri almak: update ko98.bot_registry set enabled = false where role = 'vds';
alter table ko98.bot_registry drop constraint if exists bot_registry_role_check;
alter table ko98.bot_registry add constraint bot_registry_role_check check (role = any (array['town', 'patrol', 'farm', 'pk', 'priest', 'vds']));

create or replace function ko98.bot_vds_kayit(p jsonb) returns integer
language plpgsql security definer set search_path to 'ko98' as $$
declare n int;
begin
  update bot_registry set enabled = false where role = 'vds' and id not in (select e->>'id' from jsonb_array_elements(p) e);
  insert into bot_registry (id, name, zone, channel, role, enabled, nation, race, cls, level, face, hair, sr, gear, origin_x, origin_y, origin_z, radius, speed, phase, state,
                            spawn_x, spawn_z, hp, max_hp, ap, ac, dead_until)
  select e->>'id', left(e->>'name', 20), e->>'zone', 1, 'vds', true, (e->>'nation')::smallint, (e->>'race')::smallint, (e->>'cls')::smallint, least(80, (e->>'level')::int)::smallint,
         (e->>'face')::smallint, (e->>'hair')::smallint, 0, coalesce(e->'gear', '[]'::jsonb), (e->>'x')::real, 0, (e->>'z')::real, 60, 1, 0, '{}'::jsonb,
         (e->>'x')::real, (e->>'z')::real, pr.hp, pr.hp, pr.ap, pr.ac, null
    from jsonb_array_elements(p) e cross join lateral ko98._bot_profil((e->>'cls')::int) pr
  on conflict (id) do update set name = excluded.name, zone = excluded.zone, role = 'vds', enabled = true, nation = excluded.nation, race = excluded.race,
    cls = excluded.cls, level = excluded.level, face = excluded.face, hair = excluded.hair, gear = excluded.gear, spawn_x = excluded.spawn_x, spawn_z = excluded.spawn_z,
    ap = excluded.ap, ac = excluded.ac, max_hp = excluded.max_hp, hp = coalesce(bot_registry.hp, excluded.max_hp);
  get diagnostics n = row_count;
  return n;
end $$;

create or replace function ko98.bot_vds_tick(p jsonb) returns jsonb
language plpgsql security definer set search_path to 'ko98' as $$
declare
  e jsonb; s text; m record; b bot_registry; t bot_registry; c characters; topic text;
  dmg int; base numeric; nhp int; cur int; miss boolean; a real; r real; n_mob int := 0; n_pk int := 0; n_bb int := 0;
begin
  -- 1) botun öldürdüğü moblar (boss değil, canlı olanlar): öldü + doğurucusunun alanında yeni yerde, doğma süresi kadar sonra
  for e in select * from jsonb_array_elements(coalesce(p->'mob', '[]'::jsonb)) loop
    select mi.id, s2.x as sx, s2.z as sz, s2.radius as sr, s2.regen_sec into m
      from mob_instances mi join spawners s2 on s2.id = mi.spawner_id join monsters mo on mo.sid = mi.sid
     where mi.id = (e #>> '{}')::bigint and (mi.dead_until is null or mi.dead_until < now()) and coalesce(mo.boss, 0) = 0;
    if m.id is null then continue; end if;
    a := random() * 2 * pi(); r := sqrt(random()) * coalesce(m.sr, 5);
    update mob_instances set hp = 0, dead_until = now() + make_interval(secs => coalesce(m.regen_sec, 30)), x = m.sx + cos(a) * r, z = m.sz + sin(a) * r,
      updated_at = now(), son_hasar = now() where id = m.id;
    n_mob := n_mob + 1;
  end loop;

  -- 2) bot → oyuncu (Ronark Land): bot_tick'teki KO formülü; oyuncu ölümü normal PvP ölümü gibi
  for e in select * from jsonb_array_elements(coalesce(p->'oyuncu', '[]'::jsonb)) loop
    select * into b from bot_registry where id = e->>'bot' and enabled and role = 'vds' and (dead_until is null or dead_until < clock_timestamp());
    if b.id is null then continue; end if;
    select * into c from characters where id = (e->>'char')::bigint for update;
    if c.id is null or c.dead or c.zone <> b.zone or c.nation = b.nation or coalesce(c.gm_olumsuz, false)
       or (c.koruma_bitis is not null and c.koruma_bitis > now()) then continue; end if;
    topic := 'bolge:' || b.zone || ':k' || b.channel;
    miss := random() < least(0.35, greatest(0.03, coalesce((c.ability->>'eva')::numeric, 0) / 500.0 * 0.12)) * 0.1;
    base := floor(b.ap * 200.0 / (coalesce((c.ability->>'ac')::numeric, 0) + 240));
    dmg := case when miss then 0 else greatest(1, round(ko98._ko_pvp_son((0.85 * base + 0.3 * floor(random() * (base + 1)))::numeric, b.zone) * ko98._ko_sinif_kat(b.nation * 100 + b.cls, c.class)))::int end;
    if dmg > 0 then
      perform set_config('ko.olum_pvp', '1', true);
      update characters set hp = greatest(0, hp - dmg), dead = (hp - dmg) <= 0 where id = c.id returning hp into cur;
    else cur := c.hp; end if;
    perform realtime.send(jsonb_build_object('from', b.id, 'hedef', c.id::text, 'damage', dmg, 'miss', miss, 'hp', cur, 'max_hp', c.max_hp,
      'dead', cur <= 0, 'ad', b.name, 'an', b.nation, 'npk', 0), 'pvp', topic, false);
    n_pk := n_pk + 1;
  end loop;

  -- 3) bot → karşı ulus botu
  for e in select * from jsonb_array_elements(coalesce(p->'bot', '[]'::jsonb)) loop
    select * into b from bot_registry where id = e->>'bot' and enabled and role = 'vds' and (dead_until is null or dead_until < clock_timestamp());
    select * into t from bot_registry where id = e->>'hedef' and enabled and role = 'vds' and (dead_until is null or dead_until < clock_timestamp()) for update;
    if b.id is null or t.id is null or b.nation = t.nation or b.zone <> t.zone then continue; end if;
    topic := 'bolge:' || t.zone || ':k' || t.channel;
    base := floor(b.ap * 200.0 / (coalesce(t.ac, 0) + 240));
    dmg := greatest(1, round(ko98._ko_pvp_son((0.85 * base + 0.3 * floor(random() * (base + 1)))::numeric, b.zone)))::int;
    nhp := greatest(0, coalesce(t.hp, t.max_hp, 1) - dmg);
    if nhp = 0 then
      update bot_registry set hp = 0, dead_until = clock_timestamp() + interval '20 seconds' where id = t.id;
      perform realtime.send(jsonb_build_object('id', t.id, 'n', 'dead', 'h', 1), 'anim', topic, false);
    else update bot_registry set hp = nhp where id = t.id; end if;
    perform realtime.send(jsonb_build_object('id', t.id, 'hp', nhp, 'max_hp', t.max_hp, 'dead', nhp = 0), 'hp', topic, false);
    n_bb := n_bb + 1;
  end loop;

  -- 4) kapıda dirilme
  for s in select * from jsonb_array_elements_text(coalesce(p->'dirilt', '[]'::jsonb)) loop
    update bot_registry set hp = max_hp, dead_until = null where id = s and role = 'vds' and dead_until is not null and dead_until <= clock_timestamp() returning * into b;
    if b.id is null then continue; end if;
    topic := 'bolge:' || b.zone || ':k' || b.channel;
    perform realtime.send(jsonb_build_object('id', b.id, 'n', 'stopx', 'h', 0), 'anim', topic, false);
    perform realtime.send(jsonb_build_object('id', b.id, 'hp', b.max_hp, 'max_hp', b.max_hp), 'hp', topic, false);
    b := null;
  end loop;

  -- 5) yaşayan yaralı botlar yavaşça can toplar (saniyede %1)
  update bot_registry set hp = least(max_hp, hp + greatest(1, round(max_hp * 0.01))::int)
   where role = 'vds' and enabled and dead_until is null and hp < max_hp;

  return jsonb_build_object('mob', n_mob, 'pk', n_pk, 'bb', n_bb,
    'botlar', (select coalesce(jsonb_agg(jsonb_build_array(id, hp, max_hp,
      case when dead_until > clock_timestamp() then (extract(epoch from dead_until) * 1000)::bigint end)), '[]'::jsonb)
      from bot_registry where role = 'vds' and enabled));
end $$;

revoke all on function ko98.bot_vds_kayit(jsonb) from public, anon, authenticated;
revoke all on function ko98.bot_vds_tick(jsonb) from public, anon, authenticated;
grant execute on function ko98.bot_vds_kayit(jsonb) to service_role;
grant execute on function ko98.bot_vds_tick(jsonb) to service_role;

notify pgrst, 'reload schema';
select 'bot_vds_kayit + bot_vds_tick hazır; mevcut vds botu: ' || count(*) from ko98.bot_registry where role = 'vds';
