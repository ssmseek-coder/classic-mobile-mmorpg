-- Oto-voucher: çift tıkla "kırılınca" eşya, Kaul (pet) yuvasına (slot 5) takılabilen SÜRELİ bir eşyaya dönüşür.
-- Süre, eşya yuvaya takılınca başlar (peri kuponu gibi SURE_ONAY akışı); süre bitince eşya kullanılamaz.
-- Otomatik toplama / madencilik yalnız eşya slot 5'te takılı ve süresi dolmamışken etkindir.
insert into public.items
select (jsonb_populate_record(null::public.items, to_jsonb(i) || jsonb_build_object(
  'num', case i.num when 511000000 then 511000001 else 750680001 end,
  'org_num', case i.num when 511000000 then 511000001 else 750680001 end,
  'name', case i.num when 511000000 then 'Automatic Mining + Automatic Looting ( 30 Days )' else 'Automatic Loot ( 15 Days )' end,
  'slot', 13, 'sell_price', 0, 'category', 'iksir'))).*
from public.items i where i.num in (511000000, 750680000)
on conflict (num) do nothing;

create or replace function public.oto_voucher_kir(p_char bigint, p_slot int) returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare c characters; v inventory; hedef int; gun int;
begin
  c := _own(p_char);
  select * into v from inventory where char_id = c.id and slot = p_slot for update;
  if v.char_id is null or v.item_num not in (511000000, 750680000) then return jsonb_build_object('ok', false, 'reason', 'Eşya yok.'); end if;
  hedef := case v.item_num when 511000000 then 511000001 else 750680001 end;
  gun := case v.item_num when 511000000 then 30 else 15 end;
  if v.count > 1 then
    update inventory set count = count - 1 where char_id = c.id and slot = p_slot;
    if _esya_ekle(c.id, hedef, 1) is null then raise exception 'Çantan dolu.'; end if;
    update inventory set sure_sn = gun * 86400 where char_id = c.id and item_num = hedef and bitis is null and sure_sn is null;
  else
    update inventory set item_num = hedef, count = 1, sure_sn = gun * 86400, bitis = null where char_id = c.id and slot = p_slot;
  end if;
  return jsonb_build_object('ok', true, 'gun', gun, 'maden', v.item_num = 511000000, 'ad', (select name from items where num = hedef));
end $$;

create or replace function public.oto_voucher_durum(p_char bigint) returns jsonb
language plpgsql stable security definer set search_path to 'public' as $$
declare c characters; v inventory; r oto_voucher; lu timestamptz; mu timestamptz;
begin
  c := _own(p_char);
  select * into v from inventory where char_id = c.id and slot = 5 and item_num in (511000001, 750680001) and bitis is not null and bitis > now();
  select * into r from oto_voucher where char_id = c.id;   -- eski (kırılıp süre yazılan) voucher'lar geçerli kalır
  lu := greatest(v.bitis, case when r.loot_until > now() then r.loot_until end);
  mu := greatest(case when v.item_num = 511000001 then v.bitis end, case when r.maden_until > now() then r.maden_until end);
  return jsonb_build_object('loot_until', lu, 'maden_until', mu);
end $$;
revoke all on function public.oto_voucher_durum(bigint) from public, anon;
grant execute on function public.oto_voucher_durum(bigint) to authenticated;
