-- ASGARD account-level KO/PUS Premium system
create table if not exists public.account_premium (
  owner uuid not null references auth.users(id) on delete cascade,
  premium_type text not null check (premium_type in ('exp','disc','war')),
  starts_at timestamptz not null default now(),
  expires_at timestamptz not null,
  updated_at timestamptz not null default now(),
  primary key (owner, premium_type),
  check (expires_at > starts_at)
);
create table if not exists public.account_premium_settings (
  owner uuid primary key references auth.users(id) on delete cascade,
  active_type text not null default 'exp' check (active_type in ('exp','disc','war')),
  updated_at timestamptz not null default now()
);
alter table public.account_premium enable row level security;
alter table public.account_premium_settings enable row level security;
revoke all on public.account_premium from anon, authenticated;
revoke all on public.account_premium_settings from anon, authenticated;

create or replace function public.premium_durum(p_char bigint)
returns jsonb language plpgsql security definer set search_path=public as $$
declare c characters; aktif text; r jsonb;
begin
  c := _own(p_char);
  select active_type into aktif from account_premium_settings where owner=c.owner;
  select jsonb_build_object(
    'active', coalesce(aktif,'exp'),
    'exp', (select expires_at from account_premium where owner=c.owner and premium_type='exp' and expires_at>now()),
    'disc', (select expires_at from account_premium where owner=c.owner and premium_type='disc' and expires_at>now()),
    'war', (select expires_at from account_premium where owner=c.owner and premium_type='war' and expires_at>now())
  ) into r;
  return coalesce(r,'{}'::jsonb);
end $$;

create or replace function public.premium_mod_degistir(p_char bigint, p_type text)
returns jsonb language plpgsql security definer set search_path=public as $$
declare c characters; bitis timestamptz;
begin
  c := _own(p_char);
  if p_type not in ('exp','disc','war') then return jsonb_build_object('ok',false,'reason','Geçersiz Premium modu.'); end if;
  select expires_at into bitis from account_premium where owner=c.owner and premium_type=p_type;
  if bitis is null or bitis<=now() then return jsonb_build_object('ok',false,'reason','Bu Premium türünün aktif süresi bulunmuyor.'); end if;
  insert into account_premium_settings(owner,active_type,updated_at) values(c.owner,p_type,now())
    on conflict(owner) do update set active_type=excluded.active_type,updated_at=now();
  return jsonb_build_object('ok',true,'active',p_type,'expires_at',bitis);
end $$;

create or replace function public.premium_etkinlestir(p_char bigint, p_slot integer)
returns jsonb language plpgsql security definer set search_path=public as $$
declare c characters; v inventory; t text; gun integer:=30; son timestamptz; yeni timestamptz; num integer;
begin
  c := _own(p_char);
  if c.dead then return jsonb_build_object('ok',false,'reason','Ölüyken Premium etkinleştirilemez.'); end if;
  if not _npc_yakin(c,29056) then return jsonb_build_object('ok',false,'reason','Premium yalnızca Moradon [Vendor] Kayra yanında etkinleştirilebilir.'); end if;
  select * into v from inventory where char_id=c.id and slot=p_slot for update;
  if v.char_id is null then return jsonb_build_object('ok',false,'reason','Eşya bulunamadı.'); end if;
  num:=v.item_num;
  t:=case when num in (399282000,399282686,998020000,998020717,811800000,811800672,811034000) then 'exp'
          when num in (399281000,399281685) then 'disc'
          when num in (399292000,399292764,900757000,900757874,914012000,914012673,811036000,1113335000,1113335112) then 'war'
          when num in (399295000,399295859) then 'switch' else null end;
  if t is null then return jsonb_build_object('ok',false,'reason','Bu eşya Kayra üzerinden etkinleştirilemez.'); end if;
  if num in (998020000,998020717,914012000,914012673) then gun:=1;
  elsif num in (811800000,811800672,811034000,811036000,1113335000,1113335112) then gun:=7;
  elsif num=900757874 then gun:=15; end if;
  if t='switch' then
    foreach t in array array['exp','disc','war'] loop
      select expires_at into son from account_premium where owner=c.owner and premium_type=t for update;
      yeni:=greatest(coalesce(son,now()),now()) + make_interval(days=>gun);
      insert into account_premium(owner,premium_type,starts_at,expires_at,updated_at)
      values(c.owner,t,now(),yeni,now())
      on conflict(owner,premium_type) do update set expires_at=excluded.expires_at,updated_at=now();
    end loop;
    insert into account_premium_settings(owner,active_type,updated_at) values(c.owner,'exp',now())
      on conflict(owner) do nothing;
  else
    select expires_at into son from account_premium where owner=c.owner and premium_type=t for update;
    yeni:=greatest(coalesce(son,now()),now()) + make_interval(days=>gun);
    insert into account_premium(owner,premium_type,starts_at,expires_at,updated_at)
    values(c.owner,t,now(),yeni,now())
    on conflict(owner,premium_type) do update set expires_at=excluded.expires_at,updated_at=now();
    insert into account_premium_settings(owner,active_type,updated_at) values(c.owner,t,now())
      on conflict(owner) do update set active_type=excluded.active_type,updated_at=now();
  end if;
  if coalesce(v.count,1)>1 then update inventory set count=count-1 where char_id=c.id and slot=p_slot;
  else delete from inventory where char_id=c.id and slot=p_slot; end if;
  return jsonb_build_object('ok',true,'premium',case when num in (399295000,399295859) then 'switch' else
    case when num in (399282000,399282686,998020000,998020717,811800000,811800672,811034000) then 'exp'
         when num in (399281000,399281685) then 'disc' else 'war' end end,'days',gun);
