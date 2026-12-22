-- (k222) GM listesi hatası ("column g.created_at does not exist") + GM sandık tanısı
-- gms canlıda bir görünüm (view): eksik sütunlar gm_liste içinde boş değerle karşılanır
do $$
declare f record; d text; y text;
begin
  for f in select p.oid from pg_proc p join pg_namespace s on s.oid = p.pronamespace where s.nspname = 'ko98' and p.proname = 'gm_liste' loop
    d := pg_get_functiondef(f.oid); y := d;
    if not exists (select 1 from information_schema.columns where table_schema = 'ko98' and table_name = 'gms' and column_name = 'created_at') then y := replace(y, 'g.created_at', 'null::timestamptz'); end if;
    if not exists (select 1 from information_schema.columns where table_schema = 'ko98' and table_name = 'gms' and column_name = 'ekleyen') then y := replace(y, 'e.id = g.ekleyen', 'false'); end if;
    if y <> d then execute y; raise notice 'gm_liste düzeltildi'; end if;
  end loop;
end $$;

select 'GM: ' || c.name || ' zone=' || coalesce(c.zone, '-') || ' gm_damage=' || coalesce(c.gm_damage::text, '-')
  || ' | son 30 dk GM sandığı=' || (select count(*) from ko98.loot_boxes b where b.owner = c.id and b.created_at > now() - interval '30 minutes')
  || ' (Ronark=' || (select count(*) from ko98.loot_boxes b where b.owner = c.id and b.zone = 'freezone_b' and b.created_at > now() - interval '30 minutes') || ')'
  || ' | son 30 dk tüm sandık=' || (select count(*) from ko98.loot_boxes b where b.created_at > now() - interval '30 minutes')
  || ' | mob_drop_liste=' || (select count(*) from pg_proc where proname = 'mob_drop_liste')
from ko98.characters c where c.id in (select char_id from ko98.gms);
