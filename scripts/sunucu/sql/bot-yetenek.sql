-- (k275) Ronark Land botları:
--   1) Oyuncu yetenekleri botlara işler: bot_pvp_skill canlı veritabanında yoktu (yalnız R / düz vuruş işliyordu). Kaynak: bot-cz.sql (aynen).
--   2) Botların yetenek vuruşu düz vuruştan güçlü: sunucu her vuruşa yetenek katsayısı (k: tek hedef 1,5, alan 1,3, düz 1) gönderir; en çok 2.
set search_path to ko98;
drop function if exists ko98.bot_pvp_skill(bigint, integer, text[], real, real, real, real);
-- p_alan: alan yeteneğinin (skill_use ile zaten kullanılmış) botlara da işlemesi — MP / bekleme yeniden harcanmaz; yetenek o an beklemede olmalı
create or replace function ko98.bot_pvp_skill(p_char bigint, p_skill integer, p_botlar text[], p_x real, p_z real, p_hx real, p_hz real, p_alan boolean default false)
 returns jsonb language plpgsql security definer set search_path to 'ko98' as $function$
declare c characters; b bot_registry; y yetenek; mg magic; t1 magic_type1; t2 magic_type2; t3 magic_type3; info jsonb; cd jsonb;
  now_s numeric := extract(epoch from now()); now_t timestamptz := clock_timestamp(); hazir numeric; ap numeric; mul numeric := 1; dmg int; parca int; kacar boolean; n int := 1; i int; isabet int;
  menzil real; ok_kalan int; sonuc jsonb := '[]'::jsonb; topic text; nhp int; kazanc int; ay int := to_char(now() at time zone 'Europe/Istanbul', 'YYYYMM')::int; dnm timestamp := _ardream_donem();
  npj jsonb; bid text; toplam int := 0; v_emme int := 0;
