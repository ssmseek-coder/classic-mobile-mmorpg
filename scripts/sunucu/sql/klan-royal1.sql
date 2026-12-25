-- (k298) Tüm klanlar otomatik Royal Knight I: mevcut klanlar Royal 1 yapılır, yeni kurulan klan da kurulur kurulmaz Royal 1 olur.
set search_path to ko98;
update ko98.klanlar set royal = 1, akredite = coalesce(akredite, 1), royal_hazir = coalesce(royal_hazir, now()) where royal is distinct from 1;
create or replace function ko98._klan_royal1_trg() returns trigger language plpgsql security definer set search_path to 'ko98' as $$
begin
  new.royal := 1; new.akredite := coalesce(new.akredite, 1); new.royal_hazir := coalesce(new.royal_hazir, now());
  return new;
end $$;
drop trigger if exists trg_klan_royal1 on ko98.klanlar;
create trigger trg_klan_royal1 before insert or update of royal, akredite on ko98.klanlar for each row execute function ko98._klan_royal1_trg();
notify pgrst, 'reload schema';
select 'Royal 1 klan: ' || count(*) filter (where royal = 1) || ' / ' || count(*) from ko98.klanlar;
