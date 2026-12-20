#!/usr/bin/env bash
# ASGARD — rahip parti yetenekleri (scripts/sunucu/sql/rahip-parti.sql) canlı veritabanında
#   bash rahip-parti.sh          -> TEST: transaction + ROLLBACK (hiçbir şey kalıcı değil)
#   bash rahip-parti.sh uygula   -> eski fonksiyon metni dosyaya + ko98 tam yedeği + COMMIT
#   bash rahip-parti.sh geri     -> _skill_use_ic eski haline döner
set -uo pipefail
docker exec supabase-db true 2>/dev/null || { echo "HATA: veritabanı kapsayıcısına erişim yok (root olarak çalıştırın)"; exit 1; }
PSQL() { docker exec -i supabase-db psql -U supabase_admin -d postgres -q -v ON_ERROR_STOP=1 "$@"; }
DIZIN=$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" 2>/dev/null && pwd); SQL="$DIZIN/rahip-parti.sql"; YEDEK="$DIZIN/skill_use_ic_eski.sql"
[ -f "$SQL" ] || { echo "HATA: $SQL yok"; exit 1; }
KONTROL="select 'parti guclendirme (moral 4) eklendi: '||(strpos(pg_get_functiondef('ko98._skill_use_ic(bigint,integer,bigint,real,real,real,real)'::regprocedure), 'coalesce(mg.moral, 0) = 4 and _parti_ayni')>0);
select 'restore tik eklendi: '||(strpos(pg_get_functiondef('ko98._skill_use_ic(bigint,integer,bigint,real,real,real,real)'::regprocedure), 'KO Restore: sTimeDamage')>0);"
case "${1:-test}" in
  test) { echo "begin;"; cat "$SQL"; echo "$KONTROL"; echo "rollback;"; } | PSQL -tA 2>&1 | grep -v NOTICE; echo "TEST BİTTİ (hiçbir şey değişmedi). İki satır da 'true' ise: bash $0 uygula";;
  uygula)
    [ -s "$YEDEK" ] || { PSQL -tA -c "select pg_get_functiondef('ko98._skill_use_ic(bigint,integer,bigint,real,real,real,real)'::regprocedure)" > "$YEDEK" && echo ";" >> "$YEDEK"; }
    [ -s "$YEDEK" ] || { echo "HATA: eski fonksiyon yedeklenemedi, hiçbir şey değişmedi"; exit 1; }
    Z=$(date +%Y%m%d_%H%M%S); Y=/opt/asgard/yedek-sql; mkdir -p $Y 2>/dev/null; [ -w $Y ] || { Y=$HOME/yedek-sql; mkdir -p $Y; }
    docker exec supabase-db pg_dump -U supabase_admin -d postgres -n ko98 -Fc > $Y/ko98-tam-$Z.dump && [ -s $Y/ko98-tam-$Z.dump ] || { echo "HATA: yedek alınamadı, hiçbir şey değişmedi"; exit 1; }
    ls -lh $Y/ko98-tam-$Z.dump
    { echo "begin;"; cat "$SQL"; echo "$KONTROL"; echo "commit;"; } | PSQL -tA 2>&1 | grep -v NOTICE || { echo "HATA: uygulanamadı, geri alındı"; exit 1; }
    echo "UYGULANDI. Eski fonksiyon: $YEDEK  — geri almak için: bash $0 geri";;
  geri) [ -s "$YEDEK" ] || { echo "HATA: $YEDEK yok"; exit 1; }; { echo "begin;"; cat "$YEDEK"; echo "commit;"; } | PSQL -tA && echo "GERİ ALINDI.";;
  *) echo "kullanım: bash $0 [test|uygula|geri]";;
esac