end $$;

grant execute on function public.premium_durum(bigint) to authenticated;
grant execute on function public.premium_mod_degistir(bigint,text) to authenticated;
grant execute on function public.premium_etkinlestir(bigint,integer) to authenticated;

-- KO/PUS Premium bonuses are evaluated server-side from the account's active mode.
create or replace function public._premium_modu(p_owner uuid)
returns text language sql stable security definer set search_path=public as $$
  select s.active_type
  from account_premium_settings s
  join account_premium p on p.owner=s.owner and p.premium_type=s.active_type and p.expires_at>now()
  where s.owner=p_owner
$$;
create or replace function public._premium_exp_yuzde(p_owner uuid,p_level integer)
returns integer language plpgsql stable security definer set search_path=public as $$
declare m text := _premium_modu(p_owner);
begin
  if m='exp' then
    return case when p_level<=50 then 400 when p_level<=60 then 300 when p_level<=70 then 200 else 120 end;
  elsif m='disc' then return 30;
  elsif m='war' then return 100;
  end if;
  return 0;
end $$;
create or replace function public._premium_noah_yuzde(p_owner uuid)
returns integer language sql stable security definer set search_path=public as $$
  select case _premium_modu(p_owner) when 'exp' then 100 when 'disc' then 100 when 'war' then 30 else 0 end
$$;
create or replace function public._premium_np_ek(p_owner uuid)
returns integer language sql stable security definer set search_path=public as $$
  select case _premium_modu(p_owner) when 'exp' then 12 when 'disc' then 12 when 'war' then 15 else 0 end
$$;

-- Preserve the existing combat implementation and inject Premium multipliers.
do $$
declare d text;
begin
  select pg_get_functiondef('public._mob_hit(bigint,bigint,real,real,real,real,numeric,numeric,numeric,boolean,boolean)'::regprocedure) into d;
  d := replace(d,
    'floor(m.exp::numeric * (100 + coalesce((c.ability->''kostum''->>''exp_yuzde'')::int, 0)) / 100.0 * (100 + _kral_exp(c.nation)) / 100.0 * (100 + _etkinlik_oran(''exp'', c.server_id)) / 100.0 * (100 + _logos_ek(c.buffs, ''exp_yuzde'')) / 100.0)',
    'floor(m.exp::numeric * (100 + coalesce((c.ability->''kostum''->>''exp_yuzde'')::int, 0)) / 100.0 * (100 + _premium_exp_yuzde(c.owner,c.level)) / 100.0 * (100 + _kral_exp(c.nation)) / 100.0 * (100 + _etkinlik_oran(''exp'', c.server_id)) / 100.0 * (100 + _logos_ek(c.buffs, ''exp_yuzde'')) / 100.0)');
  d := replace(d,
    '(100 + coalesce((c.ability->''kostum''->>''noah_yuzde'')::int, 0)) / 100.0 * (100 + _etkinlik_oran(''noah'', c.server_id))',
    '(100 + coalesce((c.ability->''kostum''->>''noah_yuzde'')::int, 0)) / 100.0 * (100 + _premium_noah_yuzde(c.owner)) / 100.0 * (100 + _etkinlik_oran(''noah'', c.server_id))');
  d := replace(d,
    'random() * 100 < md.chance + _kral_drop(c.nation)',
    'random() * 100 < least(100, md.chance * case when _premium_modu(c.owner) = ''disc'' then 1.15 else 1 end + _kral_drop(c.nation))');
  if d not like '%_premium_exp_yuzde(c.owner,c.level)%' then raise exception 'Premium EXP injection anchor missing in _mob_hit'; end if;
  if d not like '%_premium_noah_yuzde(c.owner)%' then raise exception 'Premium Noah injection anchor missing in _mob_hit'; end if;
  if d not like '%_premium_modu(c.owner)%' then raise exception 'Premium drop injection anchor missing in _mob_hit'; end if;
  execute d;
end $$;

-- Add the active Premium's KO NP bonus without replacing the base LoyaltyChange formula.
do $$
declare d text;
begin
  select pg_get_functiondef('public._pvp_oldurme(bigint,characters)'::regprocedure) into d;
  d := replace(d,
    'kazanc := floor(kazanc * (100 + _etkinlik_oran(''np'', k.server_id)) / 100.0) + _logos_ek(k.buffs, ''np_ek'')::int;',
    'kazanc := floor(kazanc * (100 + _etkinlik_oran(''np'', k.server_id)) / 100.0) + _logos_ek(k.buffs, ''np_ek'')::int + _premium_np_ek(k.owner);');
  if d not like '%_premium_np_ek(k.owner)%' then raise exception 'Premium NP injection anchor missing in _pvp_oldurme'; end if;
  execute d;
