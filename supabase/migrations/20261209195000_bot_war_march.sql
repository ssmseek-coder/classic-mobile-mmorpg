-- Ronark Land botları: ulusun kapısından (town) doğar → ortadaki vadiye (bowl) yürür → orada gezinir/savaşır.
-- Oyuncu ya da karşı ulus botu öldürürse bot 15-20 sn sonra yine kendi kapısında doğup aynı bölgeye yürür.
-- Oyuncu bot öldürünce normal PvP gibi ulus puanı (+32, anıt/etkinlik bonuslarıyla) ve Ardream skoru kazanır. Bot ölümü/öldürmesi oyuncunun NP'sini düşürmez.
alter table public.bot_registry add column if not exists spawn_x real, add column if not exists spawn_z real;
update public.bot_registry set
  spawn_x = (case nation when 1 then 1380 else 622 end) + (hashtext(id) % 15),
  spawn_z = (case nation when 1 then 1090 else 898 end) + (hashtext(id || 'z') % 15),
  origin_x = 1001, origin_z = 994, radius = 60,
  state = state - 'wx' - 'wz' - 'pause' - 'atk' || jsonb_build_object('x', (case nation when 1 then 1380 else 622 end) + (hashtext(id) % 15), 'z', (case nation when 1 then 1090 else 898 end) + (hashtext(id || 'z') % 15))
where zone = 'freezone_b';

