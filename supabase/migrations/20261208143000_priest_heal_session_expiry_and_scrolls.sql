-- ASGARD server-side Priest heal lifecycle, session continuity, and KO/PUS scroll use.
-- Idempotent schema/data patch. Apply after the base ASGARD schema and account Premium migrations.

alter table public.characters
  add column if not exists session_epoch bigint not null default 0;
alter table public.game_sessions
  add column if not exists session_generation bigint not null default 0;
alter table public.character_heal_ticks
  add column if not exists session_token text,
  add column if not exists session_generation bigint,
  add column if not exists expires_at timestamptz;

update public.character_heal_ticks
set expires_at = next_tick_at
  + make_interval(secs => greatest(1, interval_seconds) * greatest(0, ticks_remaining - 1))
where expires_at is null;

alter table public.character_heal_ticks enable row level security;
revoke all on table public.character_heal_ticks from public, anon, authenticated;
grant all on table public.character_heal_ticks to service_role;

CREATE OR REPLACE FUNCTION public._clear_character_heal_ticks_on_death()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if new.dead is true and old.dead is distinct from true then
    delete from public.character_heal_ticks
    where char_id = new.id or source_char_id = new.id;
  end if;
  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION public._skill_use_ic(p_char bigint, p_skill integer, p_mob bigint DEFAULT NULL::bigint, p_x real DEFAULT NULL::real, p_z real DEFAULT NULL::real, p_mx real DEFAULT NULL::real, p_mz real DEFAULT NULL::real)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare c characters; hc characters; y yetenek; mg magic; t1 magic_type1; t2 magic_type2; t3 magic_type3; t4 magic_type4; t8 magic_type8; zn zones;
  info jsonb; cd jsonb; now_s numeric := extract(epoch from now()); hazir numeric; r jsonb; sonuc jsonb := '[]'::jsonb;
  v_add numeric; v_mul numeric; v_dot numeric := 0; v_tik int := 0; v_carp numeric; v_anlik boolean := false; v_heal int; bkey text; mi record; n int := 0; tx real; tz real; ab jsonb;
