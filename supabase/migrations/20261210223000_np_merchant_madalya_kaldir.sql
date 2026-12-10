-- Merchini (18028) / Leona (18029) dükkânından işlevsiz madalyalar kaldırıldı (geri almak için:
-- insert into npc_shop(npc_id,item_num,price,sira) values (<npc>,389217000,17500,1),(<npc>,389218000,8500,2),(<npc>,389219000,17500,3))
delete from public.npc_shop where npc_id in (18028, 18029) and item_num in (389217000, 389218000, 389219000);
