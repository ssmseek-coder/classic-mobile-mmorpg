-- gm_liste / _gm_yonetici gms görünümünden rutbe okuyor ama görünüm yalnız char_id veriyordu ("column rutbe does not exist").
create or replace view public.gms as
  select char_id, rutbe, notu, ekleyen from public.gms_kayit where aktif;
-- spawners_id_seq 105'te kalmıştı, tabloda en büyük id 2711: her ekleme spawners_pkey ihlali veriyordu.
select setval('public.spawners_id_seq', (select coalesce(max(id), 1) from public.spawners));
alter view public.gms set (security_invoker = true);   -- create or replace view seçeneği sıfırlar
