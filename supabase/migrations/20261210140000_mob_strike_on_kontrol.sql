-- mob_strike: reddedilecek istekler (ölü / koruma / mob bekleme süresi / uzak bölge) karakter satırını KİLİTLEMEDEN dönsün.
-- Mob her 1.4 sn'de bir vurabilir; fazlası 'bekle' ile reddediliyordu ama önce characters satırını FOR UPDATE kilitliyordu → konum kaydı,
-- yetenek ve diğer çağrılar sırada bekliyordu (kilit sıkışması). Kilit artık yalnız gerçekten hasar işlenecekse alınır (kilit sırası aynı: karakter → mob).
do $$
declare d text; n text;
begin
  d := pg_get_functiondef('public.mob_strike(bigint,bigint)'::regprocedure);
  n := replace(d, 'select * into c from characters where id = p_char and owner = auth.uid() for update;',
$b$select * into c from characters where id = p_char and owner = auth.uid();   -- kilitsiz ön kontrol
  if c.id is null or c.dead then return jsonb_build_object('ok', false); end if;
  if c.koruma_bitis > now() then return jsonb_build_object('ok', false, 'reason', 'koruma'); end if;
  select * into i from mob_instances where id = p_mob;
  if i.id is null or i.dead_until is not null and i.dead_until > now() or i.zone <> c.zone then return jsonb_build_object('ok', false); end if;
  if i.last_hit_at is not null and now() - i.last_hit_at < interval '1400 milliseconds' then return jsonb_build_object('ok', false, 'reason', 'bekle'); end if;
  select * into c from characters where id = p_char and owner = auth.uid() for update;$b$);
  if n = d then raise exception 'mob_strike eşleşmedi'; end if;
  execute n;
end $$;
