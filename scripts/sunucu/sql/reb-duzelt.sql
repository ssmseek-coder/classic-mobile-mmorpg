-- ASGARD — Rebirth (Reverse Scroll) hedef seçimi, tüm eşyalar için KO tablosuna göre:
--   * Unique (ItemType 4) → aynı etkili ItemType 12 (unique reverse) bloğu; yoksa aynı etkili ItemType 11 bloğu.
--   * Diğerleri → aynı etkili ItemType 11 bloğu.
--   * Etki (element / stat / direnç / AC) BİREBİR aynı değilse rebirth YOK ("Bu eşyanın reb sürümü yok") — yanlış elemente dönüşme biter.
--   İstemci eşya tablosunda simülasyon: 2.682 eşya doğru karşılığa gider, 0 yanlış; kalanların tabloda karşılığı yok.
-- Ayrıca ors_yukselt: yükseltme / rebirth sonrası dayanıklılık yeni eşyanın azamisine eşitlenir (önceden eski değer kalıp %103 gibi görünüyordu).
create or replace function ko98._reb_hedef(k ko98.items, p_seviye integer)
returns ko98.items language plpgsql stable security definer set search_path to 'ko98' as $function$
declare oz text := _reb_ozellik(k); ad text := _esya_baz(k.name); b items; y items; tip int;
begin
  foreach tip in array case when coalesce(k.item_type, 0) = 4 then array[12, 11] else array[11] end loop
    select x.* into b from items x
     where _esya_baz(x.name) = ad and x.kind = k.kind and x.item_type = tip and _arti(x.name) = 1 and x.num < 900000000
       and not coalesce(x.custom, false) and not coalesce(x.silindi, false) and _reb_ozellik(x) = oz
     order by x.num limit 1;
    exit when b.num is not null;
  end loop;
  if b.num is null then return null; end if;
  select x.* into y from items x where x.num = b.num - 1 + p_seviye and _esya_baz(x.name) = ad and _arti(x.name) = p_seviye
     and x.item_type = b.item_type and not coalesce(x.silindi, false);
  return y;
end $function$;

do $patch$
declare d text; e text := 'update inventory set item_num = y.num, durability = greatest(coalesce(durability, 0), coalesce(y.duration, 0)) where char_id = c.id and slot = p_slot;';
begin
  d := pg_get_functiondef('ko98.ors_yukselt(bigint,integer,integer[],boolean)'::regprocedure);
  if strpos(d, e) = 0 then raise exception 'BULUNAMADI: ors_yukselt dayaniklilik satiri'; end if;
  execute replace(d, e, 'update inventory set item_num = y.num, durability = coalesce(nullif(y.duration, 0), durability) where char_id = c.id and slot = p_slot;');
end
$patch$;

-- mevcut yanlış rebirth eşyalar: dayanıklılık azamiyi aşmasın
update ko98.inventory v set durability = i.duration from ko98.items i
 where i.num = v.item_num and i.item_type in (11, 12) and coalesce(i.duration, 0) > 0 and v.durability > i.duration;

select 'Enion Bow +10 -> ' || coalesce((select (ko98._reb_hedef(i, 21)).name || ' tip ' || (ko98._reb_hedef(i, 21)).item_type || ' simsek ' || (ko98._reb_hedef(i, 21)).lightning_damage from ko98.items i where i.num = 169101240), 'YOK');
select 'Dark Vane +10 -> ' || coalesce((select (ko98._reb_hedef(i, 21)).name || ' tip ' || (ko98._reb_hedef(i, 21)).item_type || ' simsek ' || (ko98._reb_hedef(i, 21)).lightning_damage from ko98.items i where i.num = 119101210), 'YOK');
