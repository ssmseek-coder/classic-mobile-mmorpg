-- (k213) 1) Karakteri olan her hesaba +100.000 Knight Cash (hesap başına bir kez; cash hesap geneli, tüm karakterlerine eşitlenir).
--        2) Bundan sonra açılan her yeni hesabın ilk karakterine 100.000 KC (eski beta 5000 KC ayarı 100000 olur).
--   Tekrar çalıştırılırsa mevcut hesaplara ikinci kez verilmez.
set search_path to ko98;
create table if not exists ko98.bakim_isaret (anahtar text primary key, tarih timestamptz not null default now());

do $$
declare n int;
begin
  if exists (select 1 from ko98.bakim_isaret where anahtar = 'cash_100k_k213') then
    raise notice 'mevcut hesaplara 100.000 KC zaten verilmiş, atlandı';
  else
    update ko98.characters c set cash = coalesce(c.cash, 0) + 100000
      where c.id in (select distinct on (owner) id from ko98.characters where owner is not null order by owner, id);
    get diagnostics n = row_count;
    insert into ko98.bakim_isaret (anahtar) values ('cash_100k_k213');
    raise notice '100.000 KC verilen hesap: %', n;
  end if;
end $$;

insert into ko98.beta_ayar (ad, deger) values ('beta_kc', '100000') on conflict (ad) do update set deger = '100000';

select 'yeni hesap KC: ' || (select deger from ko98.beta_ayar where ad = 'beta_kc')
  || ', hesap sayısı: ' || (select count(distinct owner) from ko98.characters where owner is not null)
  || ', en düşük hesap cash: ' || (select min(cash) from ko98.characters where owner is not null);
