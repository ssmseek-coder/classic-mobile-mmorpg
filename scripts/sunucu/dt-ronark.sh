#!/usr/bin/env bash
# ASGARD — Ronark Land'e Dragon Tooth Soldier / Commander + Chitin Shell ve silah dropları (scripts/sunucu/sql/dt-ronark.sql)
#   bash dt-ronark.sh          -> TEST: transaction + ROLLBACK (hiçbir şey kalıcı değil)
#   bash dt-ronark.sh uygula   -> ko98 tam yedeği + COMMIT
#   bash dt-ronark.sh geri     -> DTS/DTC, dropları ve grupları kaldırır, kapatılan Ancient/Treant noktalarını yeniden açar
set -uo pipefail
docker exec supabase-db true 2>/dev/null || { echo "HATA: veritabanı kapsayıcısına erişim yok (root olarak çalıştırın)"; exit 1; }
PSQL() { docker exec -i supabase-db psql -U supabase_admin -d postgres -q -v ON_ERROR_STOP=1 "$@"; }
DIZIN=$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" 2>/dev/null && pwd); SQL="$DIZIN/dt-ronark.sql"; KAYIT="$DIZIN/dt-ronark-kapatilan.txt"
[ -f "$SQL" ] || { echo "HATA: $SQL yok"; exit 1; }
RAPOR="select 'yeni yaratik: '||string_agg(sid||' '||name||' Lv'||level||' HP '||hp||' AC '||ac||' exp '||exp, ', ') from ko98.monsters where sid in (8002,8003);
select 'drop satiri: '||count(*) from ko98.monster_drops where sid in (8002,8003);
select 'dogma noktasi: '||s.id||' '||m.name||' ('||round(s.x)||','||round(s.z)||') canli mob '||(select count(*) from ko98.mob_instances i where i.spawner_id=s.id) from ko98.spawners s join ko98.monsters m on m.sid=s.sid where s.zone='freezone_b' and s.sid in (8002,8003) order by s.id;"
case "${1:-test}" in
  test) { echo "begin;"; cat "$SQL"; echo "$RAPOR"; echo "rollback;"; } | PSQL -tA 2>&1 | sed 's/^psql:[^ ]* NOTICE: */  /'; echo "TEST BİTTİ (hiçbir şey değişmedi). Sorun yoksa: bash $0 uygula";;
  uygula)
    Z=$(date +%Y%m%d_%H%M%S); Y=/opt/asgard/yedek-sql; mkdir -p $Y 2>/dev/null; [ -w $Y ] || { Y=$HOME/yedek-sql; mkdir -p $Y; }
    docker exec supabase-db pg_dump -U supabase_admin -d postgres -n ko98 -Fc > $Y/ko98-tam-$Z.dump && [ -s $Y/ko98-tam-$Z.dump ] || { echo "HATA: yedek alınamadı, hiçbir şey değişmedi"; exit 1; }
    ls -lh $Y/ko98-tam-$Z.dump
    CIKTI=$({ echo "begin;"; cat "$SQL"; echo "$RAPOR"; echo "commit;"; echo "notify pgrst, 'reload schema';"; } | PSQL -tA 2>&1) ; DURUM=$?
    echo "$CIKTI" | sed 's/^psql:[^ ]* NOTICE: */  /'
    [ $DURUM -eq 0 ] || { echo "HATA: uygulanamadı, geri alındı"; exit 1; }
    echo "$CIKTI" | grep -o 'spawner [0-9]*, ' | grep -o '[0-9]*' > "$KAYIT"
    echo "UYGULANDI. Geri almak için: bash $0 geri";;
  geri)
    IDS=$(paste -sd, "$KAYIT" 2>/dev/null); [ -n "$IDS" ] || IDS=0
    PSQL -tA -c "begin;
      delete from ko98.mob_instances where sid in (8002,8003) or spawner_id in (select id from ko98.spawners where sid in (8002,8003));
      delete from ko98.spawners where sid in (8002,8003);
      delete from ko98.item_grup where grp in (select -item_num from ko98.monster_drops where sid in (8002,8003) and item_num < 0);
      delete from ko98.monster_drops where sid in (8002,8003);
      delete from ko98.monsters where sid in (8002,8003);
      update ko98.spawners set enabled = true, updated_at = now() where id in ($IDS);
      select ko98._sync_spawner(id) from ko98.spawners where id in ($IDS);
      commit;" >/dev/null && echo "GERİ ALINDI (yeniden açılan nokta: $IDS).";;
  *) echo "kullanım: bash $0 [test|uygula|geri]";;
esac
