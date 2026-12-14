-- ko98_dunya_yapi (aşama A): canlıda uygulandı. Aşama C (tetikleyici + yabancı anahtar + sıra düzeltme) veri yüklendikten sonra ayrı dosya olarak uygulanır.
-- ko98: "public" oyun şemasının yapısını (tablo, sıra, fonksiyon, görünüm, RLS, yetki, canlı yayın) ayrı bir şemaya kopyalar.
-- Veri KOPYALAMAZ. Aşamalar: A = yapı, C = tetikleyici + yabancı anahtar + sıra düzeltme (veri yüklendikten sonra).
-- Kuru deneme: v_asama := 'AC', v_kuru := true  → hepsini dener, sonunda geri alır ve raporu hata iletisi olarak verir.
do $ko98$
declare
  v_asama text := 'A';
  v_kuru boolean := false;
  v_rep constant text := '\m"?public"?\.';
  v_ctx text := 'başlangıç';
  r record; r2 record; v_info record;
  v_def text; v_seq text; v_cfg text; v_new text; v_tok text; v_toks text[];
  v_seqs text[] := '{}';
  c_tab int := 0; c_seq int := 0; c_fn int := 0; c_cfg int := 0; c_view int := 0; c_rls int := 0; c_pol int := 0;
  c_acl int := 0; c_cacl int := 0; c_facl int := 0; c_pub int := 0; c_trg int := 0; c_fk int := 0; c_fix int := 0;
  n1 int; n2 int; n3 int; n4 int; n5 int; n6 int;
  v_rapor text;
