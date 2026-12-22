-- (k219) Ronark Land (freezone_b): öldürülen her mobtan, normal droplara EK olarak %3 şansla Blessed Upgrade Scroll (379021000).
--   _mob_hit ve sv_mob_hit'in drop bölümüne tek satır eklenir; tekrar çalıştırmak zararsız (zaten ekliyse atlanır).
do $$
declare f record; d text; y text;
  eski constant text := E'    end loop;\n    if jsonb_array_length(drops) > 0 or v_gold > 0 then';
  yeni constant text := E'    end loop;\n    if i.zone = ''freezone_b'' and random() < 0.03 then drops := drops || jsonb_build_object(''num'', 379021000, ''name'', ''Blessed Upgrade Scroll'', ''count'', 1); end if;   /* k219 Ronark ekstra drop */\n    if jsonb_array_length(drops) > 0 or v_gold > 0 then';
begin
  for f in select p.oid from pg_proc p join pg_namespace s on s.oid = p.pronamespace where s.nspname = 'ko98' and p.proname in ('_mob_hit', 'sv_mob_hit') loop
    d := pg_get_functiondef(f.oid);
    if position('k219 Ronark ekstra drop' in d) > 0 then raise notice 'zaten ekli: %', f.oid::regprocedure; continue; end if;
    y := replace(d, eski, yeni);
    if y = d then raise notice 'BULUNAMADI (değişmedi): %', f.oid::regprocedure; else execute y; raise notice 'eklendi: %', f.oid::regprocedure; end if;
  end loop;
end $$;
