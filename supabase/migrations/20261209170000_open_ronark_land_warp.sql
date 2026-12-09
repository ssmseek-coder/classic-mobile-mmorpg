-- Ronark Land (freezone_b) geçişi açıldı (Ronark Land Base kapalı kalır)
update public.kapi_warp set kilit = null where hedef_zone = 'freezone_b' and kilit = 'kapali';
