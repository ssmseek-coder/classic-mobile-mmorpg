-- (k263) BDW KARUS takımının doğuş noktası = GAMEMASTER karakterinin şu anki yeri (GM ile BDW haritasında (in_dungeon04) istenen yere git, 10 sn bekle, çalıştır)
set search_path to ko98;
do $$
declare g characters;
begin
  select c.* into g from characters c where c.id in (select char_id from gms) order by (lower(c.name) = 'gamemaster') desc, c.updated_at desc nulls last limit 1;
  if g.zone <> 'in_dungeon04' then raise exception 'GM BDW haritasında değil (şu an: %)', g.zone; end if;
  update zones set karus_x = g.x, karus_z = g.z where id = 'in_dungeon04';
  raise notice 'karus doğuş noktası: (%, %)', round(g.x::numeric), round(g.z::numeric);
end $$;
