-- (10.12) PUS'ta satılan kupon / paketlerin takas ve açma işlevleri
-- 1) Seçmeli takas (sertifika_kir, [Vendor] Kayra npc 29056): kanat kuponları ve dövme voucher'ları
-- 2) Paket açma (pus_paket_ac): çift tık / sağ tık ya da Kayra menüsü — Farm, VIP, Magic Bag, Golden Fishing Rod / Pickaxe voucher'ları
insert into public.sertifika (kupon, ad, hedefler, hedefler2, etiketler, gun, npc) values
  (810511000, 'Alencia Wings -Blue', array[810510902, 810510903, 810510904, 810510905], null, null, 30, 29056),
  (810251000, 'Wing of Hero',        array[900028683, 900030684], null, null, 15, 29056),
  (810672000, 'Wings of Hellfire Dragon', array[810638711, 810638712, 810638730, 810638731], null, null, 30, 29056),
  (810926000, 'Solar Tattoo',   array[810930000, 810930952], null, null, 30, 29056),
  (810927000, 'Lunar Tattoo',   array[810931000, 810931953], null, null, 30, 29056),
  (810928000, 'Stellar Tattoo', array[810932000, 810932954], null, null, 30, 29056),
  (810929000, 'Nimbus Tattoo',  array[810933000, 810933955], null, null, 30, 29056)
on conflict (kupon) do nothing;

create table if not exists public.pus_paket (kupon int primary key, ad text not null, esyalar jsonb not null);
alter table public.pus_paket enable row level security;
insert into public.pus_paket (kupon, ad, esyalar) values
  (800440000, 'Magic Bag',            '[{"num":700011000,"adet":1}]'),
  (508121000, 'Golden Fishing Rod',   '[{"num":191347000,"adet":1}]'),
  (508122000, 'Golden Pickaxe',       '[{"num":389135000,"adet":1}]'),
  (810037000, 'Farm Package',         '[{"num":399281685,"adet":1},{"num":810051000,"adet":1},{"num":800440000,"adet":1},{"num":511000000,"adet":1},{"num":810227000,"adet":1},{"num":900817000,"adet":1},{"num":900818000,"adet":1},{"num":700091000,"adet":1}]'),
  (810039000, 'VIP Package',          '[{"num":399295859,"adet":1},{"num":800610000,"adet":1},{"num":508115000,"adet":1},{"num":810926000,"adet":1},{"num":508114000,"adet":1},{"num":900817000,"adet":1},{"num":900818000,"adet":1},{"num":800442000,"adet":1},{"num":700091000,"adet":1},{"num":750680000,"adet":1},{"num":800440000,"adet":2}]')
on conflict (kupon) do nothing;

create or replace function public.pus_paket_ac(p_char bigint, p_slot integer) returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare c characters; v inventory; pk pus_paket; e jsonb; sl smallint; ozet jsonb := '[]'::jsonb;
begin
  c := _own(p_char);
  if p_slot not between 14 and 41 then return jsonb_build_object('ok', false, 'reason', 'Paket çantada olmalı.'); end if;
  select * into v from inventory where char_id = c.id and slot = p_slot for update;
  if v.char_id is null then return jsonb_build_object('ok', false, 'reason', 'Eşya bulunamadı.'); end if;
  select * into pk from pus_paket where kupon = v.item_num;
  if pk.kupon is null then return jsonb_build_object('ok', false, 'reason', 'Bu eşya açılamaz.'); end if;
  if v.count > 1 then update inventory set count = count - 1 where char_id = c.id and slot = p_slot;
  else delete from inventory where char_id = c.id and slot = p_slot; end if;
  for e in select * from jsonb_array_elements(pk.esyalar) loop
    sl := _esya_ekle(c.id, (e->>'num')::int, (e->>'adet')::int);
    if sl is null then raise exception 'Çantanda yeterli boş yer yok (% için).', pk.ad; end if;
    ozet := ozet || jsonb_build_object('ad', (select name from items where num = (e->>'num')::int), 'adet', (e->>'adet')::int);
  end loop;
  return jsonb_build_object('ok', true, 'ad', pk.ad, 'esyalar', ozet);
end $$;
revoke all on function public.pus_paket_ac(bigint, integer) from public, anon;
grant execute on function public.pus_paket_ac(bigint, integer) to authenticated;
