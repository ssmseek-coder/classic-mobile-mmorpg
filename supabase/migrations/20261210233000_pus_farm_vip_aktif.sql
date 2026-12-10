-- Farm Package (810037000) ve VIP Package (810039000) artık açılabiliyor (pus_paket_ac) → PUS'ta görünür yapıldı.
-- PK Hazır Paket (810038000) içeriği belli olana kadar kapalı kalır.
update public.pus_esya set aktif = true where item_num in (810037000, 810039000);
update public.pus_esya_standart set aktif = true where item_num in (810037000, 810039000);
