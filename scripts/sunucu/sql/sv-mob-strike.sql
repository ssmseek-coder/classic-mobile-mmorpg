-- (k266) Mob vuruşları oyun sunucusundan (VDS) işlenir: bu fonksiyon canlı veritabanında yoktu → moblar hiç hasar vurmuyordu.
--   Kaynak: supabase/migrations/20261219103000_sv_mob_strike_service_rpc.sql (aynen). Yalnız service_role çağırır.
-- VDS mob otoritesi: mob saldırısı yalnız oyun sunucusunun service_role anahtarıyla çağrılabilir.
-- Eski mob_strike iş kurallarını korur; menzil ve mob doğrulaması burada yeniden yapılır.
CREATE OR REPLACE FUNCTION ko98.sv_mob_strike(
  p_char bigint, p_mob bigint, p_x real, p_z real, p_mx real, p_mz real
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE c ko98.characters; i ko98.mob_instances; m ko98.monsters;
  v integer; v_emilen integer := 0; v_yansit integer := 0;
  v_now numeric := extract(epoch from now()); v_menzil numeric;
BEGIN
  SELECT * INTO c FROM ko98.characters WHERE id = p_char FOR UPDATE;
  IF c.id IS NULL OR c.dead THEN RETURN jsonb_build_object('ok', false, 'reason', 'olu'); END IF;
  IF c.koruma_bitis > now() THEN RETURN jsonb_build_object('ok', false, 'reason', 'koruma'); END IF;
  IF coalesce(c.gm_olumsuz, false) AND EXISTS (SELECT 1 FROM ko98.gms WHERE char_id = c.id) THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'gm');
  END IF;
  SELECT * INTO i FROM ko98.mob_instances WHERE id = p_mob FOR UPDATE;
  IF i.id IS NULL OR (i.dead_until IS NOT NULL AND i.dead_until > now()) OR i.zone <> c.zone THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'mob');
  END IF;
  IF i.last_hit_at IS NOT NULL AND now() - i.last_hit_at < interval '1400 milliseconds' THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'bekle');
  END IF;
  IF i.sersem_bit IS NOT NULL AND i.sersem_bit > now() THEN RETURN jsonb_build_object('ok', false, 'reason', 'sersem'); END IF;
  SELECT * INTO m FROM ko98.monsters WHERE sid = i.sid;
  IF m.sid IS NULL OR p_x IS NULL OR p_z IS NULL OR p_mx IS NULL OR p_mz IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'hedef');
  END IF;
  IF c.x IS NOT NULL AND c.z IS NOT NULL AND sqrt(power(p_x - c.x, 2) + power(p_z - c.z, 2)) > 60 THEN
    p_x := c.x; p_z := c.z;
  END IF;
  v_menzil := greatest(2, least(12, coalesce(m.attack_range, 20)::numeric / 10.0)) + 1.5;
  IF sqrt(power(p_x - p_mx, 2) + power(p_z - p_mz, 2)) > v_menzil THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'menzil');
  END IF;
  v := greatest(0, round(greatest(coalesce(m.damage, 0), coalesce(m.atk, 0) / 4.0) * (0.8 + random() * 0.4)
      - coalesce((c.ability->>'ac')::numeric, 0) / 10.0))::integer;
  IF random() < 0.12 THEN v := 0; END IF;
  IF coalesce(c.gm_olumsuz, false) THEN v := 0; END IF;
  IF v > 0 AND coalesce((c.buffs->'31'->>'until')::numeric, 0) > v_now THEN
    v_emilen := least(round(v * 0.15)::integer, c.mp / 4);
    IF v_emilen > 0 THEN
      v := v - v_emilen;
      UPDATE ko98.characters SET mp = greatest(0, mp - v_emilen * 4) WHERE id = c.id RETURNING * INTO c;
    END IF;
  END IF;
  IF v > 0 AND coalesce((c.buffs->'25'->>'until')::numeric, 0) > v_now THEN
    v_yansit := least(greatest(v, 50), greatest(0, i.hp - 1));
    IF v_yansit > 0 THEN
      UPDATE ko98.mob_instances SET hp = greatest(0, hp - v_yansit), updated_at = now() WHERE id = i.id;
    END IF;
  END IF;
  UPDATE ko98.characters SET hp = greatest(0, hp - v), dead = (hp - v) <= 0 WHERE id = c.id RETURNING * INTO c;
  UPDATE ko98.mob_instances SET last_hit_at = now() WHERE id = i.id;
  IF v > 0 THEN PERFORM ko98._esya_asin(c.id, 'savunma', v); END IF;
  RETURN jsonb_build_object('ok', true, 'back', v, 'hp', c.hp, 'dead', c.dead, 'mp', c.mp,
    'emilen', v_emilen, 'yansit', v_yansit, 'mob_hp', greatest(0, i.hp - v_yansit));
END;
$function$;

REVOKE ALL ON FUNCTION ko98.sv_mob_strike(bigint, bigint, real, real, real, real) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION ko98.sv_mob_strike(bigint, bigint, real, real, real, real) TO service_role;
notify pgrst, 'reload schema';
select 'sv_mob_strike hazır: ' || count(*) from pg_proc where proname = 'sv_mob_strike' and pronamespace = 'ko98'::regnamespace;
