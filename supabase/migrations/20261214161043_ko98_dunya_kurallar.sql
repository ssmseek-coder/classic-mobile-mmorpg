-- ko98_dunya_kurallar (aşama C): canlıda uygulandı. Veri yüklendikten sonra tetikleyici + yabancı anahtar (NOT VALID) + sıra düzeltme.
-- Not: ko98 şemasındaki veri (OpenKO 1299 özgün veri + süzülmüş ayar tabloları) migration dosyasına konmaz; tek seferlik yükleme yapıldı.
-- Sonrasında 77 yabancı anahtarın hepsi VALIDATE edildi (hatasız).
do $ko98$
declare
  v_rep constant text := '\m"?public"?\.';
  v_ctx text := 'başlangıç';
  r record;
  c_trg int := 0; c_fk int := 0; c_fix int := 0;
begin
  perform set_config('search_path', 'pg_catalog', true);
  perform set_config('check_function_bodies', 'off', true);

  -- 8) tetikleyiciler
  for r in select t.oid as toid, c.relname, t.tgname, t.tgenabled
           from pg_trigger t join pg_class c on c.oid = t.tgrelid join pg_namespace n on n.oid = c.relnamespace
           where n.nspname = 'public' and not t.tgisinternal and c.relname <> 'profiles' order by c.relname, t.tgname loop
    v_ctx := 'tetikleyici ' || r.relname || '.' || r.tgname;
    execute regexp_replace(pg_get_triggerdef(r.toid), v_rep, 'ko98.', 'gi');
    if r.tgenabled <> 'O' then
      execute format('alter table ko98.%I %s trigger %I', r.relname,
        case r.tgenabled when 'D' then 'disable' when 'A' then 'enable always' when 'R' then 'enable replica' else 'enable' end, r.tgname);
    end if;
    c_trg := c_trg + 1;
  end loop;

  -- 9) yabancı anahtarlar (NOT VALID: sonradan doğrulanır)
  for r in select c.relname as tbl, k.conname, pg_get_constraintdef(k.oid) as def
           from pg_constraint k join pg_class c on c.oid = k.conrelid join pg_namespace n on n.oid = c.relnamespace
           where n.nspname = 'public' and k.contype = 'f' and c.relname <> 'profiles' order by c.relname, k.conname loop
    v_ctx := 'yabancı anahtar ' || r.tbl || '.' || r.conname;
    execute format('alter table ko98.%I add constraint %I %s not valid', r.tbl, r.conname, regexp_replace(r.def, v_rep, 'ko98.', 'gi'));
    c_fk := c_fk + 1;
  end loop;

  -- 10) sıraları tablodaki en büyük değere göre ayarla
  for r in select s.relname as seq, t.relname as tbl, a.attname as col
           from pg_depend d join pg_class s on s.oid = d.objid and s.relkind = 'S'
           join pg_namespace sn on sn.oid = s.relnamespace and sn.nspname = 'ko98'
           join pg_class t on t.oid = d.refobjid
           join pg_attribute a on a.attrelid = d.refobjid and a.attnum = d.refobjsubid
           where d.classid = 'pg_class'::regclass and d.refclassid = 'pg_class'::regclass and d.deptype in ('a', 'i') loop
    v_ctx := 'sıra ayarı ' || r.seq;
    execute format('select setval(%L, greatest(coalesce((select max(%I) from ko98.%I), 0) + 1, (select seqmin from pg_sequence where seqrelid = %L::regclass)), false)',
                   'ko98.' || r.seq, r.col, r.tbl, 'ko98.' || r.seq);
    c_fix := c_fix + 1;
  end loop;

  raise notice 'tetik %, yabanci_anahtar %, sira_ayar %', c_trg, c_fk, c_fix;
exception
  when others then raise exception 'HATA [%]: %', v_ctx, sqlerrm;
end
$ko98$;
