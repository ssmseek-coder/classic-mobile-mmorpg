-- 1299 dünyası (ko98) Moradon kapısı: Ardream ve Ronark Land Base kapalı; Ronark Land (freezone_b) açık, kendi ulusunun noktasına.
do $$
declare d text;
begin
  d := pg_get_functiondef('ko98.warp_git(bigint,text,real,real)'::regprocedure);
  if position('''geçersiz hedef''' in d) = 0 then raise exception 'warp_git beklenen metni içermiyor'; end if;
  d := replace(d, $a$  else raise exception 'geçersiz hedef'; end if;$a$,
$b$  elsif p_hedef = 'ronark' then ucret := 0; ad := 'Ronark Land'; hz_zone := 'freezone_b'; smin := 60; smax := 83;
    select n.x, n.z into hx, hz from _ulus_noktasi('freezone_b', c.nation) n;
  else raise exception 'geçersiz hedef'; end if;
  if p_hedef in ('ardream', 'ronarkbase') and not gm then return jsonb_build_object('ok', false, 'mesaj', ad || ' is currently closed.'); end if;$b$);
  execute d;
end $$;
