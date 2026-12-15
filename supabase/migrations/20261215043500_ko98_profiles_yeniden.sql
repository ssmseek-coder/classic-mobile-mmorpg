-- Eski dünya temizliğinde public.profiles ile birlikte ko98.profiles görünümü de düşmüştü; giriş (giris_eposta), hesap açılışı ve oturum fonksiyonları buna bakıyor.
create table if not exists ko98.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  account text not null,
  silindi boolean not null default false,
  silinme timestamptz,
  created_at timestamptz not null default now()
);
create unique index if not exists profiles_account_ci on ko98.profiles (lower(account));
alter table ko98.profiles enable row level security;
drop policy if exists profiles_kendi_okur on ko98.profiles;
create policy profiles_kendi_okur on ko98.profiles for select to authenticated using (id = (select auth.uid()));
grant select on ko98.profiles to authenticated;
-- mevcut hesapların hesap adı, kayıt sırasında girilen meta veriden geri yüklenir
insert into ko98.profiles (id, account, created_at)
select u.id, u.raw_user_meta_data ->> 'account', u.created_at
from auth.users u
where u.raw_user_meta_data ->> 'account' ~ '^[A-Za-z0-9]{3,20}$'
on conflict (id) do nothing;
