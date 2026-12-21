-- ASGARD — beta: yeni hesabın ilk karakterine 5000 KC (hesap başına bir kez; karakter silip yeniden açmak tekrar KC vermez).
--   Kapatmak: update ko98.beta_ayar set deger = '0' where ad = 'beta_kc';
--   Ayrıca: Rogue başlangıç eşyalarından Rogue Chitin Armor Boots (+7) kaldırılır (yedek: ko98.start_items_yedek_beta).
create table if not exists ko98.beta_ayar (ad text primary key, deger text not null);
insert into ko98.beta_ayar values ('beta_kc', '5000') on conflict (ad) do nothing;
create table if not exists ko98.beta_kc_verilen (owner uuid primary key, char_id bigint, kc integer not null, verildi timestamptz not null default now());
alter table ko98.beta_ayar enable row level security;
alter table ko98.beta_kc_verilen enable row level security;
-- şu an karakteri olan hesaplar "yeni" sayılmaz
insert into ko98.beta_kc_verilen (owner, char_id, kc) select distinct on (owner) owner, id, 0 from ko98.characters where owner is not null order by owner, id on conflict do nothing;

create or replace function ko98._beta_kc() returns trigger language plpgsql security definer set search_path to 'ko98' as $$
declare kc int := coalesce((select deger::int from beta_ayar where ad = 'beta_kc'), 0);
begin
  if kc > 0 and new.owner is not null then
    insert into beta_kc_verilen (owner, char_id, kc) values (new.owner, new.id, kc) on conflict (owner) do nothing;
    if found then new.cash := coalesce(new.cash, 0) + kc; end if;
  end if;
  return new;
end $$;
drop trigger if exists beta_kc on ko98.characters;
create trigger beta_kc before insert on ko98.characters for each row execute function ko98._beta_kc();
revoke all on function ko98._beta_kc() from public, anon, authenticated;

create table if not exists ko98.start_items_yedek_beta as select * from ko98.start_items;
delete from ko98.start_items where class = 2 and item_num = 245005517;
select 'beta KC: ' || (select deger from ko98.beta_ayar where ad = 'beta_kc') || ' · KC almış sayılan mevcut hesap: ' || (select count(*) from ko98.beta_kc_verilen)
  || ' · Rogue chitin boots başlangıçta: ' || (select count(*) from ko98.start_items where item_num = 245005517);
