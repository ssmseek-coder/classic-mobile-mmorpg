-- (k234) Ronark Land Bowl'a Chaos Stone: herkes (iki ulus) vurabilir; kırılınca etrafında Chaos boss havuzundan
--   (chaos_boss_havuz: Antares, Kekurikekukaka, Barkirra, Bone Collector, Javana, Shaula, Lesath, Duke, Bach, Bishop, Troll King, Talos…)
--   rastgele bosslar çıkar (en fazla 6), bölgeye sarı duyuru düşer. Taş 1 saat sonra yeniden çıkar; öldürülmeyen bosslar 30 dk sonra kaybolur.
--   KONUM: GAMEMASTER karakterinin Ronark Land'deki o anki yeri. Önce GM ile Bowl'un ortasına git, 10 sn bekle, sonra çalıştır.
--   Tekrar çalıştırılırsa taş GM'nin yeni yerine taşınır (ikinci taş eklenmez).
set search_path to ko98;

do $$
declare g characters; t towers;
begin
  select c.* into g from characters c where c.id in (select char_id from gms) and lower(c.name) = 'gamemaster' limit 1;
  if g.id is null then select c.* into g from characters c where c.id in (select char_id from gms) order by c.updated_at desc nulls last limit 1; end if;
  if g.id is null or g.zone <> 'freezone_b' then raise exception 'GM karakteri Ronark Land''de değil (şu an: %). GM ile Bowl''a git, sonra tekrar çalıştır.', coalesce(g.zone, '-'); end if;
  select * into t from towers where zone = 'freezone_b' and kind = 'anit' and ad = 'Chaos Stone' limit 1;
  if t.id is null then
    insert into towers (zone, nation, x, z, dir, damage, range, model, kind, hp, max_hp, ad)
    values ('freezone_b', 0, g.x, g.z, 0, 0, 0, 'npc_30020', 'anit', 200000, 200000, 'Chaos Stone') returning * into t;
    raise notice 'Chaos Stone eklendi: #% (%, %)', t.id, round(g.x::numeric), round(g.z::numeric);
  else
    update towers set x = g.x, z = g.z, updated_at = now() where id = t.id;
    raise notice 'Chaos Stone taşındı: #% (%, %)', t.id, round(g.x::numeric), round(g.z::numeric);
  end if;
end $$;

-- kırılınca: ulus puanı bonusu yok, Chaos bosslar + duyuru, 1 saat sonra yeniden doğar
do $$
declare d text; y text;
  eski constant text := E'  if t.hp <= 0 then\n    ele := true;\n';
begin
  d := pg_get_functiondef('ko98._anit_hit(bigint,integer,real,real,numeric,numeric,boolean)'::regprocedure);
  if position('k234 chaos' in d) > 0 then raise notice '_anit_hit zaten uygulanmış'; return; end if;
  y := replace(d, eski,
       E'  if t.hp <= 0 and t.ad = ''Chaos Stone'' then   /* k234 chaos */\n'
    || E'    ele := true;\n'
    || E'    update towers set nation = 0, sahip_ulus = null, dogus_at = now() + interval ''1 hour'', updated_at = now() where id = t.id returning * into t;\n'
    || E'    declare bl jsonb := _chaos_bosslar(t.zone, t.x, t.z);\n'
    || E'    begin\n'
    || E'      insert into announcements(char_id, name, text, zone) values (c.id, c.name, format(''[%s] %s, Chaos Stone''''u kırdı! %s'', _bolge_adi(t.zone), c.name,\n'
    || E'        case when jsonb_array_length(bl) > 0 then (select string_agg(x, '', '') from jsonb_array_elements_text(bl) x) || '' ortaya çıktı!'' else ''Bu sefer hiçbir boss çıkmadı.'' end), t.zone);\n'
    || E'    end;\n'
    || E'  elsif t.hp <= 0 then\n    ele := true;\n');
  if y = d then raise exception '_anit_hit: yıkılma satırı bulunamadı (değişiklik yapılmadı)'; end if;
  execute y; raise notice '_anit_hit: Chaos Stone kuralı etkin';
end $$;

-- Ardream anıt panelinde Chaos Stone görünmesin
do $$
declare f record; d text; y text;
begin
  for f in select p.oid from pg_proc p join pg_namespace s on s.oid = p.pronamespace where s.nspname = 'ko98' and p.proname = 'ardream_np' loop
    d := pg_get_functiondef(f.oid);
    y := replace(d, 'from towers t where t.kind = ''anit'' and t.zone = v_zone order by', 'from towers t where t.kind = ''anit'' and t.zone = v_zone and coalesce(t.ad, '''') <> ''Chaos Stone'' order by');
    if y <> d then execute y; raise notice 'ardream_np: Chaos Stone hariç'; end if;
  end loop;
end $$;

select 'Chaos Stone: ' || count(*) || ' adet, boss havuzu: ' || (select count(*) from ko98.chaos_boss_havuz) from ko98.towers where ad = 'Chaos Stone';