begin
  -- (5.11) KO: Cry Echo (x782) yalnız Battle Cry (bufftype 171) etkinken
  if p_skill % 1000 = 782 and coalesce((select (ch.buffs->'171'->>'until')::numeric from characters ch where ch.id = p_char), 0) <= extract(epoch from now()) then
    return jsonb_build_object('ok', false, 'reason', 'Cry Echo can only be used while Battle Cry is active.'); end if;
  c := _own(p_char);
  perform set_config('lock_timeout', '2500', true);   -- (5.11) kilit beklemesi bağlantı havuzunu doldurmasın
  if c.dead then raise exception 'ölüsün'; end if;
  select * into y from yetenek where id = p_skill;
  select * into mg from magic where magicnum = p_skill;
  if y.id is null or mg.magicnum is null then return jsonb_build_object('ok', false, 'reason', 'Bu yetenek tanımlı değil.'); end if;
  if not _sinif_uygun(y.sinif, c.nation, c.class) then return jsonb_build_object('ok', false, 'reason', 'Bu yetenek senin sınıfına ait değil.'); end if;
  -- KO: okçu (rogue) elinde yay varken yalnız okçu yeteneklerini kullanır; suikastçı sekmesi (6) ve yakın dövüş (type1 1) yetenekleri kapalı
  if c.class in (2, 7, 8) and _yay_takili(c.id) and (y.sekme = 6 or mg.type1 = 1) and mg.type1 <> 9 and not (p_skill % 1000 = 575 and (p_skill / 1000) % 100 in (7, 8)) then   -- Blow Arrow (x575): yayla yakın vuruş (≤5 m)   -- Stealth/Hide (tip 9) silaha bakmaz
    return jsonb_build_object('ok', false, 'reason', 'Elinde yay varken suikastçı yeteneklerini kullanamazsın; yalnız okçu yeteneklerini kullanabilirsin.'); end if;
  if p_skill % 1000 = 575 and (p_skill / 1000) % 100 in (7, 8) and not _yay_takili(c.id) then
    return jsonb_build_object('ok', false, 'reason', 'Blow Arrow için elinde yay ya da arbalet olmalı.'); end if;
  if p_skill % 1000 = 575 and (p_skill / 1000) % 100 in (7, 8) and p_mx is not null and sqrt(power(p_mx - p_x, 2) + power(p_mz - p_z, 2)) > 6 then
    return jsonb_build_object('ok', false, 'reason', 'Hedef çok uzakta.'); end if;   -- Blow Arrow: en fazla 5 m (+1 tolerans)
  info := _skill_info(c);
  if y.sekme = 0 and c.level < y.seviye then return jsonb_build_object('ok', false, 'reason', format('Gereken seviye: %s', y.seviye)); end if;
  if y.sekme > 0 and coalesce((info->>y.sekme::text)::int, 0) < y.seviye then return jsonb_build_object('ok', false, 'reason', format('Bu sekmede %s puan gerekir.', y.seviye)); end if;
  cd := coalesce(c.skill_cd, '{}'::jsonb);
  -- rogue Minor Healing (x705): diğer yeteneklerin ortak gecikmesini (_g) beklemez — yetenekler arasında gecikmesiz
  hazir := case when (p_skill % 1000 = 705 and (p_skill / 1000) % 100 in (7, 8)) then coalesce((cd->>p_skill::text)::numeric, 0)
    else greatest(coalesce((cd->>p_skill::text)::numeric, 0), coalesce((cd->>'_g')::numeric, 0)) end;
  if hazir > now_s then return jsonb_build_object('ok', false, 'reason', 'Yetenek henüz hazır değil.', 'hazir', hazir); end if;
  if c.mp < coalesce(y.mp, 0) then return jsonb_build_object('ok', false, 'reason', 'Yeterli MP yok.'); end if;
  if mg.type1 = 4 and coalesce(mg.moral, 0) <> 7 and coalesce((c.buffs->'npc_saldiri'->>'until')::numeric, 0) > extract(epoch from now())
     and exists (select 1 from magic_type4 x where x.inum = p_skill and coalesce(x.attack, 100) > 100) then
    return jsonb_build_object('ok', false, 'reason', 'Ulusal Enchanter saldırı güçlendirmesi etkinken bu güçlendirme kullanılamaz.');
  end if;
  if mg.type1 = 4 and coalesce(mg.moral, 0) <> 7 and coalesce((c.buffs->'npc_savunma'->>'until')::numeric, 0) > extract(epoch from now())
     and exists (select 1 from magic_type4 x where x.inum = p_skill and (coalesce(x.ac, 0) > 0 or coalesce(x.acpct, 100) > 100)) then
    return jsonb_build_object('ok', false, 'reason', 'Ulusal Enchanter savunma güçlendirmesi etkinken bu güçlendirme kullanılamaz.');
  end if;
  if mg.type1 = 4 and coalesce(mg.moral, 0) <> 7 and coalesce((c.buffs->'npc_can'->>'until')::numeric, 0) > extract(epoch from now())
     and exists (select 1 from magic_type4 x where x.inum = p_skill and (coalesce(x.maxhp, 0) > 0 or coalesce(x.maxhppct, 100) > 100)) then
    return jsonb_build_object('ok', false, 'reason', 'Ulusal Enchanter can güçlendirmesi etkinken bu güçlendirme kullanılamaz.');
  end if;
  if coalesce(y.hp, 0) > 0 and c.hp <= y.hp and not (p_skill % 1000 = 660 and (p_skill / 1000) % 100 in (5, 6)) then return jsonb_build_object('ok', false, 'reason', 'Yeterli HP yok.'); end if;
  if c.ability is null then perform _recalc(c.id); select * into c from characters where id = p_char; end if;
  ab := c.ability;

  if mg.type1 = 1 then
    if p_mob is null then return jsonb_build_object('ok', false, 'reason', 'Hedef seçmelisin.'); end if;
    select * into t1 from magic_type1 where inum = p_skill;
    v_mul := coalesce(nullif(t1.hit, 0), 100) / 100.0; v_add := coalesce(t1.adddamage, 0);
    if mg.type2 = 3 then select * into t3 from magic_type3 where inum = p_skill;   -- büyücü asa vuruşu (Fire / Frozen / Charged blade, Fire / Ice / Light Staff): ek element hasarı
      v_add := v_add + abs(coalesce(t3.firstdamage, 0)) * (1 + (coalesce((ab->>'intel')::numeric, 0) + coalesce((ab->>'cha')::numeric, 0)) / 250.0) * _buyu_guc(c.id); end if;
    r := _mob_hit(p_char, p_mob, p_x, p_z, p_mx, p_mz, v_mul, v_add, (coalesce(t1.hitrate, 100) - 100) / 100.0, false, false);
    sonuc := sonuc || jsonb_build_array(r || jsonb_build_object('mob', p_mob));
  elsif mg.type1 = 2 then
    if p_mob is null then return jsonb_build_object('ok', false, 'reason', 'Hedef seçmelisin.'); end if;
    select * into t2 from magic_type2 where inum = p_skill;
    v_mul := coalesce(nullif(t2.adddamage, 0), 100) / 100.0;
    for n in 1 .. greatest(1, least(5, coalesce(t2.needarrow, 1))) loop
      -- KO 3'lü / 5'li atış (Multiple Shot): 1. ok hedefe; 2-5. oklar yelpaze (±15°, ±30°) — yolunda (≤ 1,6 m yanından) başka bir canlı mob
      -- varsa ona çarpıp hasar verir, yoksa seçili hedefe gider (ıska yok); her ok ayrı isabet / hasar zarı atar. Hedef ölünce kalan oklar bırakılır.
      if n > 1 and p_mx is not null then
        declare kdx numeric := sin(atan2(p_mx - p_x, p_mz - p_z) + radians((array[0, 15, -15, 30, -30])[n]));
                kdz numeric := cos(atan2(p_mx - p_x, p_mz - p_z) + radians((array[0, 15, -15, 30, -30])[n]));
                kmax numeric := least(greatest(sqrt(power(p_mx - p_x, 2) + power(p_mz - p_z, 2)) + 4, 10), 25);
                km record;
        begin
          select kq.id, kq.x, kq.z into km from mob_instances kq
            where kq.zone = c.zone and kq.id <> p_mob and (kq.dead_until is null or kq.dead_until < now())
              and ((kq.x - p_x) * kdx + (kq.z - p_z) * kdz) between 0 and kmax
              and abs((kq.x - p_x) * kdz - (kq.z - p_z) * kdx) <= 1.6
            order by ((kq.x - p_x) * kdx + (kq.z - p_z) * kdz) limit 1;
          if km.id is not null then
            r := _mob_hit(p_char, km.id, p_x, p_z, km.x, km.z, v_mul, 0, (coalesce(t2.hitrate, 100) - 100) / 100.0, false, false);
            sonuc := sonuc || jsonb_build_array(r || jsonb_build_object('mob', km.id));
            continue;
          end if;
        end;
      end if;
      r := _mob_hit(p_char, p_mob, p_x, p_z, p_mx, p_mz, v_mul, 0, (coalesce(t2.hitrate, 100) - 100) / 100.0, false, false);
      sonuc := sonuc || jsonb_build_array(r || jsonb_build_object('mob', p_mob));
      exit when not coalesce((r->>'ok')::boolean, false) and r ? 'reason';
    end loop;
  elsif mg.type1 = 3 then
    select * into t3 from magic_type3 where inum = p_skill;
    if p_skill % 1000 = 660 and (p_skill / 1000) % 100 in (5, 6) then
      declare hc characters; begin
        if p_mob is not null and p_mob <> c.id then select * into hc from characters where id = p_mob; end if;
        if hc.id is null or not _parti_ayni(c.id, hc.id) then return jsonb_build_object('ok', false, 'reason', 'Select a party member.'); end if;
        if hc.zone is distinct from c.zone or coalesce(hc.dead, false) then return jsonb_build_object('ok', false, 'reason', 'The party member cannot be healed.'); end if;
        if sqrt(power(coalesce(p_mx, hc.x) - coalesce(p_x, c.x), 2) + power(coalesce(p_mz, hc.z) - coalesce(p_z, c.z), 2)) > 34 then return jsonb_build_object('ok', false, 'reason', 'uzak'); end if;
        update characters set hp = max_hp where id = hc.id returning * into hc;
        sonuc := sonuc || jsonb_build_array(jsonb_build_object('kurban', hc.id, 'hedef_hp', hc.hp, 'hedef_max_hp', hc.max_hp));
      end;
    elsif coalesce(t3.firstdamage, 0) > 0 and coalesce(mg.moral, 0) = 2 and p_mob is not null and p_mob <> c.id then
      -- (5.11) KO dost hedefli iyileştirme (Minor Healing): seçili oyuncu (parti üyesi ya da dost); PvP bölgesinde karşı ulus / rakip olamaz
      declare hc characters; rt text; begin
        select * into hc from characters where id = p_mob;
        rt := _dost_hedef_ret(c, hc, p_x, p_z, p_mx, p_mz, mg.range);
        if rt is not null then return jsonb_build_object('ok', false, 'reason', rt); end if;
        perform 1 from characters where id in (c.id, hc.id) order by id for update;   -- (5.11) kilit sırası sabit (karşılıklı Minor kilitlenmesi yok)
        update characters set hp = least(max_hp, hp + t3.firstdamage) where id = hc.id returning * into hc;
        sonuc := sonuc || jsonb_build_array(jsonb_build_object('heal', t3.firstdamage, 'hedef_char', hc.id, 'hedef_hp', hc.hp, 'hedef_max_hp', hc.max_hp));
      end;
    elsif coalesce(mg.moral, 0) = 6 and coalesce(t3.radius, 0) > 0 and (coalesce(t3.firstdamage, 0) > 0 or (coalesce(t3.timedamage, 0) > 0 and coalesce(t3.duration, 0) > 0)) then
      -- KO group healing: caster + living members of the same party, same zone, inside DB radius.
      tx := coalesce(p_mx, p_x, c.x); tz := coalesce(p_mz, p_z, c.z);
      if sqrt(power(tx - coalesce(p_x, c.x), 2) + power(tz - coalesce(p_z, c.z), 2)) > greatest(coalesce(y.menzil, mg.range, 30), 5) + 4 then
        return jsonb_build_object('ok', false, 'reason', 'Hedef alan menzil dışında.'); end if;
      for mi in
        select ch.id from characters ch
        where ch.zone = c.zone and not coalesce(ch.dead, false)
          and (ch.id = c.id or exists (
            select 1 from parti_uye pa join parti_uye pb on pb.parti_id = pa.parti_id
            where pa.char_id = c.id and pb.char_id = ch.id
          ))
          and sqrt(power(ch.x - tx, 2) + power(ch.z - tz, 2)) <= t3.radius
          and not (ch.nation <> c.nation and (_savas_bolgesi(c.zone) or _arenada(c.zone, tx, tz)))
        order by ch.id for update
      loop
        v_heal := greatest(0, coalesce(t3.firstdamage, 0));
        update characters set hp = least(max_hp, hp + v_heal) where id = mi.id returning * into hc;
        -- KO party healing over time: sTimeDamage is the total heal spread across 2-second ticks.
        if coalesce(t3.timedamage, 0) > 0 and coalesce(t3.duration, 0) > 0 then
          insert into character_heal_ticks
            (char_id, source_char_id, skill_id, tick_amount, ticks_remaining, interval_seconds, next_tick_at, expires_at)
          values
            (mi.id, c.id, p_skill,
             greatest(1, ceil(t3.timedamage::numeric / greatest(1, ceil(t3.duration::numeric / 2)))::int),
             greatest(1, ceil(t3.duration::numeric / 2))::int,
             2, now() + interval '2 seconds', now() + make_interval(secs => t3.duration))
          on conflict (char_id, source_char_id, skill_id) do update set
            tick_amount = excluded.tick_amount,
            ticks_remaining = excluded.ticks_remaining,
            interval_seconds = excluded.interval_seconds,
            next_tick_at = excluded.next_tick_at,
            expires_at = excluded.expires_at,
            created_at = now();
        end if;
        if hc.id = c.id then
          sonuc := sonuc || jsonb_build_array(jsonb_build_object('heal', greatest(0, hc.hp - c.hp)));
          c.hp := hc.hp;
        else
          sonuc := sonuc || jsonb_build_array(jsonb_build_object('heal', greatest(0, v_heal), 'hedef_char', hc.id, 'hedef_hp', hc.hp, 'hedef_max_hp', hc.max_hp));
        end if;
      end loop;
      if jsonb_array_length(sonuc) = 0 then return jsonb_build_object('ok', false, 'reason', 'İyileştirilecek parti üyesi alan içinde değil.'); end if;
    elsif coalesce(t3.firstdamage, 0) > 0 then
      v_heal := t3.firstdamage;
      update characters set hp = least(max_hp, hp + v_heal) where id = c.id;
      sonuc := sonuc || jsonb_build_array(jsonb_build_object('heal', v_heal));
    else
      v_carp := (1 + (coalesce((ab->>'intel')::numeric, 0) + coalesce((ab->>'cha')::numeric, 0)) / 250.0)
        * (1 + coalesce((ab->'pathos'->>'hasar_yuzde')::numeric, 0) / 100) * _buyu_guc(c.id);   -- Absolute Power: büyü gücü ×1,3
      -- KO: sFirstDamage hemen; sTimeDamage süre boyunca 2 sn'de bir tık (toplamı sTimeDamage); süresizse hemen eklenir
      if coalesce(t3.timedamage, 0) < 0 and coalesce(t3.duration, 0) >= 2 then v_dot := abs(t3.timedamage) * v_carp; v_tik := greatest(1, t3.duration / 2); end if;
      v_add := (abs(coalesce(t3.firstdamage, 0)) + case when coalesce(t3.timedamage, 0) < 0 and coalesce(t3.duration, 0) < 2 then abs(t3.timedamage) else 0 end) * v_carp;
      if v_add <= 0 and v_dot > 0 then v_add := v_dot / v_tik; v_dot := v_dot - v_add; v_tik := v_tik - 1; end if;   -- yalnız süreli büyü: ilk tık hemen
      if coalesce(t3.radius, 0) > 0 then
        -- KO MORAL_AREA_ENEMY: oyuncunun seçtiği alan merkezi yetenek menzilinde olmalı
        if p_mob is null and p_mx is not null and sqrt(power(p_mx - p_x, 2) + power(p_mz - p_z, 2)) > greatest(coalesce(y.menzil, 20), 5) + 4 then
          return jsonb_build_object('ok', false, 'reason', 'Hedef alan menzil dışında.'); end if;
        tx := coalesce(p_mx, p_x); tz := coalesce(p_mz, p_z);
        for mi in select id from mob_instances where zone = c.zone and (dead_until is null or dead_until < now())
          and sqrt(power(x - tx, 2) + power(z - tz, 2)) <= t3.radius + 4 order by (id = p_mob) desc, sqrt(power(x - tx, 2) + power(z - tz, 2)) limit 8 loop
          r := _mob_hit(p_char, mi.id, p_x, p_z, p_mx, p_mz, 0, v_add, 0, false, true);
          r := _buyu_sonrasi(p_char, p_skill, mi.id, r, v_dot, v_tik);
          sonuc := sonuc || jsonb_build_array(r || jsonb_build_object('mob', mi.id));
        end loop;
      else
        if p_mob is null then return jsonb_build_object('ok', false, 'reason', 'Hedef seçmelisin.'); end if;
        r := _mob_hit(p_char, p_mob, p_x, p_z, p_mx, p_mz, 0, v_add, 0, false, true);
        r := _buyu_sonrasi(p_char, p_skill, p_mob, r, v_dot, v_tik);
        sonuc := sonuc || jsonb_build_array(r || jsonb_build_object('mob', p_mob));
        if t3.directtype in (16, 19) and coalesce((r->>'damage')::int, 0) > 0 then   -- Vampiric Fire: verilen hasarın yarısı kadar can emer
          update characters set hp = least(max_hp, hp + (r->>'damage')::int / 2) where id = c.id;
          sonuc := sonuc || jsonb_build_array(jsonb_build_object('heal', (r->>'damage')::int / 2)); end if;
      end if;
    end if;
  elsif mg.type1 = 4 and mg.moral = 7 then
    -- düşmana zayıflatma (Illusion vb.): etki hedefte görünür, kullanana uygulanmaz
    if p_mob is null then return jsonb_build_object('ok', false, 'reason', 'Hedef seçmelisin.'); end if;
    select * into t4 from magic_type4 where inum = p_skill;
    sonuc := sonuc || jsonb_build_array(jsonb_build_object('hedef_debuff', p_mob, 'sure', greatest(1, coalesce(t4.duration, 10))));
  elsif mg.type1 = 4 and coalesce(mg.moral, 0) = 2 and p_mob is not null and p_mob <> c.id then
    -- (5.11) KO dost hedefli güçlendirme (Swift…): seçili oyuncuya
    declare hc characters; rt text; begin
      select * into hc from characters where id = p_mob;
      rt := _dost_hedef_ret(c, hc, p_x, p_z, p_mx, p_mz, mg.range);
      if rt is not null then return jsonb_build_object('ok', false, 'reason', rt); end if;
      perform 1 from characters where id in (c.id, hc.id) order by id for update;
      sonuc := sonuc || jsonb_build_array(_t4_buff_ver(hc.id, p_skill) || jsonb_build_object('hedef_char', hc.id));
    end;
  elsif mg.type1 = 4 and coalesce(mg.moral, 0) = 6 then
    -- (5.11) KO parti güçlendirmesi (Strength of Wolf): kullanan + aynı bölgede 50 m içindeki canlı parti üyeleri (PvP bölgesinde karşı ulus hariç)
    sonuc := sonuc || jsonb_build_array(_t4_buff_ver(c.id, p_skill));
    declare pu record; begin
      for pu in select ch.id from parti_uye pa join parti_uye pb on pb.parti_id = pa.parti_id join characters ch on ch.id = pb.char_id
        where pa.char_id = c.id and ch.id <> c.id and ch.zone = c.zone and not coalesce(ch.dead, false)
          and sqrt(power(ch.x - coalesce(p_x, c.x), 2) + power(ch.z - coalesce(p_z, c.z), 2)) <= 50
          and not (ch.nation <> c.nation and (_savas_bolgesi(c.zone) or _arenada(c.zone, coalesce(p_x, c.x), coalesce(p_z, c.z)))) loop
        sonuc := sonuc || jsonb_build_array(_t4_buff_ver(pu.id, p_skill) || jsonb_build_object('hedef_char', pu.id));
      end loop;
    end;
  elsif mg.type1 = 4 then
    select * into t4 from magic_type4 where inum = p_skill;
    bkey := coalesce(t4.bufftype, 0)::text;
    update characters set buffs = jsonb_set(coalesce(buffs, '{}'::jsonb), array[bkey], jsonb_build_object('skill', p_skill, 'until', now_s + greatest(1, coalesce(t4.duration, 10)),
      'ac', t4.ac, 'acpct', t4.acpct, 'attack', t4.attack, 'speed', t4.speed, 'attackspeed', t4.attackspeed, 'maxhp', t4.maxhp, 'maxhppct', t4.maxhppct,
      'firer', nullif(t4.firer, 0), 'coldr', nullif(t4.coldr, 0), 'lightningr', nullif(t4.lightningr, 0), 'magicr', nullif(t4.magicr, 0), 'poisonr', nullif(t4.poisonr, 0), 'diseaser', nullif(t4.diseaser, 0)))
      where id = c.id;
    perform _recalc(c.id);
    sonuc := sonuc || jsonb_build_array(jsonb_build_object('buff', bkey, 'sure', greatest(1, coalesce(t4.duration, 10)), 'hiz', t4.speed));
  elsif mg.type1 = 8 and (select warptype from magic_type8 where inum = p_skill) = 20 then   -- Blink: baktığı yöne en fazla 20 m
    if p_mx is null or p_mz is null or sqrt(power(p_mx - p_x, 2) + power(p_mz - p_z, 2)) > 21 then return jsonb_build_object('ok', false, 'reason', 'Geçersiz ışınlanma noktası.'); end if;
    update characters set x = p_mx, z = p_mz where id = c.id;
    sonuc := sonuc || jsonb_build_array(jsonb_build_object('isinlan', true, 'x', p_mx, 'z', p_mz, 'blink', true));
  elsif mg.type1 = 8 and (select warptype from magic_type8 where inum = p_skill) = 12 then   -- (3.11) Summon Friend: seçili parti üyesi büyücünün yanına çekilir (p_mob = hedef karakter)
    if p_mob is null or p_mob = c.id then return jsonb_build_object('ok', false, 'reason', 'Select a party member to summon.'); end if;
    if not _parti_ayni(c.id, p_mob) then return jsonb_build_object('ok', false, 'reason', 'You can only summon members of your party.'); end if;
    if (select zone from characters where id = p_mob) is distinct from c.zone then return jsonb_build_object('ok', false, 'reason', 'The party member is in another zone.'); end if;
    if (select dead from characters where id = p_mob) then return jsonb_build_object('ok', false, 'reason', 'You cannot summon a dead player.'); end if;
    update characters set x = coalesce(p_x, c.x) + 1.2, z = coalesce(p_z, c.z) + 1.2 where id = p_mob;
    sonuc := sonuc || jsonb_build_array(jsonb_build_object('cagir', p_mob, 'x', coalesce(p_x, c.x) + 1.2, 'z', coalesce(p_z, c.z) + 1.2));
  elsif mg.type1 = 8 and (select warptype from magic_type8 where inum = p_skill) = 25 then   -- (4.11) Descent: parti üyesinin yanına
    declare hc characters; hx real; hz real; begin
      if p_mob is not null and p_mob <> c.id then select * into hc from characters where id = p_mob; end if;
      if hc.id is null then select ch.* into hc from characters ch join parti_uye pa on pa.char_id = ch.id join parti_uye pb on pb.parti_id = pa.parti_id and pb.char_id = c.id
        where ch.id <> c.id and ch.zone = c.zone and not coalesce(ch.dead, false)
        order by power(ch.x - coalesce(p_x, c.x), 2) + power(ch.z - coalesce(p_z, c.z), 2) limit 1; end if;
      if hc.id is null or not _parti_ayni(c.id, hc.id) then return jsonb_build_object('ok', false, 'reason', 'There is no party member to teleport to.'); end if;
      if hc.zone is distinct from c.zone then return jsonb_build_object('ok', false, 'reason', 'The party member is in another zone.'); end if;
      if coalesce(hc.dead, false) then return jsonb_build_object('ok', false, 'reason', 'You cannot teleport to a dead player.'); end if;
      hx := coalesce(p_mx, hc.x); hz := coalesce(p_mz, hc.z);
      if sqrt(power(hx - coalesce(p_x, c.x), 2) + power(hz - coalesce(p_z, c.z), 2)) > greatest(coalesce(y.menzil, 100), 30) + 4 then return jsonb_build_object('ok', false, 'reason', 'The party member is too far away.'); end if;
      update characters set x = hx + 1, z = hz + 1 where id = c.id;
      sonuc := sonuc || jsonb_build_array(jsonb_build_object('isinlan', true, 'x', hx + 1, 'z', hz + 1, 'descent', hc.id));
    end;
  elsif mg.type1 = 8 then
    select * into t8 from magic_type8 where inum = p_skill;
    select * into zn from zones where id = c.zone;
    if zn.start_x is null then return jsonb_build_object('ok', false, 'reason', 'Bu haritada ışınlanma noktası yok.'); end if;
    update characters set x = zn.start_x, z = zn.start_z where id = c.id;
    sonuc := sonuc || jsonb_build_array(jsonb_build_object('isinlan', true, 'x', zn.start_x, 'z', zn.start_z));
  elsif mg.type1 = 5 and coalesce(mg.moral, 0) = 2 and p_mob is not null and p_mob <> c.id then
    -- (7.11) Cure Curse / Cure Disease seçili oyuncuya (parti üyesi ya da dost); PvP bölgesinde karşı ulus / rakip olamaz (_dost_hedef_ret)
    declare hc characters; rt text; begin
      select * into hc from characters where id = p_mob;
      rt := _dost_hedef_ret(c, hc, p_x, p_z, p_mx, p_mz, mg.range);
      if rt is not null then return jsonb_build_object('ok', false, 'reason', rt); end if;
      update characters set buffs = coalesce((select jsonb_object_agg(key, value) from jsonb_each(coalesce(buffs, '{}'::jsonb)) where not coalesce((value->>'debuff')::boolean, false)), '{}'::jsonb) where id = hc.id;
      perform _recalc(hc.id);
      sonuc := sonuc || jsonb_build_array(jsonb_build_object('temizle', true, 'hedef_char', hc.id));
    end;
  elsif mg.type1 = 5 then       -- arındırma (MAGIC_TYPE5): zayıflatmaları kaldırır
    update characters set buffs = coalesce((select jsonb_object_agg(key, value) from jsonb_each(coalesce(buffs, '{}'::jsonb)) where not coalesce((value->>'debuff')::boolean, false)), '{}'::jsonb) where id = c.id;
    perform _recalc(c.id);
    sonuc := sonuc || jsonb_build_array(jsonb_build_object('temizle', true));
  elsif mg.type1 in (6, 9) then  -- dönüşüm (6) / görünmezlik-görme (9): süreli etki
    v_heal := greatest(1, coalesce(case when mg.type1 = 6 then (select duration from magic_type6 where inum = p_skill) else (select duration from magic_type9 where inum = p_skill) end, 30));
    -- Rogue: Cat's Eyes (x715) ile Lupine Eyes (x735) aynı anda kullanılamaz
    if mg.type1 = 9 and p_skill % 1000 in (715, 735) and exists (select 1 from characters cc, jsonb_each(coalesce(cc.buffs, '{}'::jsonb)) b
        where cc.id = c.id and (b.value->>'skill')::int % 1000 in (715, 735) and (b.value->>'skill')::int <> p_skill
          and coalesce((b.value->>'until')::numeric, 0) > now_s) then
      return jsonb_build_object('ok', false, 'reason', 'Cat''s Eyes ve Lupine Eyes aynı anda kullanılamaz.');
    end if;
    bkey := 'e' || mg.type1 || '_' || p_skill;
    update characters set buffs = jsonb_set(coalesce(buffs, '{}'::jsonb), array[bkey], jsonb_build_object('skill', p_skill, 'until', now_s + v_heal, 'ozel', mg.type1)) where id = c.id;
    sonuc := sonuc || jsonb_build_array(jsonb_build_object('buff', bkey, 'sure', v_heal, 'ozel', mg.type1, 'durum', case when mg.type1 = 9 then (select statechange from magic_type9 where inum = p_skill) end));
  elsif mg.type1 = 7 then       -- hedef değiştirme (Binding / Provoke, MAGIC_TYPE7): mob(lar) kullananı hedefler
    if p_mob is null and coalesce((select byradius from magic_type7 where nindex = p_skill), 0) = 0 then return jsonb_build_object('ok', false, 'reason', 'Hedef seçmelisin.'); end if;
    declare t7 magic_type7; mi7 record; begin
      select * into t7 from magic_type7 where nindex = p_skill;
      if coalesce(t7.byradius, 0) > 0 then   -- Provoke: kullananın çevresindeki (yetenek menzili) canlı moblar
        for mi7 in select id from mob_instances where zone = c.zone and (dead_until is null or dead_until < now())
          and sqrt(power(x - coalesce(p_x, c.x), 2) + power(z - coalesce(p_z, c.z), 2)) <= greatest(coalesce(y.menzil, 10), 10) order by (id = p_mob) desc limit 12 loop
          sonuc := sonuc || jsonb_build_array(jsonb_build_object('mob', mi7.id, 'kiskirt', true, 'sure', greatest(1, coalesce(t7.shduration, 10))));
        end loop;
        if jsonb_array_length(sonuc) = 0 then return jsonb_build_object('ok', false, 'reason', 'There are no monsters nearby.'); end if;
      else
        if not exists (select 1 from mob_instances where id = p_mob and zone = c.zone and (dead_until is null or dead_until < now())) then return jsonb_build_object('ok', false, 'reason', 'Hedef ölü.'); end if;
        if p_mx is not null and sqrt(power(p_mx - coalesce(p_x, c.x), 2) + power(p_mz - coalesce(p_z, c.z), 2)) > greatest(coalesce(y.menzil, 30), 5) + 4 then return jsonb_build_object('ok', false, 'reason', 'Hedef çok uzakta.'); end if;
        sonuc := sonuc || jsonb_build_array(jsonb_build_object('mob', p_mob, 'kiskirt', true, 'sure', greatest(1, coalesce(t7.shduration, 10))));
      end if;
    end;
  else
    return jsonb_build_object('ok', false, 'reason', 'Bu yetenek türü henüz etkin değil.');
  end if;

  if jsonb_array_length(sonuc) > 0 and not exists (select 1 from jsonb_array_elements(sonuc) e where coalesce((e->>'ok')::boolean, true)) then
    return jsonb_build_object('ok', false, 'reason', case sonuc->0->>'reason' when 'uzak' then 'Hedef çok uzakta.' when 'ölü' then 'Hedef ölü.' when 'yok' then 'Hedef bulunamadı.' else coalesce(sonuc->0->>'reason', 'Başarısız.') end);
  end if;
  update characters set mp = greatest(0, mp - coalesce(y.mp, 0)), hp = greatest(1, hp - coalesce(y.hp, 0)),
    -- KO: yeteneğin kendi bekleme süresi (sReCastTime, en az döküm süresi) + tüm yetenekler için ortak gecikme (döküm süresi, en az 0,8 sn)
    skill_cd = jsonb_set(jsonb_set(coalesce(skill_cd, '{}'::jsonb), array[p_skill::text], to_jsonb(now_s + case when (p_skill % 1000 = 705 and (p_skill / 1000) % 100 in (7, 8)) then 0.068 else greatest(coalesce(y.bekleme, 0), coalesce(y.dokum, 0) * case when y.tip1 = 3 and (p_skill / 1000) % 100 in (3, 9, 10) then 0.5 else 1 end, 5) / 10.0 end)), '{_g}', to_jsonb(now_s + case when (p_skill % 1000 = 705 and (p_skill / 1000) % 100 in (7, 8)) then greatest(0.068, coalesce((cd->>'_g')::numeric, 0) - now_s) else (greatest(coalesce(y.dokum, 0) / 10.0, 0.8) * case when y.tip1 = 2 then 0.5 when y.tip1 = 3 and (p_skill / 1000) % 100 in (3, 9, 10) then 0.5 else 1 end) end)),
    last_attack_at = now()
    where id = c.id returning * into c;
  if mg.type1 = 3 and coalesce((c.buffs->'23'->>'until')::numeric, 0) > now_s then   -- Instantly Magic: bir sonraki büyü bekleme süresi olmadan
    update characters set skill_cd = jsonb_set(coalesce(skill_cd, '{}'::jsonb), array[p_skill::text], to_jsonb(now_s)), buffs = buffs - '23' where id = c.id returning * into c; v_anlik := true;
  end if;
  r := jsonb_build_object('ok', true, 'skill', p_skill, 'tip', mg.type1, 'sonuc', sonuc, 'hp', c.hp, 'max_hp', c.max_hp, 'mp', c.mp, 'max_mp', c.max_mp,
    'bekleme', case when (p_skill % 1000 = 705 and (p_skill / 1000) % 100 in (7, 8)) then 0.068 else greatest(coalesce(y.bekleme, 0), coalesce(y.dokum, 0) * case when y.tip1 = 3 and (p_skill / 1000) % 100 in (3, 9, 10) then 0.5 else 1 end, 5) / 10.0 end, 'genel', case when (p_skill % 1000 = 705 and (p_skill / 1000) % 100 in (7, 8)) then 0.068 else (greatest(coalesce(y.dokum, 0) / 10.0, 0.8) * case when y.tip1 = 2 then 0.5 when y.tip1 = 3 and (p_skill / 1000) % 100 in (3, 9, 10) then 0.5 when y.tip1 = 1 and (p_skill / 1000) % 100 in (7, 8) then 0.7 else 1 end) end, 'ability', c.ability);
  if v_anlik then r := r || jsonb_build_object('bekleme', 0, 'anlik', true); end if;
  return r;
