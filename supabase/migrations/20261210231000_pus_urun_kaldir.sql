-- PUS'tan kaldırıldı: Under The Castle Weapon Voucher (810481000), Certificate of Draki (810595000), Superior Cape Exchange Voucher (914006000)
-- (kategori 3 Premium, fiyat 1500; geri almak için pus_esya / pus_esya_standart'a aynı item_num + kategori 3 + fiyat 1500 eklenir)
delete from public.pus_esya where item_num in (810481000, 810595000, 914006000);
delete from public.pus_esya_standart where item_num in (810481000, 810595000, 914006000);
