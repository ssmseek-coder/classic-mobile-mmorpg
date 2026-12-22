-- (k228) PUS "Blessing Upgrade +7 %100" (379152000, Blessed Item Upgrade Scroll): örste her sınıf eşyaya (Low / Middle / High) basılır,
--   eşya +7 olana kadar her basış %100 başarılı (yanmaz); +7 ve üstüne basılamaz. Önceden alt sınıf parşömeni sayılıyordu
--   ("High Class item ... yalnızca Upgrade Scroll (High Class Item) ya da Blessed Upgrade Scroll") ve normal oranla basılıyordu.
do $$
declare d text; y text;
begin
  d := pg_get_functiondef('ko98.ors_yukselt(bigint,integer,integer[],boolean)'::regprocedure);
  if position('k228 Blessing +7' in d) > 0 then raise notice 'zaten uygulanmış'; return; end if;
  y := replace(d, 'when 379152000 then 1 when 379205000 then 2', 'when 379152000 then 3 when 379205000 then 2');
  if y = d then raise exception 'kademe satırı bulunamadı (değişiklik yapılmadı)'; end if;
  d := y;
  y := replace(d, E'    ucret := 0;   -- örste güçlendirme ücretsiz',
    E'    if tur[1] = 379152000 and enc = 0 and not elem then   /* k228 Blessing +7 %100 */\n'
    || E'      if coalesce(a, 0) >= 7 then return jsonb_build_object(''ok'', false, ''reason'', ''Blessing Upgrade +7 yalnızca +7''''ye kadar basılır; bu eşya zaten +'' || a || ''.''); end if;\n'
    || E'      sans := 100;\n    end if;\n'
    || E'    ucret := 0;   -- örste güçlendirme ücretsiz');
  if y = d then raise exception 'oran satırı bulunamadı (değişiklik yapılmadı)'; end if;
  execute y;
  raise notice 'Blessing Upgrade +7 %%100 etkin';
end $$;
