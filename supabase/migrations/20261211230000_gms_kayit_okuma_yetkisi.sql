-- gms görünümü security_invoker: anon/authenticated gms_kayit üzerinde SELECT yetkisi olmadığından istemci GM listesini okuyamıyordu (GM düğmesi / panel / ghost çalışmıyordu).
-- RLS politikası zaten yalnız aktif kayıtları gösterir; yalnız görünümün okuduğu sütunlar açılır (created_at hariç).
grant select (char_id, rutbe, notu, ekleyen, aktif) on public.gms_kayit to anon, authenticated;
