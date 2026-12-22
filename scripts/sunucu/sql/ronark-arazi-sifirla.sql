-- Ronark Land (freezone_b) dünya düzenlemelerini orijinaline döndürür:
--   arazi yüksekliği + yüzey boyası silinir (önce arazi_parca_yedek'e kopyalanır),
--   GM'nin eklediği objeler yumuşak silinir (aktif = false, dunya_obje_log'a yazılır; geri alınabilir).
set search_path to ko98;
do $$
declare n int; m int := 0; r dunya_objeleri;
begin
  insert into arazi_parca_yedek(zone, cx, cz, h, b, w, guncelleyen, updated_at)
    select zone, cx, cz, h, b, w, guncelleyen, updated_at from arazi_parca where zone = 'freezone_b';
  delete from arazi_parca where zone = 'freezone_b'; get diagnostics n = row_count;
  for r in select * from dunya_objeleri where zone = 'freezone_b' and aktif for update loop
    update dunya_objeleri set aktif = false, updated_at = now() where id = r.id;
    insert into dunya_obje_log(obje_id, char_id, islem, onceki, sonraki) values (r.id, (select id from characters where lower(name) = 'gamemaster' limit 1), 'kaldir', to_jsonb(r), to_jsonb(r) || jsonb_build_object('aktif', false));
    m := m + 1;
  end loop;
  raise notice 'Ronark Land: % arazi parçası sıfırlandı, % obje kaldırıldı', n, m;
end $$;
