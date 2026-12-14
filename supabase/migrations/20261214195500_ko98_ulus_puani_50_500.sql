-- 1299 dünyası (ko98): savaş bölgelerine (Ronark Land) giriş için en az 50 ulus puanı; yeni açılan her karakter 500 ulus puanıyla başlar.
alter table ko98.characters alter column ulus_puani set default 500;
do $$
declare d text;
begin
  d := pg_get_functiondef('ko98.warp_git(bigint,text,real,real)'::regprocedure);
  if position('_savas_bolgesi(hz_zone) and coalesce(c.ulus_puani, 0) <= 0 then' in d) = 0 then raise exception 'warp_git beklenen metni içermiyor'; end if;
  d := replace(d, '_savas_bolgesi(hz_zone) and coalesce(c.ulus_puani, 0) <= 0 then', '_savas_bolgesi(hz_zone) and coalesce(c.ulus_puani, 0) < 50 then');
  d := replace(d, $a$'You need National Points to enter %s. You can buy National Points from the NP Merchant.'$a$, $a$'You need at least 50 National Points to enter %s. You can buy National Points from the NP Merchant.'$a$);
  execute d;
end $$;