begin
  c := _own(p_char);
  if c.dead then return jsonb_build_object('ok', false, 'reason', 'You are dead.'); end if;
  if coalesce(array_length(p_botlar, 1), 0) = 0 then return jsonb_build_object('ok', false, 'reason', 'No target.'); end if;
  select * into y from yetenek where id = p_skill; select * into mg from magic where magicnum = p_skill;
  if y.id is null or mg.magicnum is null then return jsonb_build_object('ok', false, 'reason', 'Unknown skill.'); end if;
  if not _sinif_uygun(y.sinif, c.nation, c.class) then return jsonb_build_object('ok', false, 'reason', 'This skill does not belong to your class.'); end if;
  info := _skill_info(c);
  if y.sekme = 0 and c.level < y.seviye then return jsonb_build_object('ok', false, 'reason', format('Required level: %s', y.seviye)); end if;
  if y.sekme > 0 and coalesce((info->>y.sekme::text)::int, 0) < y.seviye then return jsonb_build_object('ok', false, 'reason', format('This skill requires %s points in this tab.', y.seviye)); end if;
  cd := coalesce(c.skill_cd, '{}'::jsonb);
  hazir := greatest(coalesce((cd->>p_skill::text)::numeric, 0), coalesce((cd->>'_g')::numeric, 0));
  if p_alan then
    if coalesce((cd->>p_skill::text)::numeric, 0) <= now_s then return jsonb_build_object('ok', false, 'reason', 'alan'); end if;   -- yetenek az önce kullanılmamış
  else
    if hazir > now_s then return jsonb_build_object('ok', false, 'reason', 'The skill is not ready yet.', 'hazir', hazir); end if;
    if c.mp < coalesce(y.mp, 0) then return jsonb_build_object('ok', false, 'reason', 'Not enough MP.'); end if;
    if coalesce(y.hp, 0) > 0 and c.hp <= y.hp then return jsonb_build_object('ok', false, 'reason', 'Not enough HP.'); end if;
  end if;
  if mg.type1 not in (1, 2, 3, 4, 7) then return jsonb_build_object('ok', false, 'reason', 'This skill cannot be used on players.'); end if;
  menzil := case mg.type1 when 1 then 6 when 2 then 32 else 26 end;
  if sqrt(power(p_x - p_hx, 2) + power(p_z - p_hz, 2)) > menzil then return jsonb_build_object('ok', false, 'reason', 'The target is too far away.'); end if;
  if mg.type1 = 2 and not p_alan then
    if not _yay_takili(p_char) then return jsonb_build_object('ok', false, 'reason', 'You must equip a bow to use this skill.'); end if;
    select * into t2 from magic_type2 where inum = p_skill;
    n := greatest(1, least(5, coalesce(t2.needarrow, 1)));
    if _ok_sayisi(p_char) < n then return jsonb_build_object('ok', false, 'reason', format('You have no arrows. This skill requires %s arrows.', n), 'ok_yok', true); end if;
    ok_kalan := _ok_harca(p_char, n);
  end if;
  if mg.type1 = 1 then select * into t1 from magic_type1 where inum = p_skill; end if;
  if mg.type1 = 3 then select * into t3 from magic_type3 where inum = p_skill; end if;
  if c.ability is null then perform _recalc(c.id); select * into c from characters where id = p_char; end if;
  ap := coalesce((c.ability->>'ap')::numeric, 10) * (1 + coalesce((c.ability->'pathos'->>'hasar_yuzde')::numeric, 0) / 100);
  if c.koruma_bitis > now() then update characters set koruma_bitis = null where id = c.id; end if;
  foreach bid in array p_botlar[1:8] loop
    select * into b from bot_registry where id = bid and enabled and zone in ('freezone_b', 'freezone_c') for update;
    if b.id is null or b.zone <> c.zone or b.nation = c.nation or (b.dead_until is not null and b.dead_until > now_t) then continue; end if;
    dmg := 0; kacar := false; isabet := 1;
    if mg.type1 = 1 then
      kacar := random() < 0.03;
      if not kacar then parca := floor(floor(ap * 200.0 / (greatest(coalesce(b.ac, 0), 0) + 240)) * coalesce(nullif(t1.hit, 0), 100) / 100.0);
        dmg := _ko_pvp_son(parca + 0.3 * floor(random() * (floor(parca / 10.0) + 1)), c.zone) * _ko_sinif_kat(c.nation * 100 + c.class, b.cls); end if;
    elsif mg.type1 = 2 then
      mul := coalesce(nullif(t2.adddamage, 0), 100) / 100.0; isabet := 0;
      for i in 1 .. n loop
        if random() < 0.03 then continue; end if;
        parca := floor(case when coalesce(t2.hittype, 0) = 1 then ap * mul else floor(ap * 200.0 / (greatest(coalesce(b.ac, 0), 0) + 240)) * mul end * 1.8);
        dmg := dmg + _ko_pvp_son(parca * 0.6 + floor(random() * (floor(parca / 10.0) + 1)), c.zone); isabet := isabet + 1;
      end loop;
      kacar := isabet = 0;
    elsif mg.type1 = 3 and coalesce(t3.directtype, 0) = 9 then
      dmg := greatest(1, round(coalesce(b.max_hp, 1) * t3.firstdamage / 100.0))::int; v_emme := v_emme + dmg;
    elsif mg.type1 = 3 then
      dmg := greatest(1, round(abs(coalesce(t3.firstdamage, 0) + coalesce(t3.timedamage, 0) * least(coalesce(t3.duration, 0), 10) / 4)
        * (1 + (coalesce((c.ability->>'intel')::numeric, 0) + coalesce((c.ability->>'cha')::numeric, 0)) / 250.0)
        * (1 + coalesce((c.ability->'pathos'->>'hasar_yuzde')::numeric, 0) / 100) * (0.9 + random() * 0.2)))::int;
    elsif mg.type1 = 7 then dmg := coalesce((select shdamage from magic_type7 where nindex = p_skill), 10);
    end if;
    dmg := greatest(0, coalesce(dmg, 0)); toplam := toplam + dmg;
    nhp := greatest(0, coalesce(b.hp, b.max_hp, 1) - dmg); topic := 'bolge:' || b.zone || ':k' || b.channel; npj := null;
    if nhp = 0 then
      update bot_registry set hp = 0, dead_until = now_t + interval '15 seconds', last_tick = now_t where id = b.id;
      kazanc := 32;
      if exists (select 1 from towers where zone = b.zone and kind = 'anit' and sahip_ulus = c.nation) then kazanc := round(kazanc * 1.1); end if;
      kazanc := floor(kazanc * (100 + _etkinlik_oran('np', c.server_id)) / 100.0) + _logos_ek(c.buffs, 'np_ek')::int + _premium_np_ek(c.owner) + _klan_prem(c.klan_id, 'np');
      update characters set ulus_puani = ulus_puani + kazanc, ulus_puani_ay = case when ulus_puani_donem = ay then ulus_puani_ay else 0 end + kazanc, ulus_puani_donem = ay where id = c.id;
      insert into ardream_skor(char_id, gun, donem, kills, deaths, np, son_np, zone) values (c.id, dnm::date, dnm, 1, 0, kazanc, kazanc, b.zone)
        on conflict (char_id) do update set
          kills = case when ardream_skor.donem = dnm and ardream_skor.zone = b.zone then ardream_skor.kills + 1 else 1 end,
          deaths = case when ardream_skor.donem = dnm and ardream_skor.zone = b.zone then ardream_skor.deaths else 0 end,
          np = case when ardream_skor.donem = dnm and ardream_skor.zone = b.zone then ardream_skor.np + kazanc else kazanc end,
          son_np = kazanc, gun = dnm::date, donem = dnm, zone = b.zone, updated_at = now();
      npj := jsonb_build_object('kazanc', kazanc, 'kayip', 0, 'hedef', b.id);
      perform realtime.send(jsonb_build_object('id', b.id, 'n', 'dead', 'h', 1), 'anim', topic, false);
    elsif dmg > 0 then update bot_registry set hp = nhp where id = b.id; end if;
    if dmg > 0 then perform realtime.send(jsonb_build_object('id', b.id, 'hp', nhp, 'max_hp', coalesce(b.max_hp, 1), 'dead', nhp = 0), 'hp', topic, false); end if;
    sonuc := sonuc || jsonb_build_array(jsonb_build_object('hedef', b.id, 'ad', b.name, 'damage', dmg, 'miss', kacar, 'isabet', isabet, 'hedef_hp', nhp, 'hedef_max_hp', coalesce(b.max_hp, 1), 'dead', nhp = 0, 'np', npj));
  end loop;
  if not p_alan then update characters set mp = greatest(0, mp - coalesce(y.mp, 0)), hp = greatest(1, hp - coalesce(y.hp, 0)), x = p_x, z = p_z,
    skill_cd = jsonb_set(jsonb_set(coalesce(skill_cd, '{}'::jsonb), array[p_skill::text], to_jsonb(now_s + greatest(coalesce(y.bekleme, 0), coalesce(y.dokum, 0), 5) / 10.0)), '{_g}', to_jsonb(now_s + (greatest(coalesce(y.dokum, 0) / 10.0, 0.8) * case when y.tip1 = 2 then 0.5 else 1 end))),
    last_attack_at = now() where id = c.id returning * into c; end if;
  if v_emme > 0 then update characters set hp = least(max_hp, hp + v_emme) where id = c.id returning * into c; end if;
  if toplam > 0 then perform _esya_asin(c.id, 'saldiri', toplam); end if;
  if jsonb_array_length(sonuc) = 0 then return jsonb_build_object('ok', false, 'reason', 'ölü'); end if;
  return (sonuc->0) || jsonb_build_object('ok', true, 'pvp', true, 'bot', true, 'skill', p_skill, 'tip', mg.type1, 'emme', nullif(v_emme, 0), 'oklar', n, 'sonuc', sonuc,
    'hp', c.hp, 'max_hp', c.max_hp, 'mp', c.mp, 'max_mp', c.max_mp, 'ok_kalan', ok_kalan,
    'bekleme', greatest(coalesce(y.bekleme, 0), coalesce(y.dokum, 0), 5) / 10.0, 'genel', greatest(coalesce(y.dokum, 0) / 10.0, 0.8) * case when y.tip1 = 2 then 0.5 else 1 end);
