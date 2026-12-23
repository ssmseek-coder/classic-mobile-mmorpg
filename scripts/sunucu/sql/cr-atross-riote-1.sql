-- (k249) CR: Atross ve Riote her turda 1'er tane (dönen üçüncü mob 15). Şu anki tur da güncellenir.
set search_path to ko98;
update ko98.cr_havuz set n = 1 where ad in ('Atross', 'Riote');
update ko98.cr_tur set liste = (select jsonb_agg(case when e->>'ad' in ('Atross', 'Riote') then jsonb_set(e, '{n}', '1') else e end) from jsonb_array_elements(liste) e)
where bitis > now();
-- bu turda yeni hedeflere göre zaten tamamlamış olanlar: hemen bitir ve ödülü ver
do $$
declare t ko98.cr_tur; g record;
begin
  select * into t from ko98.cr_tur where bitis > now() order by baslangic desc limit 1;
  if t.id is null then return; end if;
  for g in select i.* from ko98.cr_ilerleme i where i.tur_id = t.id and i.bitti_at is null
    and not exists (select 1 from jsonb_array_elements(t.liste) e where coalesce((i.sayac->>(e->>'ad'))::int, 0) < (e->>'n')::int) loop
    update ko98.cr_ilerleme set bitti_at = now(), sira = (select count(*) + 1 from ko98.cr_ilerleme where tur_id = t.id and bitti_at is not null)
    where tur_id = t.id and char_id = g.char_id;
    perform ko98._cr_odul_ver(t.id, g.char_id);
    raise notice 'tamamlandı: %', g.char_id;
  end loop;
end $$;
select string_agg(ad || ' ' || n, ', ' order by tur desc, ad) from ko98.cr_havuz;
