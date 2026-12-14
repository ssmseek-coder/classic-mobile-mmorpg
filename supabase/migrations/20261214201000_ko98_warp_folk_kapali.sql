-- 1299: Moradon kapısında Folk Village de kapalı (Ardream ve Ronark Land Base gibi); açık olanlar: kendi kalesi ve Ronark Land.
do $$
declare d text;
begin
  d := pg_get_functiondef('ko98.warp_git(bigint,text,real,real)'::regprocedure);
  if position($a$if p_hedef in ('ardream', 'ronarkbase') and not gm then$a$ in d) = 0 then raise exception 'warp_git beklenen metni içermiyor'; end if;
  d := replace(d, $a$if p_hedef in ('ardream', 'ronarkbase') and not gm then$a$, $a$if p_hedef in ('ardream', 'ronarkbase', 'folk') and not gm then$a$);
  execute d;
end $$;
