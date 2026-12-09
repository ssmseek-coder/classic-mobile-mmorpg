-- Clan Premium (399300914): Kayra yanında çift tık → klana 30 gün; klan üyelerine (kişisel premium'u yoksa) DISC düzeyi bonus (exp %30, noah %100, NP +12).
-- Yalnız klan lideri / yardımcısı (rütbe 1, 2) kırabilir. Süre klanlar.premium_bitis'te; üst üste kırılırsa uzar.
alter table public.klanlar add column if not exists premium_bitis timestamptz;

create or replace function public._premium_modu(p_owner uuid) returns text
language sql stable security definer set search_path to 'public' as $$
  select coalesce(
    (select s.active_type from account_premium_settings s
      join account_premium p on p.owner = s.owner and p.premium_type = s.active_type and p.expires_at > now()
      where s.owner = p_owner),
    (select 'disc' from characters ch join klanlar k on k.id = ch.klan_id
      where ch.owner = p_owner and k.premium_bitis > now() limit 1))
$$;

do $$
declare d text; n text;
begin
  d := pg_get_functiondef('public.premium_etkinlestir(bigint,integer)'::regprocedure);
  n := replace(d, 't:=case when num in (399282000',
    $b$if num = 399300914 then
    if c.klan_id is null then return jsonb_build_object('ok', false, 'reason', 'You must be in a clan to activate Clan Premium.'); end if;
    if c.klan_rutbe is null or c.klan_rutbe not in (1, 2) then return jsonb_build_object('ok', false, 'reason', 'Only the clan leader or an assistant can activate Clan Premium.'); end if;
    select premium_bitis into son from klanlar where id = c.klan_id for update;
    yeni := greatest(coalesce(son, now()), now()) + make_interval(days => 30);
    update klanlar set premium_bitis = yeni where id = c.klan_id;
    if coalesce(v.count, 1) > 1 then update inventory set count = count - 1 where char_id = c.id and slot = p_slot;
    else delete from inventory where char_id = c.id and slot = p_slot; end if;
    return jsonb_build_object('ok', true, 'premium', 'clan', 'days', 30);
  end if;
  t:=case when num in (399282000$b$);
  if n = d then raise exception 'premium_etkinlestir eşleşmedi'; end if;
  execute n;

  d := pg_get_functiondef('public.premium_durum(bigint)'::regprocedure);
  n := replace(d, $q$'war', (select expires_at from account_premium where owner=c.owner and premium_type='war' and expires_at>now())$q$,
    $q$'war', (select expires_at from account_premium where owner=c.owner and premium_type='war' and expires_at>now()),
      'clan', (select k.premium_bitis from klanlar k where k.id = c.klan_id and k.premium_bitis > now())$q$);
  if n = d then raise exception 'premium_durum eşleşmedi'; end if;
  execute n;
end $$;
