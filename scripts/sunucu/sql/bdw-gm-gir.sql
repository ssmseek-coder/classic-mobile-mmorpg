-- (k263) GAMEMASTER karakterini BDW haritasının (in_dungeon04) ortasına koyar (doğuş noktalarını seçmek için). Önce oyundan çık, çalıştır, sonra gir.
set search_path to ko98;
update characters c set zone = 'in_dungeon04', x = coalesce(z.start_x, 128), z = coalesce(z.start_z, 128)
from zones z where z.id = 'in_dungeon04' and c.id = (select c2.id from characters c2 where c2.id in (select char_id from gms) order by (lower(c2.name) = 'gamemaster') desc, c2.updated_at desc nulls last limit 1)
returning c.name || ' → BDW haritası (' || round(c.x::numeric) || ', ' || round(c.z::numeric) || ')';
