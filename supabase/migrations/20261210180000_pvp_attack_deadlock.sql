-- pvp_attack deadlock düzeltmesi: karşılıklı saldırıda (A→B ve B→A) iki işlem birbirinin satırını bekliyordu.
-- Çözüm: iki karakter satırı her zaman id sırasıyla kilitlenir; cooldown ve ölü hedef kilitsiz erken reddedilir.
do $$
declare d text; n text;
begin
  d := pg_get_functiondef('public.pvp_attack(bigint,bigint,real,real,real,real)'::regprocedure);
  n := replace(d, E'  c := _own(p_char);\n  select * into h from characters where id = p_hedef for update;',
    E'  c := _own(p_char);\n'
    || E'  -- (10.12) deadlock önlemi: kilitsiz erken red + iki satırı id sırasıyla kilitle\n'
    || E'  if c.last_attack_at is not null and clock_timestamp() - c.last_attack_at < interval ''550 milliseconds'' then return jsonb_build_object(''ok'', false, ''reason'', ''hizli''); end if;\n'
    || E'  if exists (select 1 from characters x where x.id = p_hedef and x.dead) then return jsonb_build_object(''ok'', false, ''reason'', ''ölü''); end if;\n'
    || E'  perform 1 from characters where id in (p_char, p_hedef) order by id for update;\n'
    || E'  select * into c from characters where id = p_char;\n'
    || E'  select * into h from characters where id = p_hedef for update;');
  if n = d then raise exception 'pvp_attack: eşleşme yok'; end if;
  execute n;
end $$;
