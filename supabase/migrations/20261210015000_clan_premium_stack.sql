-- Clan Premium bonusu kişisel premium'un ÜSTÜNE eklenir (üst üste biner): EXP +%30, Noah +%100, NP +12 (yalnız karakterin klanı premiumluysa).
-- _premium_modu yine yalnız kişisel premium'u döndürür (tamir indirimi vb. klandan gelmez).
create or replace function public._premium_modu(p_owner uuid) returns text
language sql stable security definer set search_path to 'public' as $$
  select s.active_type from account_premium_settings s
  join account_premium p on p.owner = s.owner and p.premium_type = s.active_type and p.expires_at > now()
  where s.owner = p_owner
$$;

create or replace function public._klan_prem(p_klan bigint, p_tur text) returns int
language sql stable security definer set search_path to 'public' as $$
  select case when exists (select 1 from klanlar k where k.id = p_klan and k.premium_bitis > now())
    then case p_tur when 'exp' then 30 when 'noah' then 100 when 'np' then 12 else 0 end else 0 end
$$;

do $$
declare f text; d text; n text;
begin
  foreach f in array array['_mob_hit', '_pvp_oldurme', 'bot_pvp_attack'] loop
    select pg_get_functiondef(p.oid) into d from pg_proc p join pg_namespace s on s.oid = p.pronamespace where s.nspname = 'public' and p.proname = f;
    n := regexp_replace(d, '_premium_exp_yuzde\((\w+)\.owner,\s*(\w+)\.level\)', '_premium_exp_yuzde(\1.owner,\2.level) + _klan_prem(\1.klan_id, ''exp'')', 'g');
    n := regexp_replace(n, '_premium_noah_yuzde\((\w+)\.owner\)', '_premium_noah_yuzde(\1.owner) + _klan_prem(\1.klan_id, ''noah'')', 'g');
    n := regexp_replace(n, '_premium_np_ek\((\w+)\.owner\)', '_premium_np_ek(\1.owner) + _klan_prem(\1.klan_id, ''np'')', 'g');
    if n = d then raise exception '% eşleşmedi', f; end if;
    execute n;
  end loop;
end $$;
