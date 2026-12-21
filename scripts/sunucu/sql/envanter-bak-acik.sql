-- ASGARD — oyuncu envanterine bakma herkese açık (k195).
--   Equipment Confirmation Item YOKSA: yalnız kuşanılan eşyalar (0-13) ve kostüm / pelerin yuvaları görünür, çanta ve Noah gizli.
--   Equipment Confirmation Item VARSA: eskisi gibi tüm envanter ve Noah.
create or replace function ko98.oyuncu_envanter(p_char bigint, p_hedef bigint)
 returns jsonb language plpgsql security definer set search_path to 'ko98' as $function$
declare c characters; h characters; tam boolean;
begin
  c := _own(p_char);
  tam := exists (select 1 from inventory i where i.char_id = c.id and i.item_num in (811141000, 811142000) and i.slot between 14 and 90);
  select * into h from characters where id = p_hedef and silindi is null;
  if h.id is null or h.server_id is distinct from c.server_id then return jsonb_build_object('ok', false, 'reason', 'The player could not be found.'); end if;
  return jsonb_build_object('ok', true, 'tam', tam, 'id', h.id, 'name', h.name, 'level', h.level, 'class', h.class, 'nation', h.nation, 'race', h.race,
    'face', h.face, 'hair', h.hair, 'sac_renk', to_jsonb(h) -> 'sac_renk', 'gold', case when tam then h.gold end,
    'esyalar', coalesce((select jsonb_agg(jsonb_build_object('slot', i.slot, 'item_num', i.item_num, 'count', i.count, 'durability', i.durability, 'sure_sn', i.sure_sn, 'bitis', i.bitis, 'items', to_jsonb(it)) order by i.slot)
      from inventory i join items it on it.num = i.item_num
     where i.char_id = h.id and i.slot >= 0 and (tam or i.slot between 0 and 13 or i.slot in (42, 43, 47, 48, 49, 50, 51, 52, 53, 78, 91, 92))), '[]'::jsonb));
end $function$;
notify pgrst, 'reload schema';
select 'envanter bakma açık';
