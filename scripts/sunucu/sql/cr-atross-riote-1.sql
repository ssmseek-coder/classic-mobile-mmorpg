-- (k249) CR: Atross ve Riote her turda 1'er tane (dönen üçüncü mob 15). Şu anki tur da güncellenir.
set search_path to ko98;
update ko98.cr_havuz set n = 1 where ad in ('Atross', 'Riote');
update ko98.cr_tur set liste = (select jsonb_agg(case when e->>'ad' in ('Atross', 'Riote') then jsonb_set(e, '{n}', '1') else e end) from jsonb_array_elements(liste) e)
where bitis > now();
-- sayacı 1'i aşmış olanlar zaten tamam sayılır; bu turda tüm hedefleri tamamlamış ama bitmemiş görünenler bir sonraki öldürmede biter
select string_agg(ad || ' ' || n, ', ' order by tur desc, ad) from ko98.cr_havuz;
