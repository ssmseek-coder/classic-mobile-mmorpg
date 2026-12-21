-- ASGARD — partideki sunucu botlarının vuruşu gerçek hasar verir (k202). Yalnız oyun sunucusu (service_role) çağırır.
--   Her bot vuruşu mobun canının %3-5'i kadar. Mobu öldürecek vuruş oyuncu adına sv_mob_hit ile yapılır:
--   tecrübe, Noah, sandık, görev ve parti payı normal öldürme gibi oyuncuya yazılır.
create or replace function ko98.bot_parti_vur(p_char bigint, p_mob bigint, p_mx real, p_mz real)
 returns jsonb language plpgsql security definer set search_path to 'ko98' as $function$
declare c characters; i mob_instances; m monsters; v_hp int; v_dmg int;
begin
  select * into c from characters where id = p_char;
  if c.id is null or c.dead or c.x is null then return jsonb_build_object('ok', false, 'reason', 'oyuncu'); end if;
  select * into i from mob_instances where id = p_mob for update;
  if i.id is null or i.zone is distinct from c.zone then return jsonb_build_object('ok', false, 'reason', 'yok'); end if;
  if i.dead_until is not null and now() < i.dead_until then return jsonb_build_object('ok', false, 'reason', 'ölü'); end if;
  if sqrt(power(c.x - p_mx, 2) + power(c.z - p_mz, 2)) > 35 then return jsonb_build_object('ok', false, 'reason', 'uzak'); end if;
  select * into m from monsters where sid = i.sid;
  v_hp := case when i.dead_until is not null or i.son_hasar is null or (now() - i.son_hasar > interval '60 seconds' and i.hp < m.hp) then m.hp else i.hp end;
  v_dmg := greatest(1, round(m.hp * (0.03 + random() * 0.02)))::int;
  if v_hp - v_dmg <= 0 then
    return coalesce(sv_mob_hit(p_char, p_mob, c.x, c.z, p_mx, p_mz, 0, m.hp * 1.2, 1, false, true), '{}'::jsonb) || jsonb_build_object('bot', true);
  end if;
  update mob_instances set hp = v_hp - v_dmg, dead_until = null, updated_at = now(), son_hasar = now() where id = i.id;
  return jsonb_build_object('ok', true, 'damage', v_dmg, 'mob_hp', v_hp - v_dmg, 'killed', false);
end $function$;
revoke all on function ko98.bot_parti_vur(bigint, bigint, real, real) from public, anon, authenticated;
grant execute on function ko98.bot_parti_vur(bigint, bigint, real, real) to service_role;
notify pgrst, 'reload schema';
select 'parti botları gerçek hasar veriyor';
