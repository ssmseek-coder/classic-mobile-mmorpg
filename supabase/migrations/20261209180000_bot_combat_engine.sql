-- ASGARD bot muharebe motoru (Ronark Land / freezone_b): farm + PK botları.
-- Botlar Auth kullanıcısı ya da characters satırı DEĞİLDİR. NP / sıralama (_pvp_oldurme) asla çağrılmaz.
-- Kill-switch: bot_registry.enabled=false ya da cron.unschedule('asgard-bot-combat').

alter table public.bot_registry drop constraint if exists bot_registry_zone_check;
alter table public.bot_registry add constraint bot_registry_zone_check check (zone in ('moradon', 'freezone_b'));
alter table public.bot_registry
  add column if not exists hp integer, add column if not exists max_hp integer,
  add column if not exists ap integer, add column if not exists ac integer,
  add column if not exists dead_until timestamptz;

-- sınıfa göre gerçek oyuncu referansına yakın değerler (+7 Chitin zırh, sınıf silahı)
create or replace function public._bot_profil(p_cls int, out ap int, out ac int, out hp int)
language sql immutable set search_path to '' as $$
  select case when p_cls in (1,5,6) then 2700 when p_cls in (2,7,8) then 2300 when p_cls in (3,9,10) then 1800
              when p_cls in (4,11,12) then 900 else 2400 end,
         case when p_cls in (1,5,6) then 729 when p_cls in (2,7,8) then 520 when p_cls in (3,9,10) then 480
              when p_cls in (4,11,12) then 560 else 650 end,
         case when p_cls in (1,5,6) then 8290 when p_cls in (2,7,8) then 5600 when p_cls in (3,9,10) then 5400
              when p_cls in (4,11,12) then 6000 else 7000 end $$;

create or replace function public.bot_tick() returns int
language plpgsql security definer set search_path to 'public' as $$
declare
  b record; t record; st jsonb; topic text; now_e double precision := extract(epoch from clock_timestamp());
  bx real; bz real; tx real; tz real; d real; dt real; stp real; yaw real; vx real := 0; vz real := 0; n int := 0;
  moving boolean; meta_due boolean; first_meta boolean; cur_hp int; dmg int; base numeric; miss boolean; a real; r real;
  clip text; mhp int;
