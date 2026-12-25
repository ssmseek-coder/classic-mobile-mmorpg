-- (k295) BDW: ilk 30 puana ulaşan takım kazanır — savaş hemen biter (bitis = şimdi); _bdw_mac bir sonraki yoklamada (≤ 8 sn) ödülleri dağıtır,
--   içeridekileri Moradon'a gönderir; istemci savaşın bittiğini görünce haritadan otomatik çıkar. 30'a ulaşan olmazsa 20 dk sonunda önde olan kazanır.
set search_path to ko98;
create or replace function ko98._bdw_olum(p_ulus int) returns void language plpgsql security definer set search_path to 'ko98' as $$
begin
  update bdw_mac set puan_k = puan_k + case when p_ulus = 2 then 1 else 0 end, puan_e = puan_e + case when p_ulus = 1 then 1 else 0 end
  where not bitti and now() between baslangic and bitis;
  update bdw_mac set bitis = now() where not bitti and now() between baslangic and bitis and greatest(puan_k, puan_e) >= 30;
end $$;
revoke all on function ko98._bdw_olum(int) from public, anon, authenticated;
select 'BDW 30 puan: ' || case when position('>= 30' in pg_get_functiondef('ko98._bdw_olum(int)'::regprocedure)) > 0 then 'tamam' else 'EKSİK' end;
