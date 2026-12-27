-- (k335) Luferson Castle ışınlanma kapısı listesindeki Breth Village açılır: 1299 Karus haritasındaki (karus2004) Breth köyü
--   (Inn hostess, Warrior Master Skaky, Priest Minerva, Knight Clerk, Great Priest Murka… ~340–380, 1680–1770). Liste satırının
--   KO koordinatı (385, 1595) zaten kayıtlı, yalnız hedef bölgesi boştu ("Breth Village is not open yet."). Tekrar çalıştırmak zararsız.
set search_path to ko98;
update kapi_warp set hedef_zone = 'karus2004' where ad = 'Breth Village' and zone = 'karus2004' and hedef_zone is null;
notify pgrst, 'reload schema';
select id, grup, ad, hedef_zone, x, z, coalesce(kilit, '-') kilit from kapi_warp where ad = 'Breth Village';