end $$;

revoke all on function public._premium_modu(uuid) from public, anon, authenticated;
revoke all on function public._premium_exp_yuzde(uuid,integer) from public, anon, authenticated;
revoke all on function public._premium_noah_yuzde(uuid) from public, anon, authenticated;
revoke all on function public._premium_np_ek(uuid) from public, anon, authenticated;

-- Keep existing character info and rested-EXP paths consistent with account-wide Premium.
do $$
declare d text;
begin
  select pg_get_functiondef('public.oyuncu_bilgi(bigint,bigint)'::regprocedure) into d;
  d := replace(d, 'coalesce(h.premium_bitis > now(), false)', '(_premium_modu(h.owner) is not null)');
  if d not like '%_premium_modu(h.owner)%' then raise exception 'Premium status injection anchor missing in oyuncu_bilgi'; end if;
  execute d;
end $$;
do $$
declare d text;
begin
  select pg_get_functiondef('public.dinlen_tick(bigint)'::regprocedure) into d;
  d := replace(d, 'prem := c.premium_bitis is not null and c.premium_bitis > now();', 'prem := _premium_modu(c.owner) is not null;');
  if d not like '%prem := _premium_modu(c.owner)%' then raise exception 'Premium rest-EXP injection anchor missing in dinlen_tick'; end if;
  execute d;
end $$;


-- KO/PUS DISC: NPC sale value is 150%; all active EXP/DISC/WAR modes receive 50% repair discount.
-- Death EXP loss: EXP Premium caps loss at 1%; DISC/WAR cap it at 2.5%, preserving safer-zone rules.
do $$
declare d text;
begin
  select pg_get_functiondef('public.shop_sell(bigint,integer,integer,integer)'::regprocedure) into d;
  d := replace(d,
    '  tutar := birim * n;',
    '  tutar := birim * n;' || E'\n' ||
    '  if _premium_modu(c.owner) is not null then tutar := floor(tutar * 1.5); end if;');
  if d not like '%floor(tutar * 1.5)%' then raise exception 'DISC NPC sale-price injection anchor missing in shop_sell'; end if;
  execute d;
end $$;

do $$
declare d text;
begin
  select pg_get_functiondef('public.npc_repair(bigint,integer,boolean)'::regprocedure) into d;
  d := replace(d,
    '  if adet = 0 then',
    '  if _premium_modu(c.owner) is not null then tutar := ceil(tutar * 0.5); end if;' || E'\n' ||
    '  if adet = 0 then');
  if d not like '%ceil(tutar * 0.5)%' then raise exception 'Premium repair discount injection anchor missing in npc_repair'; end if;
  execute d;
end $$;

do $$
declare d text;
begin
  select pg_get_functiondef('public.npc_repair_slot(bigint,integer,integer)'::regprocedure) into d;
  d := replace(d,
    '  if c.gold < tutar then',
    '  if _premium_modu(c.owner) is not null then tutar := ceil(tutar * 0.5); end if;' || E'\n' ||
    '  if c.gold < tutar then');
  if d not like '%ceil(tutar * 0.5)%' then raise exception 'Premium repair-slot discount injection anchor missing in npc_repair_slot'; end if;
  execute d;
end $$;

do $$
declare d text;
begin
  select pg_get_functiondef('public._karakter_seviye_kural()'::regprocedure) into d;
  d := replace(d,
    'kayip := coalesce(need, 0) / (CASE WHEN tur = ''muhafiz'' OR (NEW.nation = 1 AND NEW.zone = ''elmo2004'') OR (NEW.nation = 2 AND NEW.zone = ''karus2004'') THEN 100 ELSE 20 END);',
    'kayip := coalesce(need, 0) / greatest(' ||
      '(CASE WHEN tur = ''muhafiz'' OR (NEW.nation = 1 AND NEW.zone = ''elmo2004'') OR (NEW.nation = 2 AND NEW.zone = ''karus2004'') THEN 100 ELSE 20 END), ' ||
      '(CASE _premium_modu(NEW.owner) WHEN ''exp'' THEN 100 WHEN ''disc'' THEN 40 WHEN ''war'' THEN 40 ELSE 20 END));');
  if d not like '%CASE _premium_modu(NEW.owner)%' then raise exception 'Premium death EXP-loss injection anchor missing in _karakter_seviye_kural'; end if;
  execute d;
end $$;

revoke all on function public.premium_durum(bigint) from public, anon;
revoke all on function public.premium_mod_degistir(bigint,text) from public, anon;
revoke all on function public.premium_etkinlestir(bigint,integer) from public, anon;
revoke all on function public._premium_modu(uuid) from public, anon;
revoke all on function public._premium_exp_yuzde(uuid,integer) from public, anon;
revoke all on function public._premium_noah_yuzde(uuid) from public, anon;
revoke all on function public._premium_np_ek(uuid) from public, anon;
