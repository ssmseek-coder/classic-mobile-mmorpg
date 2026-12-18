#!/usr/bin/env bash
# Ronark Land düzeni (supabase/migrations/20261218180000_ronark_land_layout_and_closed_zones.sql) — canlı veritabanında
#   bash ronark-duzen.sh          -> TEST: transaction + ROLLBACK, sonuç raporu (hiçbir şey kalıcı değil)
#   bash ronark-duzen.sh uygula   -> tam ko98 yedeği (pg_dump) + aynı işlem COMMIT (göç kendi yedek tablolarını da alır)
set -uo pipefail
docker exec supabase-db true 2>/dev/null || { echo "HATA: veritabanı kapsayıcısına erişim yok (root ya da docker yetkili kullanıcı gerekli)"; exit 1; }
PSQL() { docker exec -i supabase-db psql -U supabase_admin -d postgres -q -v ON_ERROR_STOP=1 "$@"; }
DIZIN=$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" 2>/dev/null && pwd); SQL="${RD_SQL:-$DIZIN/ronark-duzen.sql}"; [ -f "$SQL" ] || { echo "HATA: $SQL yok"; exit 1; }
RAPOR="select 'acik normal nokta '||count(*)||' / kapasite '||coalesce(sum(max_count),0) from ko98.spawners s join ko98.monsters m on m.sid=s.sid where zone='freezone_b' and enabled and coalesce(m.boss,0)=0 and s.sid not in (1402,1311);
select 'Atross/Riote/boss acik nokta '||count(*) from ko98.spawners s join ko98.monsters m on m.sid=s.sid where zone='freezone_b' and enabled and (coalesce(m.boss,0)>0 or s.sid in (1402,1311));
select 'Ronark canli kayit '||count(*) from ko98.mob_instances where zone='freezone_b';
select 'su an kapali yan bolgede duran karakter '||count(*)||coalesce(' ('||string_agg(name,', ')||')','') from ko98.characters where zone='freezone_b' and ko98._ronark_land_closed_point(x,z);"
KIP=${1:-test}
case "$KIP" in
  test) { echo "begin;"; cat "$SQL"; echo "$RAPOR"; echo "rollback;"; } | PSQL -tA 2>&1 | grep -v '^NOTICE' ; echo "TEST BİTTİ (hiçbir şey değişmedi). Uygulamak için: bash $0 uygula";;
  uygula)
    Z=$(date +%Y%m%d_%H%M%S); Y=/opt/asgard/yedek-sql; mkdir -p $Y 2>/dev/null; [ -w $Y ] || { Y=$HOME/yedek-sql; mkdir -p $Y; }
    docker exec supabase-db pg_dump -U supabase_admin -d postgres -n ko98 -Fc > $Y/ko98-tam-$Z.dump && [ -s $Y/ko98-tam-$Z.dump ] || { echo "HATA: tam yedek alınamadı, hiçbir şey değişmedi"; exit 1; }
    ls -lh $Y/ko98-tam-$Z.dump
    { echo "begin;"; cat "$SQL"; echo "$RAPOR"; echo "commit;"; } | PSQL -tA 2>&1 | grep -v '^NOTICE' || { echo "HATA: uygulanamadı, geri alındı"; exit 1; }
    echo "UYGULANDI. Geri alma yedeği: ko98.spawners_yedek_ronark_layout_20261218 (+ tam yedek $Y/ko98-tam-$Z.dump)";;
  *) echo "kullanım: bash $0 [test|uygula]";;
esac
