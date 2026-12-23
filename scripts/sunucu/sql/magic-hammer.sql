-- (k236, k238: 30'lu paket) Magic Hammer (379099000): çift tık / sağ tık → üzerindeki (giyili) tüm eşyaların dayanıklılığı tam dolar, 1 adet harcanır.
--   Power-Up Store "Diğer eşyalar" kategorisinde 350 KC. Eşya satırı oyunda zaten var (değiştirilmiyor).
set search_path to ko98;

select setval(pg_get_serial_sequence('ko98.pus_esya', 'id'), greatest((select coalesce(max(id), 1) from ko98.pus_esya), 1));
insert into ko98.pus_esya (kategori, item_num, ad, fiyat, adet, sira, aktif, aciklama, beta)
select 7, 379099000, 'Magic Hammer (30 adet)', 350, 30, 1, true, '30 adet. Her biri kullanınca üzerindeki tüm eşyaların dayanıklılığını her yerde anında tam tamir eder (tek kullanımlık).', b
from (values (false), (true)) v(b)
where not exists (select 1 from ko98.pus_esya p where p.item_num = 379099000 and p.beta = v.b);

-- daha önce 1'li eklendiyse 30'luya çevir
update ko98.pus_esya set adet = 30, ad = 'Magic Hammer (30 adet)', aciklama = '30 adet. Her biri kullanınca üzerindeki tüm eşyaların dayanıklılığını her yerde anında tam tamir eder (tek kullanımlık).' where item_num = 379099000 and adet <> 30;

create or replace function ko98.magic_hammer_kullan(p_char bigint, p_slot int) returns jsonb language plpgsql security definer set search_path to 'ko98' as $$
declare c characters; v inventory; adet int;
begin
  c := _own(p_char);
  select * into v from inventory where char_id = c.id and slot = p_slot for update;
  if v.char_id is null or v.item_num <> 379099000 then return jsonb_build_object('ok', false, 'reason', 'Magic Hammer bulunamadı.'); end if;
  select count(*) into adet from inventory i join items it on it.num = i.item_num
  where i.char_id = c.id and i.slot between 0 and 13 and it.countable = 0 and it.duration > 1 and i.durability is not null and i.durability < it.duration;
  if adet = 0 then return jsonb_build_object('ok', false, 'reason', 'Tamir edilecek eşya yok.'); end if;
  update inventory i set durability = it.duration from items it
  where it.num = i.item_num and i.char_id = c.id and i.slot between 0 and 13 and it.countable = 0 and it.duration > 1 and i.durability is not null and i.durability < it.duration;
  if v.count > 1 then update inventory set count = count - 1 where char_id = c.id and slot = p_slot; else delete from inventory where char_id = c.id and slot = p_slot; end if;
  return jsonb_build_object('ok', true, 'adet', adet);
end $$;
revoke all on function ko98.magic_hammer_kullan(bigint, int) from public, anon;
grant execute on function ko98.magic_hammer_kullan(bigint, int) to authenticated;

select 'Magic Hammer eşya: ' || (select count(*) from ko98.items where num = 379099000) || ', mağaza satırı: ' || (select count(*) from ko98.pus_esya where item_num = 379099000);
