-- (15.12) Bronze / Gold / Platinum Premium: orijinal KO özellikleri (EXP, Noah, NP/kill); PUS'tan KC ile 30 gün (üst üste en fazla 90 gün)
-- Fiyatlar: Bronze 1000, Gold 2000, Platinum 3000 KC. Platinum hediyesi: Trina's Piece (700002000).
-- Gold Noah +%50 ve Platinum EXP 51+ için +%100 yaklaşık/yayımlanan değerlerdir. Tamir -%50 mevcut "herhangi bir premium" kuralından gelir.
insert into ko98.fn_yedek (fn, tanim)
select p.proname, pg_get_functiondef(p.oid) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'ko98' and p.proname in ('_premium_exp_yuzde', '_premium_noah_yuzde', '_premium_np_ek', 'premium_durum', 'premium_mod_degistir');

alter table ko98.account_premium drop constraint account_premium_premium_type_check;
alter table ko98.account_premium add constraint account_premium_premium_type_check check (premium_type = any (array['exp','disc','war','bronze','gold','platinum']));
alter table ko98.account_premium_settings drop constraint account_premium_settings_active_type_check;
alter table ko98.account_premium_settings add constraint account_premium_settings_active_type_check check (active_type = any (array['exp','disc','war','bronze','gold','platinum']));

create or replace function ko98._premium_exp_yuzde(p_owner uuid, p_level integer) returns integer
language plpgsql stable security definer set search_path to 'ko98' as $$
declare m text := _premium_modu(p_owner);
begin
  if m = 'exp' then return case when p_level <= 50 then 400 when p_level <= 60 then 300 when p_level <= 70 then 200 else 120 end;
  elsif m = 'disc' then return 30;
  elsif m = 'war' then return 100;
  elsif m = 'bronze' then return 20;
  elsif m = 'gold' then return 30;
  elsif m = 'platinum' then return case when p_level <= 50 then 400 else 100 end;
  end if;
  return 0;
end $$;
create or replace function ko98._premium_noah_yuzde(p_owner uuid) returns integer
language sql stable security definer set search_path to 'ko98' as $$
  select case _premium_modu(p_owner) when 'exp' then 100 when 'disc' then 100 when 'war' then 30 when 'gold' then 50 when 'platinum' then 100 else 0 end
$$;
create or replace function ko98._premium_np_ek(p_owner uuid) returns integer
language sql stable security definer set search_path to 'ko98' as $$
  select case _premium_modu(p_owner) when 'exp' then 12 when 'disc' then 12 when 'war' then 15 when 'bronze' then 2 when 'gold' then 5 when 'platinum' then 5 else 0 end
$$;

create or replace function ko98.premium_durum(p_char bigint) returns jsonb
language plpgsql security definer set search_path to 'ko98' as $$
declare c characters; aktif text; r jsonb;
begin
  c := _own(p_char);
  select active_type into aktif from account_premium_settings where owner = c.owner;
  select jsonb_build_object(
    'active', coalesce(aktif, 'exp'),
    'exp', (select expires_at from account_premium where owner = c.owner and premium_type = 'exp' and expires_at > now()),
    'disc', (select expires_at from account_premium where owner = c.owner and premium_type = 'disc' and expires_at > now()),
    'war', (select expires_at from account_premium where owner = c.owner and premium_type = 'war' and expires_at > now()),
    'bronze', (select expires_at from account_premium where owner = c.owner and premium_type = 'bronze' and expires_at > now()),
    'gold', (select expires_at from account_premium where owner = c.owner and premium_type = 'gold' and expires_at > now()),
    'platinum', (select expires_at from account_premium where owner = c.owner and premium_type = 'platinum' and expires_at > now()),
    'clan', (select k.premium_bitis from klanlar k where k.id = c.klan_id and k.premium_bitis > now())
  ) into r;
  return coalesce(r, '{}'::jsonb);
end $$;

create or replace function ko98.premium_mod_degistir(p_char bigint, p_type text) returns jsonb
language plpgsql security definer set search_path to 'ko98' as $$
declare c characters; bitis timestamptz;
begin
  c := _own(p_char);
  if p_type not in ('exp', 'disc', 'war', 'bronze', 'gold', 'platinum') then return jsonb_build_object('ok', false, 'reason', 'Geçersiz Premium modu.'); end if;
  select expires_at into bitis from account_premium where owner = c.owner and premium_type = p_type;
  if bitis is null or bitis <= now() then return jsonb_build_object('ok', false, 'reason', 'Bu Premium türünün aktif süresi bulunmuyor.'); end if;
  insert into account_premium_settings(owner, active_type, updated_at) values (c.owner, p_type, now())
    on conflict (owner) do update set active_type = excluded.active_type, updated_at = now();
  return jsonb_build_object('ok', true, 'active', p_type, 'expires_at', bitis);
end $$;

create or replace function ko98.premium_satin_al(p_char bigint, p_tip text) returns jsonb
language plpgsql security definer set search_path to 'ko98' as $$
declare c characters; fiyat int; mevcut timestamptz; taban timestamptz; yeni timestamptz; ad text; bos int;
begin
  c := _own(p_char);
  select * into c from characters where id = c.id for update;
  fiyat := case p_tip when 'bronze' then 1000 when 'gold' then 2000 when 'platinum' then 3000 end;
  if fiyat is null then return jsonb_build_object('ok', false, 'mesaj', 'Geçersiz Premium türü.'); end if;
  ad := initcap(p_tip) || ' Premium';
  if coalesce(c.cash, 0) < fiyat then return jsonb_build_object('ok', false, 'mesaj', format('Yeterli Knight Cash yok. Gereken: %s KC', fiyat)); end if;
  select expires_at into mevcut from account_premium where owner = c.owner and premium_type = p_tip;
  taban := case when mevcut is not null and mevcut > now() then mevcut else now() end;
  yeni := taban + interval '30 days';
  if yeni > now() + interval '90 days' then return jsonb_build_object('ok', false, 'mesaj', ad || ' süresi en fazla 90 güne kadar eklenebilir.'); end if;
  if p_tip = 'platinum' then
    select count(*) into bos from generate_series(14, 41) g where not exists (select 1 from inventory v where v.char_id = c.id and v.slot = g);
    if bos < 1 then return jsonb_build_object('ok', false, 'mesaj', 'Hediye eşya için çantanda yer yok.'); end if;
  end if;
  insert into account_premium(owner, premium_type, starts_at, expires_at, updated_at) values (c.owner, p_tip, now(), yeni, now())
    on conflict (owner, premium_type) do update set expires_at = excluded.expires_at, updated_at = now(),
      starts_at = case when account_premium.expires_at > now() then account_premium.starts_at else now() end;
  if _premium_modu(c.owner) is null then
    insert into account_premium_settings(owner, active_type, updated_at) values (c.owner, p_tip, now())
      on conflict (owner) do update set active_type = excluded.active_type, updated_at = now();
  end if;
  if p_tip = 'platinum' then perform _esya_ekle(c.id, 700002000, 1); end if;
  update characters set cash = cash - fiyat where id = c.id returning * into c;
  return jsonb_build_object('ok', true, 'ad', ad, 'harcanan', fiyat, 'cash', c.cash, 'bitis', yeni);
end $$;
revoke all on function ko98.premium_satin_al(bigint, text) from public, anon;
grant execute on function ko98.premium_satin_al(bigint, text) to authenticated;
