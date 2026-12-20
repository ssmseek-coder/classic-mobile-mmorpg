-- ASGARD — KO: parşömen (Scroll of Armor / Attack / HP Up, Speed-Up Potion, stat parşömeni…) etkisi sürerken
--   AYNI TÜR güçlendirme yeteneği (priest AC / HP buffları, Swift, saldırı buffları…) o karaktere uygulanamaz.
--   Tür eşleşmesi etkiye göre: savunma (ac / acpct), can (maxhp / maxhppct), saldırı (attack), hız (speed), saldırı hızı, stat; ya da aynı bufftype.
-- Eklenen: 1 yardımcı fonksiyon. Değişen: _skill_use_ic ve _t4_buff_ver içine 1'er kontrol satırı (satır bulunamazsa hiçbir şey değişmez).
create or replace function ko98._parsomen_cakisma(p_char bigint, p_skill integer)
returns text language plpgsql stable security definer set search_path to 'ko98' as $$
declare t4 magic_type4; b record; now_s numeric := extract(epoch from now());
begin
  select * into t4 from magic_type4 where inum = p_skill;
  if t4.inum is null then return null; end if;
  for b in select e.key, e.value v from characters c, jsonb_each(coalesce(c.buffs, '{}'::jsonb)) e
           where c.id = p_char and e.value->>'esya' is not null and coalesce((e.value->>'until')::numeric, 0) > now_s loop
    if b.key = coalesce(t4.bufftype, 0)::text
       or ((coalesce(t4.ac, 0) > 0 or coalesce(t4.acpct, 100) > 100) and (coalesce((b.v->>'ac')::int, 0) > 0 or coalesce((b.v->>'acpct')::numeric, 100) > 100))
       or ((coalesce(t4.maxhp, 0) > 0 or coalesce(t4.maxhppct, 100) > 100) and (coalesce((b.v->>'maxhp')::int, 0) > 0 or coalesce((b.v->>'maxhppct')::numeric, 100) > 100))
       or (coalesce(t4.attack, 100) > 100 and coalesce((b.v->>'attack')::numeric, 100) > 100)
       or (coalesce(t4.speed, 100) > 100 and coalesce((b.v->>'speed')::numeric, 100) > 100)
       or (coalesce(t4.attackspeed, 100) > 100 and coalesce((b.v->>'attackspeed')::numeric, 100) > 100)
       or (coalesce(t4.str, 0) + coalesce(t4.sta, 0) + coalesce(t4.dex, 0) + coalesce(t4.intel, 0) + coalesce(t4.cha, 0) > 0
           and coalesce((b.v->>'str')::int, 0) + coalesce((b.v->>'sta')::int, 0) + coalesce((b.v->>'dex')::int, 0) + coalesce((b.v->>'intel')::int, 0) + coalesce((b.v->>'cha')::int, 0) + coalesce((b.v->>'stat')::int, 0) > 0) then
      return coalesce(b.v->>'ad', 'Parşömen');
    end if;
  end loop;
  return null;
end $$;
revoke all on function ko98._parsomen_cakisma(bigint, integer) from public, anon, authenticated;

do $patch$
declare d text; eski text; yeni text;
begin
  -- kendine güçlendirme (genel tip 4 dalı)
  d := pg_get_functiondef('ko98._skill_use_ic(bigint,integer,bigint,real,real,real,real)'::regprocedure);
  eski := E'    bkey := coalesce(t4.bufftype, 0)::text;\n    update characters set buffs = jsonb_set(coalesce(buffs, ''{}''::jsonb), array[bkey], jsonb_build_object(''skill'', p_skill,';
  yeni := E'    bkey := coalesce(t4.bufftype, 0)::text;\n    if _parsomen_cakisma(c.id, p_skill) is not null then return jsonb_build_object(''ok'', false, ''reason'', format(''%s etkisi sürerken bu yetenek kullanılamaz.'', _parsomen_cakisma(c.id, p_skill))); end if;   -- KO: parşömenle aynı tür buff\n    update characters set buffs = jsonb_set(coalesce(buffs, ''{}''::jsonb), array[bkey], jsonb_build_object(''skill'', p_skill,';
  if strpos(d, eski) = 0 then raise exception 'BULUNAMADI (_skill_use_ic genel güçlendirme dalı)'; end if;
  execute replace(d, eski, yeni);

  -- başkasına / partiye güçlendirme (_t4_buff_ver): hedefte aynı tür parşömen varsa o hedefe uygulanmaz
  d := pg_get_functiondef('ko98._t4_buff_ver(bigint,integer)'::regprocedure);
  eski := 'bkey := coalesce(t4.bufftype, 0)::text; s := greatest(1, coalesce(t4.duration, 10));';
  yeni := eski || E'\n  if _parsomen_cakisma(p_hedef, p_skill) is not null then return jsonb_build_object(''ok'', false, ''reason'', format(''Hedefte %s etkisi var; bu güçlendirme uygulanamaz.'', _parsomen_cakisma(p_hedef, p_skill))); end if;   -- KO: parşömenle aynı tür buff';
  if strpos(d, eski) = 0 then raise exception 'BULUNAMADI (_t4_buff_ver)'; end if;
  execute replace(d, eski, yeni);
end
$patch$;
