-- (k253) Stat sıfırlama: Platinum Premium sahibi (süresi bitmemiş) için ücretsiz; diğerleri KO ücret tablosu (reset_ucret.restat, seviyeye göre Noah).
--   Yetenek sıfırlamayla aynı kural. Karakter penceresindeki "Reset Stat" düğmesi stat_reset_bilgi ile ücreti gösterir.
set search_path to ko98;
do $$
declare d text; y text;
begin
  d := pg_get_functiondef('ko98.stat_reset(bigint)'::regprocedure);
  if position('k253 platinum' in d) > 0 then raise notice 'zaten uygulanmış'; return; end if;
  y := replace(d, E'  ucret := coalesce(ucret, 0);\n',
    E'  ucret := coalesce(ucret, 0);\n'
    || E'  if exists (select 1 from account_premium p where p.owner = c.owner and p.premium_type = ''platinum'' and p.expires_at > now()) then ucret := 0; end if;   /* k253 platinum: ücretsiz */\n');
  if y = d then raise exception 'stat_reset ücret satırı bulunamadı (değişiklik yapılmadı)'; end if;
  execute y; raise notice 'stat_reset: Platinum ücretsiz';
end $$;

create or replace function ko98.stat_reset_bilgi(p_char bigint) returns jsonb language plpgsql stable security definer set search_path to 'ko98' as $$
declare c characters; u bigint; p boolean;
begin
  c := _own(p_char);
  select restat into u from reset_ucret where level = least(c.level, 80);
  p := exists (select 1 from account_premium a where a.owner = c.owner and a.premium_type = 'platinum' and a.expires_at > now());
  return jsonb_build_object('level', c.level, 'ucret', case when p then 0 else coalesce(u, 0) end, 'normal', coalesce(u, 0), 'platinum', p, 'gold', c.gold);
end $$;
revoke all on function ko98.stat_reset_bilgi(bigint) from public, anon;
grant execute on function ko98.stat_reset_bilgi(bigint) to authenticated;
select 'stat sıfırlama: Platinum ücretsiz, bilgi fonksiyonu hazır';
