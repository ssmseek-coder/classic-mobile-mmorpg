-- ASGARD — Knight Cash satın alma (iyzico Checkout Form). Ödeme onayı yalnız oyun sunucusundan (service_role) gelir:
--   site → oyun sunucusu /odeme/baslat → kc_siparis_olustur (oyuncunun kendi oturumuyla) → iyzico ödeme sayfası
--   iyzico → oyun sunucusu /odeme/donus → iyzico'dan sonuç sorgulanır → kc_siparis_onayla → karakterin KC'si artar (tek sefer)
create table if not exists ko98.kc_paket (
  id smallint primary key, kc integer not null check (kc > 0), fiyat numeric(10,2) not null check (fiyat > 0), aktif boolean not null default true, sira smallint not null default 0);
insert into ko98.kc_paket (id, kc, fiyat, sira) values (1, 500, 200, 1), (2, 1000, 399, 2), (3, 2000, 750, 3), (4, 5000, 1000, 4), (5, 10000, 1950, 5)
  on conflict (id) do update set kc = excluded.kc, fiyat = excluded.fiyat, sira = excluded.sira;
alter table ko98.kc_paket enable row level security;
drop policy if exists kc_paket_oku on ko98.kc_paket;
create policy kc_paket_oku on ko98.kc_paket for select using (aktif);
grant select on ko98.kc_paket to anon, authenticated;

create table if not exists ko98.kc_siparis (
  id bigserial primary key,
  owner uuid not null,
  char_id bigint not null references ko98.characters(id) on delete restrict,
  paket smallint not null references ko98.kc_paket(id),
  kc integer not null, tutar numeric(10,2) not null,
  durum text not null default 'bekliyor' check (durum in ('bekliyor', 'odendi', 'hata', 'iptal')),
  token text, odeme_id text, hata text,
  created_at timestamptz not null default now(), odendi_at timestamptz);
create index if not exists kc_siparis_owner on ko98.kc_siparis (owner, created_at desc);
alter table ko98.kc_siparis enable row level security;
drop policy if exists kc_siparis_kendi on ko98.kc_siparis;
create policy kc_siparis_kendi on ko98.kc_siparis for select using (owner = auth.uid());
grant select on ko98.kc_siparis to authenticated;

-- oyuncu: kendi karakteri için sipariş açar (oyun sunucusu oyuncunun oturum jetonuyla çağırır)
create or replace function ko98.kc_siparis_olustur(p_char bigint, p_paket smallint) returns jsonb
language plpgsql security definer set search_path to 'ko98' as $$
declare c characters; pk kc_paket; s kc_siparis; uid uuid := auth.uid();
begin
  if uid is null then return jsonb_build_object('ok', false, 'reason', 'Giriş yapmalısın.'); end if;
  select * into c from characters where id = p_char and owner = uid;
  if c.id is null then return jsonb_build_object('ok', false, 'reason', 'Karakter bulunamadı.'); end if;
  select * into pk from kc_paket where id = p_paket and aktif;
  if pk.id is null then return jsonb_build_object('ok', false, 'reason', 'Paket bulunamadı.'); end if;
  if (select count(*) from kc_siparis where owner = uid and durum = 'bekliyor' and created_at > now() - interval '10 minutes') >= 5 then
    return jsonb_build_object('ok', false, 'reason', 'Çok fazla bekleyen ödeme var, birkaç dakika sonra tekrar dene.'); end if;
  insert into kc_siparis (owner, char_id, paket, kc, tutar) values (uid, c.id, pk.id, pk.kc, pk.fiyat) returning * into s;
  return jsonb_build_object('ok', true, 'id', s.id, 'kc', s.kc, 'tutar', s.tutar, 'ad', c.name, 'eposta', coalesce(auth.email(), ''));
end $$;
revoke all on function ko98.kc_siparis_olustur(bigint, smallint) from public, anon;
grant execute on function ko98.kc_siparis_olustur(bigint, smallint) to authenticated;

-- oyun sunucusu: iyzico jetonunu siparişe yazar / hata yazar
create or replace function ko98.kc_siparis_isle(p_id bigint, p_token text, p_hata text default null) returns void
language sql security definer set search_path to 'ko98' as $$
  update kc_siparis set token = coalesce(p_token, token), hata = p_hata, durum = case when p_hata is not null and durum = 'bekliyor' then 'hata' else durum end where id = p_id;
$$;

-- oyun sunucusu: iyzico'dan "ödendi" sonucu doğrulandıktan sonra — KC karaktere eklenir, sipariş bir kez onaylanır
create or replace function ko98.kc_siparis_onayla(p_id bigint, p_token text, p_odeme_id text, p_odenen numeric) returns jsonb
language plpgsql security definer set search_path to 'ko98' as $$
declare s kc_siparis; yeni bigint;
begin
  select * into s from kc_siparis where id = p_id for update;
  if s.id is null then return jsonb_build_object('ok', false, 'reason', 'sipariş yok'); end if;
  if s.durum = 'odendi' then return jsonb_build_object('ok', true, 'zaten', true, 'kc', s.kc, 'char', s.char_id); end if;
  if s.token is distinct from p_token then return jsonb_build_object('ok', false, 'reason', 'jeton uyuşmuyor'); end if;
  if p_odenen < s.tutar then
    update kc_siparis set durum = 'hata', hata = 'eksik ödeme ' || p_odenen where id = s.id;
    return jsonb_build_object('ok', false, 'reason', 'eksik ödeme'); end if;
  update characters set cash = coalesce(cash, 0) + s.kc where id = s.char_id returning cash into yeni;
  update kc_siparis set durum = 'odendi', odeme_id = p_odeme_id, odendi_at = now(), hata = null where id = s.id;
  return jsonb_build_object('ok', true, 'kc', s.kc, 'char', s.char_id, 'cash', yeni);
end $$;

revoke all on function ko98.kc_siparis_isle(bigint, text, text) from public, anon, authenticated;
revoke all on function ko98.kc_siparis_onayla(bigint, text, text, numeric) from public, anon, authenticated;
grant execute on function ko98.kc_siparis_isle(bigint, text, text) to service_role;
grant execute on function ko98.kc_siparis_onayla(bigint, text, text, numeric) to service_role;

notify pgrst, 'reload schema';
select 'KC paketleri: ' || string_agg(kc || ' KC = ' || fiyat || ' TL', ', ' order by sira) from ko98.kc_paket where aktif;
