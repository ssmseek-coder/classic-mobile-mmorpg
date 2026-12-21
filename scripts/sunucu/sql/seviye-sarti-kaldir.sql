-- ASGARD — eşyalarda seviye şartı kaldırıldı, yalnız stat şartı geçerli (k203).
--   Kuşanma denetimi ko98._can_equip içindeki "req_level > seviye" satırı devre dışı bırakılır. Eşya satırlarındaki req_level DEĞİŞMEZ:
--   upgrade parşömeni sınıfı (Low ≤ 30, Middle ≤ 50) bu değere bakıyor, silinirse her eşyaya düşük sınıf parşömen basılabilirdi.
do $yama$
declare d text; s text := 'if it.req_level > c.level then return false; end if;';
begin
  d := pg_get_functiondef('ko98._can_equip'::regproc);
  if strpos(d, s) = 0 then raise notice 'seviye şartı zaten kaldırılmış'; return; end if;
  execute replace(d, s, '-- (seviye şartı kaldırıldı)');
end $yama$;
select case when strpos(pg_get_functiondef('ko98._can_equip'::regproc), 'it.req_level > c.level') = 0 then 'seviye şartı KAPALI: yalnız stat şartı' else 'HATA: seviye şartı hâlâ açık' end;
