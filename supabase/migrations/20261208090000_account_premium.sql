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
