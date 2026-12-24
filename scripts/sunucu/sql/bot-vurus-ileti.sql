-- (k279) Botların oyuncuya vuruşu oyuncunun ekranına (sağ bilgi çubuğu: "... HP Damage") oyun sunucusu üzerinden de ulaşsın:
--   bot_vds_tick vuruş listesini ('vl') döndürür; oyun sunucusu her vuruşu doğrudan o oyuncuya iletir (Realtime yayını gecikse / ulaşmasa da).
do $$
declare d text; n int := 0;
begin
  d := pg_get_functiondef('ko98.bot_vds_tick(jsonb)'::regprocedure);
  if position('''vl'', vl' in d) > 0 then raise notice 'bot_vds_tick zaten vuruş listesi döndürüyor'; return; end if;
  if position('n_bb int := 0;' in d) = 0 or position('''npk'', 0), ''pvp'', topic, false);' in d) = 0 or position('return jsonb_build_object(''mob'', n_mob,' in d) = 0 then
    raise exception 'bot_vds_tick: beklenen satırlar bulunamadı';
  end if;
  d := regexp_replace(d, 'n_bb int := 0;', 'n_bb int := 0; vl jsonb := ''[]''::jsonb;');
  d := replace(d, '''npk'', 0), ''pvp'', topic, false);', '''npk'', 0), ''pvp'', topic, false);
    vl := vl || jsonb_build_object(''from'', b.id, ''hedef'', c.id::text, ''damage'', dmg, ''miss'', miss, ''hp'', cur, ''max_hp'', c.max_hp, ''dead'', cur <= 0, ''ad'', b.name, ''an'', b.nation, ''npk'', 0);');
  d := replace(d, 'return jsonb_build_object(''mob'', n_mob,', 'return jsonb_build_object(''vl'', vl, ''mob'', n_mob,');
  execute d;
end $$;
-- Realtime tanısı: bugünün mesaj bölümü var mı (yoksa veritabanından yapılan yayınlar sessizce kaybolur)
select 'bot vuruş iletisi hazır | realtime bugünkü bölüm: ' || coalesce((select string_agg(c.relname, ',') from pg_class c join pg_namespace s on s.oid = c.relnamespace
  where s.nspname = 'realtime' and c.relname = 'messages_' || to_char(now(), 'YYYY_MM_DD')), 'YOK');