begin
  for b in select * from bot_registry where enabled and zone = 'freezone_b' and role in ('farm', 'pk') order by id for update skip locked loop
    st := coalesce(b.state, '{}'::jsonb); topic := 'bolge:' || b.zone || ':k' || b.channel;
    dt := least(3, greatest(0.3, extract(epoch from (clock_timestamp() - coalesce(b.last_tick, clock_timestamp() - interval '1 second')))))::real;
    bx := coalesce((st->>'x')::real, b.origin_x); bz := coalesce((st->>'z')::real, b.origin_z);
    -- ölü bot: yeniden doğma bekler
    if b.dead_until is not null then
      if clock_timestamp() < b.dead_until then continue; end if;
      update bot_registry set dead_until = null, hp = max_hp, state = st - 'announced' || jsonb_build_object('x', origin_x, 'z', origin_z), last_tick = now() where id = b.id;
      continue;
    end if;
    if b.max_hp is null then
      update bot_registry set (ap, ac, max_hp) = (select p.ap, p.ac, p.hp from public._bot_profil(b.cls) p), hp = (select p.hp from public._bot_profil(b.cls) p) where id = b.id;
      select * into b from bot_registry where id = b.id;
    end if;
    tx := null; clip := 'breath'; moving := false;
    if b.role = 'farm' then
      select mi.id as mid, coalesce(mi.x, s.x) as mx, coalesce(mi.z, s.z) as mz, s.id as sid, s.x as sx, s.z as sz, s.radius as sr, s.regen_sec,
             m.hp as mhp, m.ac as mac, mi.hp as chp, mi.dead_until, mi.son_hasar
        into t
        from mob_instances mi join spawners s on s.id = mi.spawner_id join monsters m on m.sid = mi.sid
       where mi.zone = b.zone and s.enabled and not coalesce(s.egg, false) and coalesce(m.boss, 0) = 0 and m.name not ilike 'chaos stone'
         and (mi.dead_until is null or mi.dead_until < now())
         and power(coalesce(mi.x, s.x) - bx, 2) + power(coalesce(mi.z, s.z) - bz, 2) < 80 * 80
       order by power(coalesce(mi.x, s.x) - bx, 2) + power(coalesce(mi.z, s.z) - bz, 2) limit 1;
      if t.mid is not null then
        tx := t.mx; tz := t.mz;
        d := sqrt(power(tx - bx, 2) + power(tz - bz, 2));
        if d > 2.4 then stp := least(d - 2.0, 6.5 * dt); bx := bx + (tx - bx) / d * stp; bz := bz + (tz - bz) / d * stp; moving := true; clip := 'run';
        elsif now_e - coalesce((st->>'atk')::double precision, 0) >= 1.1 then
          cur_hp := case when t.dead_until is not null or ((t.son_hasar is null or now() - t.son_hasar > interval '60 seconds') and t.chp < t.mhp) then t.mhp else t.chp end;
          dmg := greatest(1, round(b.ap * 200.0 / (greatest(t.mac, 0) + 240) * (0.85 + random() * 0.3)))::int;
          cur_hp := greatest(0, cur_hp - dmg); st := st || jsonb_build_object('atk', now_e); clip := 'attack';
          if cur_hp = 0 then
            a := random() * 2 * pi(); r := sqrt(random()) * t.sr;
            update mob_instances set hp = 0, dead_until = now() + make_interval(secs => t.regen_sec), x = t.sx + cos(a) * r, z = t.sz + sin(a) * r, updated_at = now(), son_hasar = now() where id = t.mid;
          else update mob_instances set hp = cur_hp, dead_until = null, updated_at = now(), son_hasar = now() where id = t.mid; end if;
        end if;
      end if;
    else  -- PK: en yakın canlı düşman ulus oyuncusu (çevrimiçi: son 45 sn içinde konum kaydı)
      select c.id as cid, c.x as cx, c.z as cz, c.hp as chp, c.max_hp as cmax, c.class as ccls, c.ability as cab into t
        from characters c
       where c.zone = b.zone and not c.dead and c.nation <> b.nation and c.updated_at > now() - interval '45 seconds'
         and not coalesce(c.gm_olumsuz, false) and (c.koruma_bitis is null or c.koruma_bitis < now())
         and power(c.x - bx, 2) + power(c.z - bz, 2) < 90 * 90
       order by power(c.x - bx, 2) + power(c.z - bz, 2) limit 1;
      if t.cid is not null then
        tx := t.cx; tz := t.cz; d := sqrt(power(tx - bx, 2) + power(tz - bz, 2));
        if d > 2.6 then stp := least(d - 2.2, 6.5 * dt); bx := bx + (tx - bx) / d * stp; bz := bz + (tz - bz) / d * stp; moving := true; clip := 'run';
        elsif now_e - coalesce((st->>'atk')::double precision, 0) >= 1.1 then
          st := st || jsonb_build_object('atk', now_e); clip := 'attack';
          miss := random() < least(0.35, greatest(0.03, coalesce((t.cab->>'eva')::numeric, 0) / 500.0 * 0.12)) * 0.1;
          base := floor(b.ap * 200.0 / (coalesce((t.cab->>'ac')::numeric, 0) + 240));
          dmg := case when miss then 0 else greatest(1, round(public._ko_pvp_son(0.85 * base + 0.3 * floor(random() * (base + 1)), b.zone) * public._ko_sinif_kat(b.nation * 100 + b.cls, t.ccls)))::int end;
          if dmg > 0 then
            perform set_config('ko.olum_pvp', '1', true);   -- PvP ölüm EXP kaybı türü; NP / sıralama (_pvp_oldurme) ÇAĞRILMAZ
            update characters set hp = greatest(0, hp - dmg), dead = (hp - dmg) <= 0 where id = t.cid returning hp into cur_hp;
          else select hp into cur_hp from characters where id = t.cid; end if;
          perform realtime.send(jsonb_build_object('from', b.id, 'hedef', t.cid::text, 'damage', dmg, 'miss', miss, 'hp', cur_hp, 'max_hp', t.cmax,
            'dead', cur_hp <= 0, 'ad', b.name, 'an', b.nation, 'npk', 0), 'pvp', topic, false);
        end if;
      end if;
    end if;
    -- hedef yoksa: çevrede gezin (spawn çevresi)
    if tx is null then
      tx := coalesce((st->>'wx')::real, b.origin_x); tz := coalesce((st->>'wz')::real, b.origin_z);
      d := sqrt(power(tx - bx, 2) + power(tz - bz, 2));
      if d < 1.5 then
        a := random() * 2 * pi(); r := sqrt(random()) * b.radius;
        st := st || jsonb_build_object('wx', b.origin_x + cos(a) * r, 'wz', b.origin_z + sin(a) * r);
      else stp := least(d, 2.6 * dt); bx := bx + (tx - bx) / d * stp; bz := bz + (tz - bz) / d * stp; moving := true; clip := 'walk'; end if;
    end if;
    if moving then yaw := atan2(tx - bx, tz - bz)::real; vx := sin(yaw) * (case when clip = 'run' then 6.5 else 2.6 end); vz := cos(yaw) * (case when clip = 'run' then 6.5 else 2.6 end);
    else yaw := coalesce((st->>'yaw')::real, 0); if tx is not null and (tx <> bx or tz <> bz) then yaw := atan2(tx - bx, tz - bz)::real; end if; end if;
    first_meta := not coalesce((st->>'announced')::boolean, false);
    meta_due := first_meta or now_e - coalesce((st->>'meta_at')::double precision, 0) >= 8;
    if meta_due then
      perform realtime.send(jsonb_build_object('id', b.id, 'm', jsonb_build_object('name', b.name, 'nation', b.nation, 'race', b.race, 'face', b.face, 'hair', b.hair,
        'sr', b.sr, 'cls', b.cls, 'level', b.level, 'gear', b.gear, 'bot', 1), 'ilk', case when first_meta then 1 else 0 end), 'meta', topic, false);
      st := st || jsonb_build_object('meta_at', now_e, 'announced', true);
    end if;
    perform realtime.send(jsonb_build_object('id', b.id, 's', (now_e * 1000)::bigint, 'x', round(bx::numeric, 2), 'y', b.origin_y, 'z', round(bz::numeric, 2), 'yaw', round(yaw::numeric, 3),
      'vx', round(vx::numeric, 2), 'vz', round(vz::numeric, 2), 'c', case when clip = 'attack' then 'breath' else clip end), 'pos', topic, false);
    if clip = 'attack' then perform realtime.send(jsonb_build_object('id', b.id, 'n', 'attack', 'h', 0), 'anim', topic, false); end if;
    update bot_registry set state = st || jsonb_build_object('x', bx, 'z', bz, 'yaw', yaw), last_tick = now() where id = b.id;
    n := n + 1;
  end loop;
  return n;
end $$;

revoke all on function public.bot_tick() from public, anon, authenticated;
grant execute on function public.bot_tick() to service_role;
