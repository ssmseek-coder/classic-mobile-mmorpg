-- GM sandık tanısı: son 12 GM sandığı (toplandı mı, kaldı mı) + pet/peri toplama durumu
select to_char(b.created_at at time zone 'Europe/Istanbul', 'HH24:MI:SS') olustu,
       round(extract(epoch from b.expires_at - b.created_at))::int sure_sn,
       b.gold, jsonb_array_length(b.items) esya, b.zone, round(b.x) x, round(b.z) z, b.mob_name
from ko98.loot_boxes b where b.owner in (select char_id from ko98.gms) order by b.id desc limit 12;
select 'pet: ' || coalesce((select string_agg(coalesce(p.mod, '-') || ' cagrili=' || p.cagrili, ', ') from ko98.pets p where p.char_id in (select char_id from ko98.gms)), 'yok');