begin
  perform set_config('search_path', 'pg_catalog', true);
  perform set_config('check_function_bodies', 'off', true);

  if position('A' in v_asama) > 0 then
    v_ctx := 'şema';
    if exists (select 1 from pg_namespace where nspname = 'ko98') then raise exception 'ko98 zaten var'; end if;
    execute 'create schema ko98';
    execute 'grant usage on schema ko98 to anon, authenticated, service_role';

    -- 1) tablolar (profiles hariç: hesaplar ortak olduğundan public.profiles üzerinden görünüm olacak)
    for r in select c.relname, c.relrowsecurity, c.relforcerowsecurity
             from pg_class c join pg_namespace n on n.oid = c.relnamespace
             where n.nspname = 'public' and c.relkind = 'r' and c.relname <> 'profiles' order by c.relname loop
      v_ctx := 'tablo ' || r.relname;
      execute format('create table ko98.%I (like public.%I including all)', r.relname, r.relname);
      if r.relrowsecurity then execute format('alter table ko98.%I enable row level security', r.relname); c_rls := c_rls + 1; end if;
      if r.relforcerowsecurity then execute format('alter table ko98.%I force row level security', r.relname); end if;
      c_tab := c_tab + 1;
    end loop;

    -- 2) sıralar: public sırasına bağlı varsayılanları ko98'in kendi sırasına çevir
    for r in select c.relname as tbl, a.attname as col, pg_get_expr(d.adbin, d.adrelid) as expr
             from pg_attrdef d join pg_class c on c.oid = d.adrelid join pg_namespace n on n.oid = c.relnamespace
             join pg_attribute a on a.attrelid = d.adrelid and a.attnum = d.adnum
             where n.nspname = 'ko98' and pg_get_expr(d.adbin, d.adrelid) ~ 'nextval\(''public\.'
             order by c.relname, a.attnum loop
      v_ctx := 'sıra ' || r.tbl || '.' || r.col;
      v_seq := substring(r.expr from 'nextval\(''public\.([A-Za-z0-9_]+)''::regclass\)');
      if v_seq is null then raise exception 'sıra adı çözülemedi: %', r.expr; end if;
      if not (v_seq = any (v_seqs)) then
        select format_type(s.seqtypid, null) as typ, s.seqstart, s.seqincrement, s.seqmax, s.seqmin, s.seqcache, s.seqcycle
          into v_info
          from pg_sequence s join pg_class c on c.oid = s.seqrelid join pg_namespace n on n.oid = c.relnamespace
          where n.nspname = 'public' and c.relname = v_seq;
        if v_info.typ is null then raise exception 'public.% sırası bulunamadı', v_seq; end if;
        execute format('create sequence ko98.%I as %s start with %s increment by %s minvalue %s maxvalue %s cache %s %s',
                       v_seq, v_info.typ, v_info.seqstart, v_info.seqincrement, v_info.seqmin, v_info.seqmax, v_info.seqcache,
                       case when v_info.seqcycle then 'cycle' else 'no cycle' end);
        execute format('alter sequence ko98.%I owned by ko98.%I.%I', v_seq, r.tbl, r.col);
        v_seqs := v_seqs || v_seq;
        c_seq := c_seq + 1;
      end if;
      execute format('alter table ko98.%I alter column %I set default nextval(%L::regclass)', r.tbl, r.col, 'ko98.' || v_seq);
    end loop;

    -- 3) fonksiyonlar (gövdedeki "public." → "ko98."; search_path'te public → ko98)
    for r in select p.oid as foid, p.proname, pg_get_function_identity_arguments(p.oid) as args, p.proconfig
             from pg_proc p join pg_namespace n on n.oid = p.pronamespace
             where n.nspname = 'public' and p.prokind = 'f' order by p.proname, p.oid loop
      v_ctx := 'fonksiyon ' || r.proname;
      v_def := regexp_replace(pg_get_functiondef(r.foid), v_rep, 'ko98.', 'gi');
      execute v_def;
      c_fn := c_fn + 1;
      v_cfg := null;
      select substring(c from '^search_path=(.*)$') into v_cfg from unnest(coalesce(r.proconfig, '{}'::text[])) c where c like 'search_path=%' limit 1;
      if v_cfg is null then
        v_new := 'ko98, extensions, pg_temp';
      else
        v_toks := regexp_split_to_array(v_cfg, '\s*,\s*');
        v_new := null;
        foreach v_tok in array v_toks loop
          v_tok := btrim(btrim(v_tok), '"''');
          if v_tok = '' then continue; end if;
          if lower(v_tok) = 'public' then v_tok := 'ko98'; end if;
          v_new := coalesce(v_new || ', ', '') || quote_ident(v_tok);
        end loop;
        if v_new is null then v_new := quote_literal(''); end if;
      end if;
      execute format('alter function ko98.%I(%s) set search_path to %s', r.proname, regexp_replace(r.args, v_rep, 'ko98.', 'gi'), v_new);
      c_cfg := c_cfg + 1;
    end loop;

    -- 4) görünümler
    for r in select c.oid as void, c.relname, c.reloptions from pg_class c join pg_namespace n on n.oid = c.relnamespace
             where n.nspname = 'public' and c.relkind = 'v' order by c.relname loop
      v_ctx := 'görünüm ' || r.relname;
      v_def := regexp_replace(rtrim(pg_get_viewdef(r.void, true), E'; \n\r\t'), v_rep, 'ko98.', 'gi');
      execute format('create view ko98.%I %s as %s', r.relname,
                     case when r.reloptions is not null then 'with (' || array_to_string(r.reloptions, ', ') || ')' else '' end, v_def);
      c_view := c_view + 1;
    end loop;
    v_ctx := 'görünüm profiles';
    execute 'create view ko98.profiles with (security_invoker = true) as select * from public.profiles';
    c_view := c_view + 1;

    -- 5) RLS politikaları
    for r in select c.relname as tbl, p.polname, p.polpermissive, p.polcmd, p.polroles,
                    pg_get_expr(p.polqual, p.polrelid) as qual, pg_get_expr(p.polwithcheck, p.polrelid) as chk
             from pg_policy p join pg_class c on c.oid = p.polrelid join pg_namespace n on n.oid = c.relnamespace
             where n.nspname = 'public' and c.relname <> 'profiles' order by c.relname, p.polname loop
      v_ctx := 'politika ' || r.tbl || '.' || r.polname;
      execute format('create policy %I on ko98.%I as %s for %s to %s %s %s', r.polname, r.tbl,
        case when r.polpermissive then 'permissive' else 'restrictive' end,
        case r.polcmd when 'r' then 'select' when 'a' then 'insert' when 'w' then 'update' when 'd' then 'delete' else 'all' end,
        case when r.polroles = '{0}'::oid[] then 'public' else (select string_agg(quote_ident(x.rolname), ', ') from pg_roles x where x.oid = any (r.polroles)) end,
        case when r.qual is not null then 'using (' || regexp_replace(r.qual, v_rep, 'ko98.', 'gi') || ')' else '' end,
        case when r.chk is not null then 'with check (' || regexp_replace(r.chk, v_rep, 'ko98.', 'gi') || ')' else '' end);
      c_pol := c_pol + 1;
    end loop;

    -- 6) yetkiler: tablo / görünüm / sıra
    for r in select c.relname, c.relkind, x.grantee, x.privilege_type, x.is_grantable
             from pg_class c join pg_namespace n on n.oid = c.relnamespace
             cross join lateral aclexplode(c.relacl) x
             where n.nspname = 'public' and c.relkind in ('r', 'v', 'S') and c.relacl is not null and x.grantee <> c.relowner
               and exists (select 1 from pg_class k join pg_namespace kn on kn.oid = k.relnamespace where kn.nspname = 'ko98' and k.relname = c.relname)
             order by c.relname loop
      v_ctx := 'yetki ' || r.relname;
      execute format('grant %s on %s ko98.%I to %s%s', r.privilege_type,
        case when r.relkind = 'S' then 'sequence' else 'table' end, r.relname,
        case when r.grantee = 0 then 'public' else (select quote_ident(x.rolname) from pg_roles x where x.oid = r.grantee) end,
        case when r.is_grantable then ' with grant option' else '' end);
      c_acl := c_acl + 1;
    end loop;
    -- sütun yetkileri
    for r in select c.relname, a.attname, x.grantee, x.privilege_type, x.is_grantable
             from pg_attribute a join pg_class c on c.oid = a.attrelid join pg_namespace n on n.oid = c.relnamespace
             cross join lateral aclexplode(a.attacl) x
             where n.nspname = 'public' and a.attacl is not null and not a.attisdropped and c.relkind in ('r', 'v')
               and exists (select 1 from pg_class k join pg_namespace kn on kn.oid = k.relnamespace where kn.nspname = 'ko98' and k.relname = c.relname)
             order by c.relname, a.attnum loop
      v_ctx := 'sütun yetkisi ' || r.relname || '.' || r.attname;
      execute format('grant %s (%I) on ko98.%I to %s%s', r.privilege_type, r.attname, r.relname,
        case when r.grantee = 0 then 'public' else (select quote_ident(x.rolname) from pg_roles x where x.oid = r.grantee) end,
        case when r.is_grantable then ' with grant option' else '' end);
      c_cacl := c_cacl + 1;
    end loop;
    -- fonksiyon yetkileri (açıkça ayarlanmış olanlar)
    for r in select p.proname, pg_get_function_identity_arguments(p.oid) as args, p.proacl, p.proowner
             from pg_proc p join pg_namespace n on n.oid = p.pronamespace
             where n.nspname = 'public' and p.prokind = 'f' and p.proacl is not null order by p.proname, p.oid loop
      v_ctx := 'fonksiyon yetkisi ' || r.proname;
      execute format('revoke all on function ko98.%I(%s) from public, anon, authenticated, service_role', r.proname, regexp_replace(r.args, v_rep, 'ko98.', 'gi'));
      for r2 in select x.grantee, x.is_grantable from aclexplode(r.proacl) x where x.grantee <> r.proowner loop
        execute format('grant execute on function ko98.%I(%s) to %s%s', r.proname, regexp_replace(r.args, v_rep, 'ko98.', 'gi'),
          case when r2.grantee = 0 then 'public' else (select quote_ident(x.rolname) from pg_roles x where x.oid = r2.grantee) end,
          case when r2.is_grantable then ' with grant option' else '' end);
      end loop;
      c_facl := c_facl + 1;
    end loop;

    -- 7) canlı yayın (realtime)
    for r in select c.relname, c.relreplident
             from pg_publication_rel pr join pg_publication pu on pu.oid = pr.prpubid
             join pg_class c on c.oid = pr.prrelid join pg_namespace n on n.oid = c.relnamespace
             where pu.pubname = 'supabase_realtime' and n.nspname = 'public' order by c.relname loop
      v_ctx := 'yayın ' || r.relname;
      execute format('alter publication supabase_realtime add table ko98.%I', r.relname);
      if r.relreplident = 'f' then execute format('alter table ko98.%I replica identity full', r.relname); end if;
      c_pub := c_pub + 1;
    end loop;
  end if;

  if position('C' in v_asama) > 0 then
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
  end if;

  -- 11) rapor: ko98'de kalan "public" izleri
  v_ctx := 'rapor';
  select count(*) into n1 from pg_proc p join pg_namespace s on s.oid = p.pronamespace where s.nspname = 'ko98' and p.prosrc ~* '\mpublic\M';
  select count(*) into n2 from pg_proc p join pg_namespace s on s.oid = p.pronamespace
    where s.nspname = 'ko98' and exists (select 1 from unnest(coalesce(p.proconfig, '{}'::text[])) c where c ~* '\mpublic\M');
  select count(*) into n3 from pg_policy pl join pg_class c on c.oid = pl.polrelid join pg_namespace s on s.oid = c.relnamespace
    where s.nspname = 'ko98' and (coalesce(pg_get_expr(pl.polqual, pl.polrelid), '') || coalesce(pg_get_expr(pl.polwithcheck, pl.polrelid), '')) ~* '\mpublic\M';
  select count(*) into n4 from pg_class c join pg_namespace s on s.oid = c.relnamespace
    where s.nspname = 'ko98' and c.relkind = 'v' and pg_get_viewdef(c.oid, true) ~* '\mpublic\.';
  select count(*) into n5 from pg_attrdef d join pg_class c on c.oid = d.adrelid join pg_namespace s on s.oid = c.relnamespace
    where s.nspname = 'ko98' and pg_get_expr(d.adbin, d.adrelid) ~* '\mpublic\M';
  select count(*) into n6 from pg_trigger t join pg_class c on c.oid = t.tgrelid join pg_namespace s on s.oid = c.relnamespace
    where s.nspname = 'ko98' and not t.tgisinternal and pg_get_triggerdef(t.oid) ~* '\mpublic\M';
  v_rapor := json_build_object(
    'olusan', json_build_object('tablo', c_tab, 'rls', c_rls, 'sira', c_seq, 'fonksiyon', c_fn, 'fn_search_path', c_cfg, 'gorunum', c_view,
                               'politika', c_pol, 'yetki_tablo', c_acl, 'yetki_sutun', c_cacl, 'yetki_fn', c_facl, 'yayin', c_pub,
                               'tetik', c_trg, 'yabanci_anahtar', c_fk, 'sira_ayar', c_fix),
    'kalan_public_izi', json_build_object('fn_govde', n1, 'fn_search_path', n2, 'politika', n3, 'gorunum', n4, 'varsayilan', n5, 'tetik', n6),
    'ko98_say', json_build_object(
       'tablo', (select count(*) from pg_class c join pg_namespace s on s.oid = c.relnamespace where s.nspname = 'ko98' and c.relkind = 'r'),
       'sira', (select count(*) from pg_class c join pg_namespace s on s.oid = c.relnamespace where s.nspname = 'ko98' and c.relkind = 'S'),
       'fonksiyon', (select count(*) from pg_proc p join pg_namespace s on s.oid = p.pronamespace where s.nspname = 'ko98'),
       'politika', (select count(*) from pg_policy pl join pg_class c on c.oid = pl.polrelid join pg_namespace s on s.oid = c.relnamespace where s.nspname = 'ko98'),
       'tetik', (select count(*) from pg_trigger t join pg_class c on c.oid = t.tgrelid join pg_namespace s on s.oid = c.relnamespace where s.nspname = 'ko98' and not t.tgisinternal),
       'fk', (select count(*) from pg_constraint k join pg_class c on c.oid = k.conrelid join pg_namespace s on s.oid = c.relnamespace where s.nspname = 'ko98' and k.contype = 'f'),
       'indeks', (select count(*) from pg_class c join pg_namespace s on s.oid = c.relnamespace where s.nspname = 'ko98' and c.relkind = 'i')))::text;

  if v_kuru then
    raise exception using errcode = 'KD001', message = 'KURU DENEME TAMAM (geri alındı): ' || v_rapor;
  end if;
  raise notice '%', v_rapor;
exception
  when sqlstate 'KD001' then raise;
  when others then raise exception 'HATA [%]: %', v_ctx, sqlerrm;
end
$ko98$;
