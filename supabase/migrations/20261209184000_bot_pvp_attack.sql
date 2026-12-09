-- Oyuncu → sunucu botu saldırısı. NP / sıralama / görev (_pvp_oldurme) ÇAĞRILMAZ; bot ölünce 15 sn sonra başlangıç noktasında yeniden doğar.
create or replace function public.bot_pvp_attack(p_char bigint, p_bot text, p_x real, p_z real, p_hx real, p_hz real)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare c characters; b bot_registry; ap numeric; dmg int; kacar boolean; now_t timestamptz := clock_timestamp(); topic text; nhp int;
begin
  c := _own(p_char);
  select * into b from bot_registry where id = p_bot and enabled and zone = 'freezone_b' for update;
  if b.id is null then return jsonb_build_object('ok', false, 'reason', 'No target.'); end if;
  if c.dead then return jsonb_build_object('ok', false, 'reason', 'You are dead.'); end if;
  if b.dead_until is not null and b.dead_until > now_t then return jsonb_build_object('ok', false, 'reason', 'ölü'); end if;
  if c.zone <> b.zone or c.nation = b.nation then return jsonb_build_object('ok', false, 'reason', 'You cannot attack players of your own nation.'); end if;
  if sqrt(power(p_x - p_hx, 2) + power(p_z - p_hz, 2)) > (6 + 26 * _yay_takili(p_char)::int) then return jsonb_build_object('ok', false, 'reason', 'uzak'); end if;
  if _yay_takili(p_char) then
    if _ok_sayisi(p_char) < 1 then return jsonb_build_object('ok', false, 'reason', 'You have no arrows.', 'ok_yok', true); end if;
    perform _ok_harca(p_char, 1);
  end if;
  if c.last_attack_at is not null and now_t - c.last_attack_at < interval '550 milliseconds' then return jsonb_build_object('ok', false, 'reason', 'hizli'); end if;
  if c.koruma_bitis > now() then update characters set koruma_bitis = null where id = c.id; end if;
  update characters set last_attack_at = now_t, x = p_x, z = p_z where id = c.id;
  ap := coalesce((c.ability->>'ap')::numeric, 10) * (1 + coalesce((c.ability->'pathos'->>'hasar_yuzde')::numeric, 0) / 100);
  kacar := random() < 0.03 * 0.1;
  dmg := case when kacar then 0 else greatest(1, round(_ko_pvp_son(0.85 * floor(ap * 200.0 / (coalesce(b.ac, 0) + 240)) + 0.3 * floor(random() * (floor(ap * 200.0 / (coalesce(b.ac, 0) + 240)) + 1)), c.zone) * _ko_sinif_kat(c.nation * 100 + c.class, b.cls)))::int end;
  nhp := greatest(0, coalesce(b.hp, b.max_hp, 1) - dmg); topic := 'bolge:' || b.zone || ':k' || b.channel;
  if nhp = 0 then
    update bot_registry set hp = 0, dead_until = now_t + interval '15 seconds', last_tick = now_t where id = b.id;
    perform realtime.send(jsonb_build_object('id', b.id, 'n', 'dead', 'h', 1), 'anim', topic, false);
  else update bot_registry set hp = nhp where id = b.id; end if;
  perform realtime.send(jsonb_build_object('id', b.id, 'hp', nhp, 'max_hp', coalesce(b.max_hp, 1), 'dead', nhp = 0), 'hp', topic, false);
  if dmg > 0 then perform _esya_asin(c.id, 'saldiri', dmg); end if;
  return jsonb_build_object('ok', true, 'damage', dmg, 'miss', kacar, 'hp', nhp, 'max_hp', coalesce(b.max_hp, 1), 'dead', nhp = 0, 'hedef', b.id, 'ad', b.name);
end $$;
revoke all on function public.bot_pvp_attack(bigint, text, real, real, real, real) from public, anon;
grant execute on function public.bot_pvp_attack(bigint, text, real, real, real, real) to authenticated;

-- bot_tick: yeniden doğarken ölüm animasyonu sıfırlanır + can yayını; botlar saniyede %2 can yeniler
do $$ declare f text := pg_get_functiondef('public.bot_tick'::regproc);
begin
  f := replace(f, E'      update bot_registry set dead_until = null, hp = max_hp,',
    E'      perform realtime.send(jsonb_build_object(''id'', b.id, ''n'', ''stopx'', ''h'', 0), ''anim'', topic, false);\n      perform realtime.send(jsonb_build_object(''id'', b.id, ''hp'', b.max_hp, ''max_hp'', b.max_hp), ''hp'', topic, false);\n      update bot_registry set dead_until = null, hp = max_hp,');
  f := replace(f, E'  for b in select * from bot_registry where enabled and zone',
    E'  update bot_registry set hp = least(max_hp, hp + greatest(1, round(max_hp * 0.02))::int) where enabled and zone = ''freezone_b'' and dead_until is null and hp < max_hp;\n  for b in select * from bot_registry where enabled and zone');
  execute f;
end $$;