end $function$;
revoke all on function ko98.bot_pvp_skill(bigint, integer, text[], real, real, real, real, boolean) from public, anon;
grant execute on function ko98.bot_pvp_skill(bigint, integer, text[], real, real, real, real, boolean) to authenticated;

do $$
declare d text; eski text := 'ko98._ko_pvp_son((0.85 * base + 0.3 * floor(random() * (base + 1)))::numeric, b.zone)'; n int;
begin
  d := pg_get_functiondef('ko98.bot_vds_tick(jsonb)'::regprocedure);
  if position('(e->>''k'')' in d) > 0 then raise notice 'bot_vds_tick zaten yetenek katsayılı'; return; end if;
  n := (length(d) - length(replace(d, eski, ''))) / length(eski);
  if n = 0 then raise exception 'bot_vds_tick: beklenen hasar ifadesi bulunamadı'; end if;
  d := replace(d, eski, 'ko98._ko_pvp_son((0.85 * base + 0.3 * floor(random() * (base + 1)))::numeric * least(2.0, greatest(1.0, coalesce((e->>''k'')::numeric, 1))), b.zone)');
  execute d;
  raise notice 'bot_vds_tick: % hasar ifadesine yetenek katsayısı eklendi', n;
end $$;

notify pgrst, 'reload schema';
select 'bot yetenekleri hazır: bot_pvp_skill ' || (select count(*) from pg_proc where proname = 'bot_pvp_skill' and pronamespace = 'ko98'::regnamespace);