do $$ declare f text := pg_get_functiondef('public.bot_tick'::regproc); g text;
begin
  g := replace(f, E'  clip text;\nbegin', E'  clip text; t2 record; nhp2 int;\nbegin');
  if g = f then raise exception 'declare'; end if; f := g;
  g := replace(f, E'state = st - ''announced'' || jsonb_build_object(''x'', origin_x, ''z'', origin_z)',
    E'state = st - ''announced'' - ''wx'' - ''wz'' - ''pause'' || jsonb_build_object(''x'', coalesce(spawn_x, origin_x), ''z'', coalesce(spawn_z, origin_z))');
  if g = f then raise exception 'respawn'; end if; f := g;
  g := replace(f, E'else stp := least(d, 2.6 * dt); bx := bx + (tx - bx) / d * stp; bz := bz + (tz - bz) / d * stp; moving := true; clip := ''walk''; end if;',
    E'else stp := least(d, (case when d > 25 then 6.5 else 2.6 end) * dt); bx := bx + (tx - bx) / d * stp; bz := bz + (tz - bz) / d * stp; moving := true; clip := case when d > 25 then ''run'' else ''walk'' end; end if;');
  if g = f then raise exception 'wander'; end if; f := g;
  g := replace(f, E'    end if;\n    if tx is null then\n      tx := coalesce((st->>''wx'')::real, b.origin_x);',
    E'    end if;
    if b.role = ''pk'' and tx is null then   -- oyuncu yoksa karşı ulusun botunu avla
      select r2.id as tid, coalesce((r2.state->>''x'')::real, r2.origin_x) as rx, coalesce((r2.state->>''z'')::real, r2.origin_z) as rz, r2.hp as rhp, r2.max_hp as rmax, r2.ac as rac
        into t2 from bot_registry r2
       where r2.enabled and r2.zone = b.zone and r2.nation <> b.nation and r2.dead_until is null and r2.max_hp is not null
         and power(coalesce((r2.state->>''x'')::real, r2.origin_x) - bx, 2) + power(coalesce((r2.state->>''z'')::real, r2.origin_z) - bz, 2) < 90 * 90
       order by power(coalesce((r2.state->>''x'')::real, r2.origin_x) - bx, 2) + power(coalesce((r2.state->>''z'')::real, r2.origin_z) - bz, 2) limit 1;
      if t2.tid is not null then
        tx := t2.rx; tz := t2.rz; d := sqrt(power(tx - bx, 2) + power(tz - bz, 2));
        if d > 2.6 then stp := least(d - 2.2, 6.5 * dt); bx := bx + (tx - bx) / d * stp; bz := bz + (tz - bz) / d * stp; moving := true; clip := ''run'';
        elsif now_e - coalesce((st->>''atk'')::double precision, 0) >= 1.1 then
          st := st || jsonb_build_object(''atk'', now_e); clip := ''attack'';
          base := floor(b.ap * 200.0 / (coalesce(t2.rac, 0) + 240));
          dmg := greatest(1, round(public._ko_pvp_son(0.85 * base + 0.3 * floor(random() * (base + 1)), b.zone)))::int;
          nhp2 := greatest(0, coalesce(t2.rhp, t2.rmax) - dmg);
          if nhp2 = 0 then
            update bot_registry set hp = 0, dead_until = clock_timestamp() + interval ''20 seconds'' where id = t2.tid;
            perform realtime.send(jsonb_build_object(''id'', t2.tid, ''n'', ''dead'', ''h'', 1), ''anim'', topic, false);
          else update bot_registry set hp = nhp2 where id = t2.tid; end if;
          perform realtime.send(jsonb_build_object(''id'', t2.tid, ''hp'', nhp2, ''max_hp'', t2.rmax, ''dead'', nhp2 = 0), ''hp'', topic, false);
        end if;
      end if;
    end if;
    if tx is null then
      tx := coalesce((st->>''wx'')::real, b.origin_x);');
  if g = f then raise exception 'botavi'; end if;
  execute g;
end $$;

-- oyuncu bot öldürünce ulus puanı + Ardream skoru (normal PvP kuralları; bot oyuncunun NP'sini düşürmez)
do $$ declare f text := pg_get_functiondef('public.bot_pvp_attack'::regproc); g text;
begin
  g := replace(f, E'nhp int;\nbegin', E'nhp int; kazanc int := 0; ay int := to_char(now() at time zone ''Europe/Istanbul'', ''YYYYMM'')::int; dnm timestamp := _ardream_donem(); npj jsonb := null;\nbegin');
  if g = f then raise exception 'np decl'; end if; f := g;
  g := replace(f, E'    update bot_registry set hp = 0, dead_until = now_t + interval ''15 seconds'', last_tick = now_t where id = b.id;',
    E'    update bot_registry set hp = 0, dead_until = now_t + interval ''15 seconds'', last_tick = now_t where id = b.id;
    kazanc := 32;
    if exists (select 1 from towers where zone = b.zone and kind = ''anit'' and sahip_ulus = c.nation) then kazanc := round(kazanc * 1.1); end if;
    if exists (select 1 from inventory v2 join items i2 on i2.num = v2.item_num where v2.char_id = c.id and v2.slot = 48 and i2.org_num = 700047000 and (v2.bitis is null or v2.bitis > now())) then kazanc := kazanc + 3; end if;
    kazanc := floor(kazanc * (100 + _etkinlik_oran(''np'', c.server_id)) / 100.0) + _logos_ek(c.buffs, ''np_ek'')::int + _premium_np_ek(c.owner);
    update characters set ulus_puani = ulus_puani + kazanc, ulus_puani_ay = case when ulus_puani_donem = ay then ulus_puani_ay else 0 end + kazanc, ulus_puani_donem = ay where id = c.id;
    insert into ardream_skor(char_id, gun, donem, kills, deaths, np, son_np, zone) values (c.id, dnm::date, dnm, 1, 0, kazanc, kazanc, b.zone)
      on conflict (char_id) do update set
        kills = case when ardream_skor.donem = dnm and ardream_skor.zone = b.zone then ardream_skor.kills + 1 else 1 end,
        deaths = case when ardream_skor.donem = dnm and ardream_skor.zone = b.zone then ardream_skor.deaths else 0 end,
        np = case when ardream_skor.donem = dnm and ardream_skor.zone = b.zone then ardream_skor.np + kazanc else kazanc end,
        son_np = kazanc, gun = dnm::date, donem = dnm, zone = b.zone, updated_at = now();
    npj := jsonb_build_object(''kazanc'', kazanc, ''kayip'', 0, ''hedef'', b.id);');
  if g = f then raise exception 'np kill'; end if; f := g;
  g := replace(f, E'''hedef'', b.id, ''ad'', b.name);', E'''hedef'', b.id, ''ad'', b.name, ''np'', npj);');
  if g = f then raise exception 'np ret'; end if;
  execute g;
end $$;
