-- (k221) Hedef çubuğundaki DROP listesi: grup droplarını (monster_drops.item_num < 0 → item_grup) da açar.
--   item_grup tablosu istemciye kapalı olduğu için yalnız grup düşüren moblarda "No drops" çıkıyordu.
create or replace function ko98.mob_drop_liste(p_sid int) returns jsonb language sql stable security definer set search_path to 'ko98' as $$
  with d as (select item_num, chance from monster_drops where sid = p_sid and chance > 0),
  t as (
    select item_num as n, chance as c, 0 as s from d where item_num > 0
    union all
    select g.item_num, d.chance, 1 from d join lateral (select item_num from item_grup where grp = -d.item_num order by item_num limit 40) g on true where d.item_num < 0
  ),
  u as (select n, max(c) c, min(s) s from t where n > 0 group by n)
  select jsonb_build_object('items', coalesce((select jsonb_agg(n order by s, c desc, n) from (select * from u order by s, c desc, n limit 80) x), '[]'::jsonb),
                            'noah', coalesce((select money > 0 from monsters where sid = p_sid), false));
$$;
revoke all on function ko98.mob_drop_liste(int) from public;
grant execute on function ko98.mob_drop_liste(int) to anon, authenticated;

-- tanı: GM karakterinin son sandıkları (kutu düşmüyor bildirimi için)
select 'GM: ' || c.name || ' zone=' || coalesce(c.zone, '-') || ' gm_damage=' || coalesce(c.gm_damage::text, '-')
  || ' son 3 saatte sandık=' || (select count(*) from ko98.loot_boxes b where b.owner = c.id and b.created_at > now() - interval '3 hours')
  || ' (tüm oyuncular=' || (select count(*) from ko98.loot_boxes b where b.created_at > now() - interval '3 hours') || ')' || ' son hile kaydı=' || coalesce((select max(h.zaman)::text || ' ' || max(h.tur) from ko98.hile_log h where h.char_id = c.id and h.zaman > now() - interval '3 hours'), '-')
from ko98.characters c where c.id in (select char_id from ko98.gms);
