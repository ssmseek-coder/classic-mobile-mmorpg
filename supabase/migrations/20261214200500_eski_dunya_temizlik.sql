-- (14.12) Ana sunucu artık 1299 (ko98). Eski ana dünyanın (public şeması) tabloları, görünümleri ve işlevleri kaldırılır.
-- Kalanlar: public.launcher_dosyalar (başlatıcının dosya listesi, yalnız storage okur). ko98_stage ara kopyası ve ko98'deki
-- yeni Moradon'a göre yerleştirilmiş 96 eski dekor nesnesi de silinir. Hesap açılışı (auth tetikleyicisi) ko98.profiles'a yazar.

-- 1) hesap açılışı: profil 1299 dünyasına
create or replace function private.handle_new_user() returns trigger language plpgsql security definer set search_path to '' as $f$
declare acc text := new.raw_user_meta_data ->> 'account';
begin
  if acc is null or acc !~ '^[A-Za-z0-9]{3,20}$' then raise exception 'Geçersiz hesap adı'; end if;
  insert into ko98.profiles (id, account) values (new.id, acc);
  return new;
end $f$;

-- 2) private yardımcıları 1299 tablolarına
create or replace function private.party_member_of(p_party bigint) returns boolean language sql stable security definer
set search_path to 'ko98', 'extensions', 'pg_temp' as $f$
  select exists (select 1 from ko98.parti_uye pu join ko98.characters c on c.id = pu.char_id
                 where pu.parti_id = p_party and c.owner = auth.uid() and c.silindi is null);
$f$;
drop function if exists private.ranking_data() cascade;

-- 3) eski dünya: görünümler, tablolar, işlevler (eklentilere ait olanlar ve launcher_dosyalar hariç)
do $$
declare r record;
begin
  for r in select c.relname from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind in ('v', 'm') loop
    execute format('drop view if exists public.%I cascade', r.relname);
  end loop;
  for r in select c.relname from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p') loop
    execute format('drop table if exists public.%I cascade', r.relname);
  end loop;
  for r in select p.oid::regprocedure sig from pg_proc p
           where p.pronamespace = 'public'::regnamespace and p.proname <> 'launcher_dosyalar'
             and not exists (select 1 from pg_depend d where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e') loop
    execute format('drop function if exists %s cascade', r.sig);
  end loop;
  for r in select c.relname from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind = 'S'
             and not exists (select 1 from pg_depend d where d.classid = 'pg_class'::regclass and d.objid = c.oid and d.deptype = 'e') loop
    execute format('drop sequence if exists public.%I cascade', r.relname);
  end loop;
end $$;

-- 4) 1299 içe aktarma ara kopyası ve eski dekor
drop schema if exists ko98_stage cascade;
delete from ko98.dunya_objeleri where zone in ('moradon', 'ozel_deneme', 'elmorad_intro', 'moradon_xmas');
