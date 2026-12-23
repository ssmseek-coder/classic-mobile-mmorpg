-- (k249) GM eşya editörü: GM paneli → Oyuncular → Eşyalar. Oyuncunun üzerindeki / çantasındaki eşyayı
--   ekle, değiştir (eşya no, adet, dayanıklılık) ve sil. Yalnız GM (gm_check). Her işlem gm_esya_log'a yazılır.
set search_path to ko98;

create table if not exists ko98.gm_esya_log (
  id bigserial primary key, gm bigint not null, hedef bigint not null, islem text not null, slot int, eski jsonb, yeni jsonb, at timestamptz not null default now());
alter table ko98.gm_esya_log enable row level security;

create or replace function ko98.gm_esya_ara(p_char bigint, p_q text) returns jsonb language plpgsql security definer set search_path to 'ko98' as $$
begin
  perform gm_check(p_char);
  return coalesce((select jsonb_agg(jsonb_build_object('num', q.num, 'ad', q.name, 'ikon', q.icon_key, 'tip', q.item_type, 'tur', q.kind, 'renk', q.ad_renk, 'sayilir', q.countable > 0)) from (
    select * from items i where not coalesce(i.silindi, false)
      and (i.num::text = trim(p_q) or i.name ilike '%' || trim(p_q) || '%')
    order by (i.num::text = trim(p_q)) desc, length(i.name), i.num limit 40) q), '[]'::jsonb);
end $$;

create or replace function ko98.gm_esya_duzenle(p_char bigint, p_hedef bigint, p_islem text, p_slot int default null, p_num int default null, p_adet int default null, p_dur int default null)
returns jsonb language plpgsql security definer set search_path to 'ko98' as $$
declare h characters; v inventory; it items; s int; adet int;
begin
  perform gm_check(p_char);
  select * into h from characters where id = p_hedef; if h.id is null then return jsonb_build_object('ok', false, 'mesaj', 'Oyuncu bulunamadı.'); end if;
  if p_islem = 'ekle' then
    select * into it from items where num = p_num and not coalesce(silindi, false); if it.num is null then return jsonb_build_object('ok', false, 'mesaj', 'Böyle bir eşya yok: #' || coalesce(p_num::text, '?')); end if;
    s := coalesce(p_slot, _bos_yuva(h.id));
    if s is null then return jsonb_build_object('ok', false, 'mesaj', 'Oyuncunun çantasında boş yer yok.'); end if;
    if exists (select 1 from inventory where char_id = h.id and slot = s) then return jsonb_build_object('ok', false, 'mesaj', 'Bu yuva dolu (' || s || '). Önce oradaki eşyayı sil.'); end if;
    adet := case when it.countable > 0 then greatest(1, least(coalesce(p_adet, 1), 9999)) else 1 end;
    insert into inventory (char_id, slot, item_num, count, durability) values (h.id, s, it.num, adet, coalesce(p_dur, greatest(it.duration, 1)));
    insert into gm_esya_log (gm, hedef, islem, slot, yeni) values (p_char, h.id, 'ekle', s, jsonb_build_object('num', it.num, 'adet', adet));
  elsif p_islem in ('guncelle', 'sil') then
    select * into v from inventory where char_id = h.id and slot = p_slot for update;
    if v.char_id is null then return jsonb_build_object('ok', false, 'mesaj', 'Bu yuvada eşya yok.'); end if;
    if p_islem = 'sil' then
      delete from inventory where char_id = h.id and slot = p_slot;
      insert into gm_esya_log (gm, hedef, islem, slot, eski) values (p_char, h.id, 'sil', p_slot, jsonb_build_object('num', v.item_num, 'adet', v.count, 'dur', v.durability));
    else
      select * into it from items where num = coalesce(p_num, v.item_num) and not coalesce(silindi, false); if it.num is null then return jsonb_build_object('ok', false, 'mesaj', 'Böyle bir eşya yok: #' || p_num); end if;
      adet := case when it.countable > 0 then greatest(1, least(coalesce(p_adet, v.count), 9999)) else 1 end;
      update inventory set item_num = it.num, count = adet, durability = greatest(0, coalesce(p_dur, case when it.num <> v.item_num then greatest(it.duration, 1) else v.durability end))
      where char_id = h.id and slot = p_slot;
      insert into gm_esya_log (gm, hedef, islem, slot, eski, yeni) values (p_char, h.id, 'guncelle', p_slot,
        jsonb_build_object('num', v.item_num, 'adet', v.count, 'dur', v.durability), jsonb_build_object('num', it.num, 'adet', adet, 'dur', p_dur));
    end if;
    s := p_slot;
  else return jsonb_build_object('ok', false, 'mesaj', 'Bilinmeyen işlem.');
  end if;
  if s between 0 and 13 then begin perform _recalc(h.id); exception when others then null; end; end if;   -- kuşanılan eşya: statlar yeniden
  return jsonb_build_object('ok', true, 'slot', s);
end $$;

revoke all on function ko98.gm_esya_ara(bigint, text), ko98.gm_esya_duzenle(bigint, bigint, text, int, int, int, int) from public, anon;
grant execute on function ko98.gm_esya_ara(bigint, text), ko98.gm_esya_duzenle(bigint, bigint, text, int, int, int, int) to authenticated;

select 'GM eşya editörü hazır';
