-- ASGARD — sitede oyuncu adına tıklayınca ekipmanı görme (k197). Herkese açık, yalnız okuma.
--   Yalnız kuşanılan eşyalar (0-13) ve kostüm / pelerin / kanat yuvaları; çanta, Magic Bag, Noah ve konum gizli.
create or replace function ko98.web_oyuncu_ekipman(p_ad text)
 returns jsonb language plpgsql stable security definer set search_path to 'ko98' as $function$
declare c characters;
begin
  select * into c from characters where lower(name) = lower(trim(p_ad)) and silindi is null order by id limit 1;
  if c.id is null then raise exception 'karakter bulunamadı'; end if;
  return jsonb_build_object('karakter', jsonb_build_object('id', c.id, 'ad', c.name, 'ulus', c.nation, 'sinif', c.class, 'irk', c.race, 'seviye', c.level,
      'oyunda', exists (select 1 from game_sessions s where s.char_id = c.id and s.seen_at > now() - interval '40 seconds')),
    'esyalar', coalesce((select jsonb_agg(jsonb_build_object('slot', v.slot, 'item_num', v.item_num, 'count', v.count, 'durability', v.durability, 'items', to_jsonb(i)) order by v.slot)
      from inventory v join items i on i.num = v.item_num
     where v.char_id = c.id and (v.slot between 0 and 13 or v.slot in (42, 43, 47, 48, 49, 50, 51, 78, 91, 92))), '[]'::jsonb),
    'zaman', now());
end $function$;
revoke all on function ko98.web_oyuncu_ekipman(text) from public;
grant execute on function ko98.web_oyuncu_ekipman(text) to anon, authenticated;
notify pgrst, 'reload schema';
select 'site ekipman görünümü hazır';
