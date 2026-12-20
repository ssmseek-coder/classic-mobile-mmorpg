-- ASGARD — Eslant (eslantzone): Karus ve El Morad aynı haritada / aynı kanalda, ama birbirine saldıramaz.
--   _pvp_izin: eslantzone'da oyuncular arası saldırı (vuruş + yetenek) her zaman reddedilir. _savas_bolgesi Eslant'ı içeriyorsa çıkarılır.
do $patch$
declare d text;
begin
  d := pg_get_functiondef('ko98._pvp_izin(ko98.characters, ko98.characters, real, real, real, real)'::regprocedure);
  if strpos(d, 'eslantzone') > 0 then raise notice '_pvp_izin zaten Eslant korumalı';
  else
    if strpos(d, 'select c.zone = h.zone and') = 0 then raise exception 'BULUNAMADI: _pvp_izin gövdesi'; end if;
    execute replace(d, 'select c.zone = h.zone and', 'select c.zone = h.zone and c.zone <> ''eslantzone'' and');
    raise notice '_pvp_izin: Eslant''ta oyuncular arası saldırı kapatıldı';
  end if;
  d := pg_get_functiondef('ko98._savas_bolgesi(text)'::regprocedure);
  if strpos(d, 'eslant') > 0 then
    execute regexp_replace(regexp_replace(d, ',\s*''eslant[a-z_]*''', '', 'g'), '''eslant[a-z_]*''\s*,\s*', '', 'g');
    raise notice '_savas_bolgesi: Eslant çıkarıldı';
  end if;
end
$patch$;
select '_savas_bolgesi(eslantzone) = ' || ko98._savas_bolgesi('eslantzone');
select 'Eslant doğma noktası  Karus: ' || karus_x || ',' || karus_z || '  El Morad: ' || elmo_x || ',' || elmo_z from ko98.zones where id = 'eslantzone';
