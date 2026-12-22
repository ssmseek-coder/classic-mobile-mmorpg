-- (k230) Power-Up Store: 62. seviye usta (master) beceri parşömenleri, her biri 190 KC ("Diğer eşyalar")
--   Scream Scroll (379063000), Magic Shield Scroll (379064000), Absolute Power Scroll (379065000), Judgment Scroll (379066000)
--   Yalnız eksik satırlar eklenir; mevcut satır ve eşyalar değiştirilmez.
select setval(pg_get_serial_sequence('ko98.pus_esya', 'id'), greatest((select coalesce(max(id), 1) from ko98.pus_esya), 1));
insert into ko98.pus_esya (kategori, item_num, ad, fiyat, adet, sira, aktif, aciklama, beta)
select 7, x.num, x.ad, 190, 1, 1, true, x.acik, b.beta
from (values
  (379063000, 'Scream Scroll', '62. seviye usta beceri parşömeni (Scream).'),
  (379064000, 'Magic Shield Scroll', '62. seviye usta rogue becerisi Magic Shield için gerekli parşömen (çantada durmalı, harcanmaz).'),
  (379065000, 'Absolute Power Scroll', '62. seviye usta beceri parşömeni (Absolute Power).'),
  (379066000, 'Judgment Scroll', '62. seviye usta beceri parşömeni (Judgment).')
) x(num, ad, acik)
cross join (values (false), (true)) b(beta)
where exists (select 1 from ko98.items i where i.num = x.num)
  and not exists (select 1 from ko98.pus_esya p where p.item_num = x.num and p.beta = b.beta);
select 'PUS usta parşömenleri: ' || count(*) from ko98.pus_esya where item_num between 379063000 and 379066000 and not beta;
