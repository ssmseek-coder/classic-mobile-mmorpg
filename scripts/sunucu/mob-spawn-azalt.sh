#!/usr/bin/env bash
# ASGARD — mob doğurucu düzenlemesi (Ronark Land: yalnız 5 Atross + 5 Riote + her boss 1 (7200 sn); El Morad / Luferson / Moradon ~%50).
# Kullanım (root):
#   bash mob-spawn-azalt.sh          -> TEST: canlı veritabanında aynı işlem bir transaction içinde çalışır, rapor basılır, GERİ ALINIR (hiçbir şey değişmez)
#   bash mob-spawn-azalt.sh uygula   -> tam ko98 yedeği (pg_dump) + doğurucu/canlı yedek tabloları, sonra aynı işlem COMMIT
#   bash mob-spawn-azalt.sh geri     -> son yedek tablosundan doğurucuları eski haline getirir ve canlıları yeniden eşitler
set -uo pipefail
[ -n "${PSQL_YEREL:-}" ] || [ "$(id -u)" = 0 ] || { echo "root olarak çalıştırın"; exit 1; }
if [ -n "${PSQL_YEREL:-}" ]; then PSQL() { $PSQL_YEREL -q -v ON_ERROR_STOP=1 "$@"; }; else PSQL() { docker exec -i supabase-db psql -U supabase_admin -d postgres -q -v ON_ERROR_STOP=1 "$@"; }; fi
DIZIN=$(cd "$(dirname "$0")" && pwd); SQL="$DIZIN/sql/mob-spawn-azalt.sql"
YED=${YEDEK_DIZIN:-/opt/asgard/yedek-sql}; mkdir -p "$YED"; SON="$YED/mob-spawn-son.txt"
[ -f "$SQL" ] || { echo "HATA: $SQL yok"; exit 1; }
KIP=${1:-test}

echo "== Veritabanı doğrulama"
PSQL -tA -c "select 'veritabani='||current_database()||' sunucu='||coalesce(inet_server_addr()::text,'yerel')||' surum='||split_part(version(),' ',2)" || { echo "HATA: veritabanına bağlanılamadı"; exit 1; }
PSQL -tA -c "select 'spawners='||(select count(*) from ko98.spawners)||' mob_instances='||(select count(*) from ko98.mob_instances)||' karakter='||(select count(*) from ko98.characters)" 2>/dev/null \
  || PSQL -tA -c "select 'spawners='||(select count(*) from ko98.spawners)||' mob_instances='||(select count(*) from ko98.mob_instances)" || exit 1
[ -z "${PSQL_YEREL:-}" ] && { grep -h '^SUPABASE_URL=' /etc/asgard/ortam.env 2>/dev/null | sed 's/^/oyun sunucusunun bağlandığı: /'; }

case "$KIP" in
  test)
    echo "== TEST (transaction + ROLLBACK, hiçbir şey kalıcı değil)"
    { echo "begin;"; cat "$SQL"; echo "rollback;"; } | PSQL || { echo "TEST BAŞARISIZ (bir şey değişmedi)"; exit 1; }
    echo "TEST BİTTİ. Uygulamak için: bash $0 uygula";;
  uygula)
    Z=$(date +%Y%m%d_%H%M%S)
    PSQL -tA -c "select 1 from ko98.spawners s left join ko98.monsters m on m.sid = s.sid where s.zone = 'freezone_b' and s.enabled and s.sid not in (1402,1311) and coalesce(m.boss,0) <= 0 limit 1" | grep -q 1 \
      || { echo "DURDU: düzenleme zaten uygulanmış görünüyor (Ronark Land'da etkin normal doğurucu yok). Hiçbir şey yapılmadı."; exit 1; }
    if [ -z "${PSQL_YEREL:-}" ]; then
      echo "== Tam ko98 yedeği"
      docker exec supabase-db pg_dump -U supabase_admin -d postgres -n ko98 -Fc > "$YED/ko98-tam-$Z.dump" && [ -s "$YED/ko98-tam-$Z.dump" ] || { echo "HATA: tam yedek alınamadı, hiçbir şey değişmedi"; exit 1; }
      ls -lh "$YED/ko98-tam-$Z.dump"
    fi
    echo "== Yedek tablolar"
    PSQL -c "create table ko98.spawners_yedek_$Z as select * from ko98.spawners; create table ko98.mob_instances_yedek_$Z as select * from ko98.mob_instances; alter table ko98.spawners_yedek_$Z enable row level security; alter table ko98.mob_instances_yedek_$Z enable row level security;" || { echo "HATA: yedek tablo alınamadı, hiçbir şey değişmedi"; exit 1; }
    echo "== Uygulanıyor"
    { echo "begin;"; cat "$SQL"; echo "commit;"; } | PSQL || { echo "HATA: uygulanamadı, transaction geri alındı (yedek tablolar duruyor)"; exit 1; }
    echo "$Z" > "$SON"; echo "UYGULANDI. Yedek: ko98.spawners_yedek_$Z  (geri almak için: bash $0 geri)";;
  geri)
    Z=$(cat "$SON" 2>/dev/null) || { echo "HATA: yedek kaydı yok ($SON)"; exit 1; }
    echo "== Geri alınıyor: ko98.spawners_yedek_$Z"
    PSQL <<SQL || { echo "HATA: geri alınamadı (transaction geri alındı)"; exit 1; }
begin;
create temp table _deg on commit drop as
  select s.id from ko98.spawners s join ko98.spawners_yedek_$Z y on y.id = s.id
   where (s.enabled, s.max_count, s.regen_sec) is distinct from (y.enabled, y.max_count, y.regen_sec);
update ko98.spawners s set enabled = y.enabled, max_count = y.max_count, regen_sec = y.regen_sec, updated_at = now()
  from ko98.spawners_yedek_$Z y where y.id = s.id and s.id in (select id from _deg);
do \$\$ declare r record; n int := 0; begin for r in select id from _deg loop perform ko98._sync_spawner(r.id); n := n + 1; end loop; raise notice 'geri alinan dogurucu: %', n; end \$\$;
select zone harita, count(*) filter (where enabled) nokta, sum(max_count) filter (where enabled) kapasite, (select count(*) from ko98.mob_instances m where m.zone = s.zone) canli
  from ko98.spawners s where zone in ('freezone_b','elmo2004','karus2004','moradon') group by zone order by zone;
commit;
SQL
    rm -f "$SON"; echo "GERİ ALINDI.";;
  *) echo "kullanım: bash $0 [test|uygula|geri]"; exit 1;;
esac
