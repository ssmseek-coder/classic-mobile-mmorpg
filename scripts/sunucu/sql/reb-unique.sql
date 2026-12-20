-- ASGARD — Rebirth: özgün (unique, ItemType 4) eşyanın reb karşılığı KO'da ItemType 12 bloğudur (aynı element + stat; ör. Enion Bow
--   şimşek + STR → Enion Bow(+21) şimşek 90 + STR). Önceden yalnız ItemType 11 (düz reverse) aranıyordu → yanlış element (zehir) bloğu seçiliyordu.
-- Değişen: _reb_hedef içinde 2 koşul (satır bulunamazsa hiçbir şey değişmez).
do $patch$
declare d text; e1 text; y1 text; e2 text; y2 text;
begin
  d := pg_get_functiondef('ko98._reb_hedef(ko98.items,integer)'::regprocedure);
  e1 := 'where _esya_baz(x.name) = ad and x.kind = k.kind and x.item_type = 11 and _arti(x.name) = 1';
  y1 := 'where _esya_baz(x.name) = ad and x.kind = k.kind and x.item_type = case when coalesce(k.item_type, 0) = 4 and exists (select 1 from items u where _esya_baz(u.name) = ad and u.kind = k.kind and u.item_type = 12 and not coalesce(u.silindi, false)) then 12 else 11 end and _arti(x.name) = 1';
  e2 := 'and _arti(x.name) = p_seviye and x.item_type = 11';
  y2 := 'and _arti(x.name) = p_seviye and x.item_type = b.item_type';
  if strpos(d, e1) = 0 or strpos(d, e2) = 0 then raise exception 'BULUNAMADI: _reb_hedef beklenen satirlar'; end if;
  execute replace(replace(d, e1, y1), e2, y2);
end
$patch$;
select 'Enion Bow +10 rebirth karsiligi: ' || coalesce((select (ko98._reb_hedef(i, 21)).name || ' / tip ' || (ko98._reb_hedef(i, 21)).item_type
  || ' / simsek ' || (ko98._reb_hedef(i, 21)).lightning_damage || ' / zehir ' || (ko98._reb_hedef(i, 21)).poison_damage from ko98.items i where i.num = 169101240), 'YOK');
