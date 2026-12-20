-- ASGARD — madencilik ve balıkçılık oyundan kaldırılır.
--   1) NPC yerleşimleri: [Miner] Jaro (31511; Moradon, El Morad Castle, Luferson Castle) ve balık sürüsü işaretleri (29092 Fish Group, 29093 Fish Big)
--      silinir — önce ko98.npc_placements_yedek_maden_1220 tablosuna yedeklenir.
--   2) Madencilik / kazma satın alma RPC'leri oyunculara kapatılır (maden_kaz, pitman_kazma, pitman_cevher, shozin_kazma): EXECUTE yetkisi geri alınır.
--   Eşya tablosu (Mattock / Fishing Rod) ve maden_tablo değiştirilmez; elinde kazma / olta olan oyuncu sayısı yalnız raporlanır.
create table if not exists ko98.npc_placements_yedek_maden_1220 as select * from ko98.npc_placements where npc_id in (31511, 29092, 29093);
select 'silinecek NPC: ' || zone || ' ' || npc_id || ' ' || coalesce(name, '') || ' (' || x || ',' || z || ')' from ko98.npc_placements where npc_id in (31511, 29092, 29093) order by zone, npc_id;
delete from ko98.npc_placements where npc_id in (31511, 29092, 29093);
do $$
declare f record;
begin
  for f in select p.oid::regprocedure sig from pg_proc p join pg_namespace n on n.oid = p.pronamespace
           where n.nspname = 'ko98' and p.proname in ('maden_kaz', 'pitman_kazma', 'pitman_cevher', 'shozin_kazma') loop
    execute format('revoke execute on function %s from public, anon, authenticated', f.sig);
    raise notice 'kapatıldı: %', f.sig;
  end loop;
end $$;
select 'kazma/olta tutan oyuncu eşyası: ' || count(*) from ko98.inventory v join ko98.items i on i.num = v.item_num where i.kind in (61, 63);
select 'kalan madencilik NPC: ' || count(*) from ko98.npc_placements where npc_id in (31511, 29092, 29093);