end $function$;

CREATE OR REPLACE FUNCTION public._stamp_heal_tick_session()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  select gs.token, gs.session_generation
    into new.session_token, new.session_generation
  from public.game_sessions gs
  join public.characters ch on ch.id = new.char_id and ch.owner = gs.user_id
  where gs.char_id = new.char_id
    and gs.seen_at > now() - interval '20 seconds'
  order by gs.seen_at desc
  limit 1;
  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION public.esya_kullan(p_char bigint, p_slot integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare c characters; v inventory; it items; e esya_buyu; h jsonb; b jsonb; grp text; now_s numeric := extract(epoch from clock_timestamp()); cd numeric; miktar int; v_yuzde int; bkey text; t4 magic_type4;
begin
  c := _own(p_char);
  if c.dead then return jsonb_build_object('ok', false, 'reason', 'Ölüyken eşya kullanılamaz.'); end if;
  select * into v from inventory where char_id = c.id and slot = p_slot for update;
  if v.char_id is null then return jsonb_build_object('ok', false, 'reason', 'Eşya yok.'); end if;
  select * into it from items where num = v.item_num;
  -- KO dönüşüm parşömenleri (Patrick, Menissiah, Cougar, Hera, Elmoradian/Karus Man-Woman, Magpie, Crisis, Ibex): 10 kullanımlık;
  -- Transformation Scroll ile aynı kurallar (Moradon / Luferson Castle / El Morad Castle), doğrudan o modele dönüştürür
  declare dp donusum_parsomen; bit numeric; kalan int;
  begin
    select * into dp from donusum_parsomen where esya = it.num;
    if dp.esya is not null then
      if c.zone not in ('moradon', 'karus2004', 'elmo2004', 'eslantzone') and not exists (select 1 from gms gg where gg.char_id = c.id) then
        return jsonb_build_object('ok', false, 'reason', 'Bu bölgede dönüşüm kullanılamıyor.'); end if;
      if dp.ulus > 0 and c.nation <> dp.ulus then return jsonb_build_object('ok', false, 'reason', format('%s yalnız %s ulusu tarafından kullanılabilir.', it.name, case dp.ulus when 1 then 'Karus' else 'El Morad' end)); end if;
      -- dönüşüm sürerken başka dönüşüm parşömeni basılamaz (önce mevcut dönüşüm kaldırılmalı)
      if c.donusum is not null and coalesce((c.donusum->>'bit')::numeric, 0) > extract(epoch from now()) then
        return jsonb_build_object('ok', false, 'reason', 'Zaten dönüşmüş durumdasın. Yeni dönüşüm için önce mevcut dönüşümü kaldır.'); end if;
      cd := coalesce((c.skill_cd->>'esya:donusum')::numeric, 0);
      if cd > now_s then return jsonb_build_object('ok', false, 'reason', format('%s sn sonra tekrar kullanabilirsin.', ceil(cd - now_s)), 'hazir', cd); end if;
      bit := now_s + dp.sure;
      update characters set donusum = jsonb_build_object('id', dp.magic, 'ad', dp.ad, 'pid', dp.pid, 'b', dp.boyut, 'bit', bit, 'esya', it.num, 'sc', true),
        skill_cd = jsonb_set(coalesce(skill_cd, '{}'::jsonb), array['esya:donusum'], to_jsonb(now_s + 5)) where id = c.id;
      if coalesce(it.countable, 0) > 0 then
        if v.count > 1 then update inventory set count = count - 1 where char_id = c.id and slot = p_slot; kalan := v.count - 1;
        else delete from inventory where char_id = c.id and slot = p_slot; kalan := 0; end if;
      elsif coalesce(v.durability, 1) > 1 then update inventory set durability = durability - 1 where char_id = c.id and slot = p_slot; kalan := v.durability - 1;
      else delete from inventory where char_id = c.id and slot = p_slot; kalan := 0; end if;
      return jsonb_build_object('ok', true, 'ad', it.name, 'num', it.num, 'kalan', kalan, 'hak', case when coalesce(it.countable, 0) > 0 then null else kalan end, 'grup', 'esya:donusum', 'bekleme', 5, 'hp', c.hp, 'mp', c.mp, 'max_hp', c.max_hp, 'max_mp', c.max_mp, 'fx', 701,
        'donusum', jsonb_build_object('id', dp.magic, 'ad', dp.ad, 'pid', dp.pid, 'b', dp.boyut, 'bit', bit, 'esya', it.num, 'sc', true, 'sure', dp.sure));
    end if;
  end;
  select * into e from esya_buyu where inum = it.effect1;
  -- KO (deadsoft MAGIC_TYPE4): stat parşömenleri (Spell / Scroll of Lion's Strength, Power of Lion, Advanced Lion…) — BuffType 7
  select * into t4 from magic_type4 where inum = it.effect1 and bufftype = 7 and coalesce(str, 0) + coalesce(sta, 0) + coalesce(dex, 0) + coalesce(intel, 0) + coalesce(cha, 0) > 0;
  if e.inum is null and t4.inum is null then return jsonb_build_object('ok', false, 'reason', 'Bu eşya kullanılamaz.'); end if;
  h := e.veri->'h'; b := e.veri->'b'; v_yuzde := coalesce((e.veri->>'hp_pct')::int, 0);
  if t4.inum is not null then
    b := jsonb_build_object('bt', 7, 'sure', greatest(1, t4.duration), 'str', t4.str, 'sta', t4.sta, 'dex', t4.dex, 'intel', t4.intel, 'cha', t4.cha,
      'firer', nullif(t4.firer, 0), 'coldr', nullif(t4.coldr, 0), 'lightningr', nullif(t4.lightningr, 0), 'magicr', nullif(t4.magicr, 0), 'diseaser', nullif(t4.diseaser, 0), 'poisonr', nullif(t4.poisonr, 0));
  end if;
  -- KO: HP iksirleri ve MP iksirleri ayrı bekler (ReCastTime/10 sn, en az 2 sn); diğerleri kendi grubunda
  grp := 'esya:' || case when h is not null and (h->>0) = '1' then 'hp' when h is not null and (h->>0) = '2' then 'mp' else coalesce(e.inum, it.effect1)::text end;
  if b is not null and coalesce((b->>'atk')::int, 100) > 100 and coalesce((c.buffs->'npc_saldiri'->>'until')::numeric, 0) > now_s then
    return jsonb_build_object('ok', false, 'reason', 'Ulusal Enchanter saldırı güçlendirmesi etkinken saldırı parşömeni kullanılamaz.');
  end if;
  if b is not null and (coalesce((b->>'ac')::int, 0) > 0 or coalesce((b->>'acp')::int, 100) > 100) and coalesce((c.buffs->'npc_savunma'->>'until')::numeric, 0) > now_s then
    return jsonb_build_object('ok', false, 'reason', 'Ulusal Enchanter savunma güçlendirmesi etkinken savunma parşömeni kullanılamaz.');
  end if;
  if b is not null and coalesce((b->>'mhp')::int, 0) > 0 and coalesce((c.buffs->'npc_can'->>'until')::numeric, 0) > now_s then
    return jsonb_build_object('ok', false, 'reason', 'Ulusal Enchanter can güçlendirmesi etkinken HP parşömeni kullanılamaz.');
  end if;
  -- KO: Spirit of Logos EXP güçlendirmesi (Blessing of Logos) sürerken başka EXP parşömeni / eşyası kullanılamaz
  if b is not null and (coalesce((b->>'exp')::int, 0) > 0 or b->>'bt' = '33') and _logos_ek(c.buffs, 'exp_yuzde') > 0 then
    return jsonb_build_object('ok', false, 'reason', 'You cannot use other EXP items while the Blessing of Logos (EXP) is active.');
  end if;
  -- güçlendirme parşömeni (Scroll of Armor / Attack / HP Up, Spell of Lion's Strength…) etkisi sürerken yeniden kullanılamaz
  if b is not null and coalesce((c.buffs->coalesce(b->>'bt', '0')->>'until')::numeric, 0) > now_s then
    return jsonb_build_object('ok', false, 'reason', format('%s etkisi zaten aktif.', it.name));
  end if;
  cd := coalesce((c.skill_cd->>grp)::numeric, 0);
  if cd > now_s then return jsonb_build_object('ok', false, 'reason', format('%s sn sonra tekrar kullanabilirsin.', ceil(cd - now_s)), 'hazir', cd); end if;
  update characters set skill_cd = jsonb_set(coalesce(skill_cd, '{}'::jsonb), array[grp], to_jsonb(now_s + greatest(2, coalesce(e.bekleme, 20) / 10.0))) where id = c.id;
  if h is not null then
    miktar := (h->>1)::int + coalesce((h->>2)::int, 0); if (h->>0) = '1' and v_yuzde > 0 then miktar := miktar + floor(c.max_hp::numeric * least(100, v_yuzde) / 100)::int; end if;
    if (h->>0) = '1' then update characters set hp = least(max_hp, hp + miktar) where id = c.id returning * into c;
    else update characters set mp = least(max_mp, mp + miktar) where id = c.id returning * into c; end if;
  end if;
  if b is not null then
    bkey := coalesce(b->>'bt', '0');
    update characters set buffs = jsonb_set(coalesce(buffs, '{}'::jsonb), array[bkey], jsonb_build_object('skill', null, 'esya', it.num, 'ad', it.name, 'until', now_s + greatest(1, coalesce((b->>'sure')::int, 60)),
      'ac', (b->>'ac')::int, 'acpct', (b->>'acp')::int, 'attack', (b->>'atk')::int, 'speed', (b->>'hiz')::int, 'attackspeed', (b->>'shiz')::int, 'maxhp', (b->>'mhp')::int, 'maxmp', (b->>'mmp')::int, 'stat', (b->>'stat')::int,
      'str', (b->>'str')::int, 'sta', (b->>'sta')::int, 'dex', (b->>'dex')::int, 'intel', (b->>'intel')::int, 'cha', (b->>'cha')::int,
      'firer', (b->>'firer')::int, 'coldr', (b->>'coldr')::int, 'lightningr', (b->>'lightningr')::int, 'magicr', (b->>'magicr')::int, 'diseaser', (b->>'diseaser')::int, 'poisonr', (b->>'poisonr')::int))
      where id = c.id;
    perform _recalc(c.id);
    select * into c from characters where id = c.id;
  end if;
  if it.kind = 255 and coalesce(it.countable, 0) = 0 and coalesce(it.duration, 1) > 1 and coalesce(v.durability, 0) > 1 then
    update inventory set durability = durability - 1 where char_id = c.id and slot = p_slot; v.count := 2; v.durability := v.durability - 1;
  elsif v.count > 1 then update inventory set count = count - 1 where char_id = c.id and slot = p_slot; else delete from inventory where char_id = c.id and slot = p_slot; end if;
  return jsonb_build_object('ok', true, 'ad', it.name, 'num', it.num, 'hp', c.hp, 'mp', c.mp, 'max_hp', c.max_hp, 'max_mp', c.max_mp, 'fx', e.fx, 'kalan', greatest(0, v.count - 1),
    'bekleme', greatest(2, coalesce(e.bekleme, 20) / 10.0), 'grup', grp, 'heal', case when h is not null then (h->>0)::int end, 'miktar', miktar,
    'buff', bkey, 'hak', v.durability, 'sure', (b->>'sure')::int, 'hiz', (b->>'hiz')::int);
end $function$;

CREATE OR REPLACE FUNCTION public.regen(p_char bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  c public.characters;
  secs numeric;
  v_due integer;
  v_heal integer;
  v_interval integer;
  v_session_token text;
  v_session_generation bigint;
  v_expiry timestamptz;
  h record;
begin
  select * into c
  from public.characters
  where id = p_char and owner = auth.uid()
  for update;

  if not found then return jsonb_build_object('ok', false); end if;
  if c.dead then
    delete from public.character_heal_ticks where char_id = c.id;
    return jsonb_build_object('ok', false);
  end if;

  select gs.token, gs.session_generation
    into v_session_token, v_session_generation
  from public.game_sessions gs
  where gs.user_id = c.owner
    and gs.char_id = c.id
    and gs.seen_at > now() - interval '20 seconds'
  order by gs.seen_at desc
  limit 1;

  for h in
    select *
    from public.character_heal_ticks
    where char_id = c.id and (next_tick_at <= now() or expires_at <= now())
    order by next_tick_at, source_char_id, skill_id
    for update
  loop
    v_interval := greatest(1, h.interval_seconds);
    v_expiry := coalesce(h.expires_at, h.next_tick_at + make_interval(secs => v_interval * greatest(0, h.ticks_remaining - 1)));
    if h.next_tick_at > v_expiry then
      delete from public.character_heal_ticks where char_id = h.char_id and source_char_id = h.source_char_id and skill_id = h.skill_id;
      continue;
    end if;
    if v_session_token is null then continue; end if;

    if h.session_token is distinct from v_session_token
       or h.session_generation is distinct from v_session_generation then
      v_due := least(
        h.ticks_remaining,
        greatest(0, floor(extract(epoch from (least(now(), v_expiry) - h.next_tick_at)) / v_interval)::int + 1)
      );

      if v_expiry <= now() then
        delete from public.character_heal_ticks
        where char_id = h.char_id and source_char_id = h.source_char_id and skill_id = h.skill_id;
      else
        update public.character_heal_ticks
        set ticks_remaining = greatest(0, ticks_remaining - v_due),
            next_tick_at = next_tick_at + make_interval(secs => v_interval * v_due),
            session_token = v_session_token,
            session_generation = v_session_generation
        where char_id = h.char_id and source_char_id = h.source_char_id and skill_id = h.skill_id;

        delete from public.character_heal_ticks
        where char_id = h.char_id and source_char_id = h.source_char_id
          and skill_id = h.skill_id and ticks_remaining <= 0;
      end if;
      continue;
    end if;

    v_due := least(
      h.ticks_remaining,
      greatest(1, floor(extract(epoch from (least(now(), v_expiry) - h.next_tick_at)) / v_interval)::int + 1)
    );
    v_heal := h.tick_amount * v_due;
    c.hp := least(c.max_hp, c.hp + v_heal);

    if v_due >= h.ticks_remaining or h.next_tick_at + make_interval(secs => v_interval * v_due) > v_expiry then
      delete from public.character_heal_ticks
      where char_id = h.char_id and source_char_id = h.source_char_id and skill_id = h.skill_id;
    else
      update public.character_heal_ticks
      set ticks_remaining = ticks_remaining - v_due,
          next_tick_at = next_tick_at + make_interval(secs => v_interval * v_due)
      where char_id = h.char_id and source_char_id = h.source_char_id and skill_id = h.skill_id;
    end if;
  end loop;

  secs := least(60, extract(epoch from now() - coalesce(c.regen_at, now() - interval '5 seconds')));
  if c.last_attack_at is not null and now() - c.last_attack_at < interval '4 seconds' then
    secs := secs * 0.2;
  end if;
  c.hp := least(c.max_hp, c.hp + ceil(c.max_hp * 0.01 * secs / 3.0));
  c.mp := least(c.max_mp, c.mp + ceil(c.max_mp * 0.015 * secs / 3.0));

  update public.characters set hp = c.hp, mp = c.mp, regen_at = now() where id = c.id;
  return jsonb_build_object('ok', true, 'hp', c.hp, 'mp', c.mp);
end;
$function$;

CREATE OR REPLACE FUNCTION public.session_claim(p_char bigint, p_token text, p_kanal smallint DEFAULT 1, p_zorla boolean DEFAULT false)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  s public.game_sessions;
  uid uuid := auth.uid();
  v_epoch bigint;
begin
  perform _kusan_denetle(p_char);
  if uid is null then raise exception 'oturum yok'; end if;
  if not exists (select 1 from characters c where c.id = p_char and c.owner = uid) then raise exception 'karakter bulunamadı'; end if;
  if length(p_token) < 16 then raise exception 'geçersiz oturum'; end if;
  if exists (select 1 from profiles p where p.id = uid and p.silindi) then raise exception 'Bu hesap silinmiş.'; end if;
  perform 1 from hesap_ceza z where z.owner = uid and z.tur = 'ban' and z.aktif and (z.bitis is null or z.bitis > now());
  if found then
    raise exception '%', (select format('Hesabın yasaklandı. Neden: %s%s', coalesce(nullif(z.neden, ''), 'belirtilmedi'),
      case when z.bitis is null then ' (kalıcı)' else ' (bitiş: ' || to_char(z.bitis at time zone 'Europe/Istanbul', 'DD.MM.YYYY HH24:MI') || ')' end)
      from hesap_ceza z where z.owner = uid and z.tur = 'ban' and z.aktif and (z.bitis is null or z.bitis > now())
      order by z.bitis desc nulls first limit 1);
  end if;
  if bakim_durum() and not exists (select 1 from gms g where g.char_id = p_char) then
    raise exception 'Sunucu şu anda bakımda. Lütfen daha sonra tekrar deneyin.';
  end if;

  select * into s from game_sessions where user_id = uid for update;
  if not p_zorla and s.user_id is not null and s.token <> p_token and s.seen_at > now() - interval '40 seconds' then
    raise exception 'Bu hesap şu anda başka bir yerde oyunda. Önce oradan çıkış yapın.';
  end if;

  update characters
  set session_epoch = coalesce(session_epoch, 0) + 1
  where id = p_char and owner = uid
  returning session_epoch into v_epoch;

  insert into game_sessions(user_id, char_id, token, seen_at, kanal, session_generation)
  values (uid, p_char, p_token, now(), greatest(1, coalesce(p_kanal, 1)), v_epoch)
  on conflict (user_id) do update
    set char_id = excluded.char_id,
        token = excluded.token,
        seen_at = now(),
        kanal = excluded.kanal,
        atildi = null,
        koruma_verildi = false,
        session_generation = excluded.session_generation;

  update characters set dinlenme_sure = 0,
    genie_kalan = case when genie_kalan > genie_dinlenme then genie_kalan else 0 end,
    genie_dinlenme = 0
  where id = p_char and (s.user_id is null or s.char_id <> p_char or s.seen_at < now() - interval '5 minutes');

  return json_build_object('ok', true);
end
$function$;

CREATE OR REPLACE FUNCTION public.session_ping(p_token text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  s public.game_sessions;
  v_epoch bigint;
begin
  select * into s from game_sessions where user_id = auth.uid() for update;
  if s.user_id is null or s.token <> p_token or s.atildi is not null then
    return false;
  end if;

  if s.seen_at < now() - interval '20 seconds' then
    update characters
    set session_epoch = coalesce(session_epoch, 0) + 1
    where id = s.char_id and owner = s.user_id
    returning session_epoch into v_epoch;

    update game_sessions
    set seen_at = now(), session_generation = coalesce(v_epoch, session_generation + 1)
    where user_id = s.user_id;
  else
    update game_sessions set seen_at = now() where user_id = s.user_id;
  end if;
  return true;
end
$function$;

CREATE OR REPLACE FUNCTION public.session_ping2(p_token text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  s game_sessions;
  v_epoch bigint;
begin
  select * into s from game_sessions where user_id = auth.uid() for update;
  if s.user_id is null then
    return jsonb_build_object('ok', false, 'sebep', 'yok', 'mesaj', 'Sunucu bağlantısı koptu. İnternet bağlantını kontrol et.');
  end if;
  if s.token <> p_token then
    return jsonb_build_object('ok', false, 'sebep', 'baska', 'mesaj', 'Hesabına başka bir yerden giriş yapıldı. Karakterin oyundan atıldı.');
  end if;
  if s.atildi is not null then
    delete from game_sessions where user_id = s.user_id;
    return jsonb_build_object('ok', false, 'mesaj', s.atildi);
  end if;

  if s.seen_at < now() - interval '20 seconds' then
    update characters
    set session_epoch = coalesce(session_epoch, 0) + 1
    where id = s.char_id and owner = s.user_id
    returning session_epoch into v_epoch;

    update game_sessions
    set seen_at = now(), session_generation = coalesce(v_epoch, session_generation + 1)
    where user_id = s.user_id;
  else
    update game_sessions set seen_at = now() where user_id = s.user_id;
  end if;

  update characters set son_giris = now()
  where id = s.char_id and (son_giris is null or son_giris < now() - interval '1 minute');

  return jsonb_build_object('ok', true, 'resumed', v_epoch is not null);
end
$function$;

-- Trigger helpers are server-only; the triggers execute with their owner privileges.
revoke all on function public._stamp_heal_tick_session() from public, anon, authenticated, service_role;
revoke all on function public._clear_character_heal_ticks_on_death() from public, anon, authenticated, service_role;

drop trigger if exists trg_stamp_heal_tick_session on public.character_heal_ticks;
create trigger trg_stamp_heal_tick_session
before insert or update on public.character_heal_ticks
for each row execute function public._stamp_heal_tick_session();

drop trigger if exists trg_clear_character_heal_ticks_on_death on public.characters;
create trigger trg_clear_character_heal_ticks_on_death
after update of dead on public.characters
for each row
when (new.dead is true and old.dead is distinct from true)
execute function public._clear_character_heal_ticks_on_death();

grant execute on function public.session_claim(bigint,text,smallint,boolean) to authenticated, service_role;
grant execute on function public.session_ping(text) to authenticated, service_role;
grant execute on function public.session_ping2(text) to authenticated, service_role;
grant execute on function public.regen(bigint) to authenticated, service_role;
grant execute on function public.esya_kullan(bigint,integer) to authenticated, service_role;

-- PUS scrolls: HP, armor, and attack effects are applied server-side.
insert into public.esya_buyu(inum,ad,tip1,fx,bekleme,veri) values
  (500030,'Scroll of Armor 300',4,13037,16,'{"b":{"ac":300,"bt":2,"sure":1800}}'::jsonb),
  (500033,'Scroll of 1500HP Up',4,602,16,'{"b":{"bt":21,"mhp":1500,"sure":1800}}'::jsonb),
  (500054,'HP Scroll 60%',3,602,20,'{"h":[1,0,0,0],"hp_pct":60}'::jsonb),
  (500056,'Scroll of Armor 400',4,13037,16,'{"b":{"ac":400,"bt":2,"sure":1800}}'::jsonb),
  (510526,'Speed-Up Potion',4,702,16,'{"b":{"bt":6,"hiz":150,"sure":1800}}'::jsonb),
  (510527,'Scroll of Armor 350',4,13037,16,'{"b":{"ac":350,"bt":2,"sure":1800}}'::jsonb),
  (510528,'Scroll of 2000HP Up',4,602,16,'{"b":{"bt":21,"mhp":2000,"sure":1800}}'::jsonb),
  (510529,'Scroll of Attack',4,13033,16,'{"b":{"bt":4,"atk":110,"sure":1800}}'::jsonb)
on conflict (inum) do update set
  ad=excluded.ad,tip1=excluded.tip1,fx=excluded.fx,bekleme=excluded.bekleme,veri=excluded.veri;

update public.pus_esya set item_num=900131000 where ad='Speed-Up Potion';
update public.pus_esya set item_num=900132000 where ad='Scroll of Armor 350';
update public.pus_esya set item_num=900133000 where ad='Scroll of 2000HP Up';
update public.pus_esya set item_num=900134000 where ad='Scroll of Attack';

update public.pus_esya_standart set item_num=900131000 where ad='Speed-Up Potion';
update public.pus_esya_standart set item_num=900132000 where ad='Scroll of Armor 350';
update public.pus_esya_standart set item_num=900133000 where ad='Scroll of 2000HP Up';
update public.pus_esya_standart set item_num=900134000 where ad='Scroll of Attack';

-- Normalize the DISC name across the item and PUS catalog.
update public.items set name='DISC Premium' where num in (399281000,399281685);
update public.pus_esya set ad='DISC Premium' where item_num in (399281000,399281685);
update public.pus_esya_standart set ad='DISC Premium' where item_num in (399281000,399281685);

-- PUS Wing of Dragon coupon uses the existing nation-specific 30-day exchange choices.
insert into public.sertifika(kupon,ad,gun,npc,hedefler,hedefler2)
select 900775000,ad,gun,npc,hedefler,hedefler2
from public.sertifika
where kupon=810164000
  and not exists (select 1 from public.sertifika where kupon=900775000);
