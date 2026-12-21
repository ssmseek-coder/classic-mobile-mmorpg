#!/bin/bash
# Bir karaktere GM (yönetici) yetkisi verir. Kullanım (root):  bash gm-ver.sh KarakterAdi
set -e
AD="$1"; [ -n "$AD" ] || read -r -p "GM yapılacak karakterin adı: " AD
[[ "$AD" =~ ^[A-Za-z0-9]{3,20}$ ]] || { echo "HATA: geçersiz karakter adı"; exit 1; }
docker exec -i supabase-db psql -U supabase_admin -d postgres -v ON_ERROR_STOP=1 -tA <<SQL
begin;
do \$\$ declare c ko98.characters;
begin
  select * into c from ko98.characters where lower(name) = lower('$AD');
  if c.id is null then raise exception 'karakter bulunamadı: $AD'; end if;
  if not exists (select 1 from ko98.gms where char_id = c.id) then insert into ko98.gms (char_id, rutbe, notu) values (c.id, 'yonetici', 'gm-ver.sh'); end if;
  insert into ko98.gm_hesap (user_id) values (c.owner) on conflict do nothing;
  raise notice 'GM verildi: % (karakter %)', c.name, c.id;
end \$\$;
commit;
select 'GM listesi: ' || string_agg(c.name || ' (' || g.rutbe || ')', ', ') from ko98.gms g join ko98.characters c on c.id = g.char_id;
SQL
