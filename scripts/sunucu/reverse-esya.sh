#!/usr/bin/env bash
# ASGARD — KO Reverse (rebirth) eşyalarını canlı items tablosuna ekler (scripts/sunucu/sql/reverse-esya.sql + veri/reverse-esya.csv.gz)
#   bash reverse-esya.sh          -> TEST (ROLLBACK)
#   bash reverse-esya.sh uygula   -> ko98 yedeği + COMMIT
#   bash reverse-esya.sh geri     -> bu betiğin eklediği (surum='reverse1220', envanterde olmayan) satırları siler
set -uo pipefail
docker exec supabase-db true 2>/dev/null || { echo "HATA: veritabanı kapsayıcısına erişim yok (root olarak çalıştırın)"; exit 1; }
DIZIN=$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" 2>/dev/null && pwd); SQL="$DIZIN/reverse-esya.sql"; CSV="$DIZIN/reverse-esya.csv.gz"
[ -f "$SQL" ] && [ -s "$CSV" ] || { echo "HATA: $SQL veya $CSV yok"; exit 1; }
gunzip -c "$CSV" > /tmp/reverse-esya.csv && docker cp /tmp/reverse-esya.csv supabase-db:/tmp/reverse-esya.csv || { echo "HATA: veri kopyalanamadı"; exit 1; }
PSQL() { docker exec -i supabase-db psql -U supabase_admin -d postgres -q -v ON_ERROR_STOP=1 "$@"; }
case "${1:-test}" in
  test) { echo "begin;"; cat "$SQL"; echo "rollback;"; } | PSQL -tA 2>&1 | grep -v NOTICE; echo "TEST BİTTİ (hiçbir şey değişmedi). Sorun yoksa: bash $0 uygula";;
  uygula)
    Z=$(date +%Y%m%d_%H%M%S); Y=/opt/asgard/yedek-sql; mkdir -p $Y 2>/dev/null; [ -w $Y ] || { Y=$HOME/yedek-sql; mkdir -p $Y; }
    docker exec supabase-db pg_dump -U supabase_admin -d postgres -n ko98 -Fc > $Y/ko98-tam-$Z.dump && [ -s $Y/ko98-tam-$Z.dump ] || { echo "HATA: yedek alınamadı, hiçbir şey değişmedi"; exit 1; }
    ls -lh $Y/ko98-tam-$Z.dump
    { echo "begin;"; cat "$SQL"; echo "commit;"; echo "notify pgrst, 'reload schema';"; } | PSQL -tA 2>&1 | grep -v NOTICE || { echo "HATA: uygulanamadı, geri alındı"; exit 1; }
    echo "UYGULANDI. Geri almak için: bash $0 geri";;
  geri) PSQL -tA -c "delete from ko98.items i where i.surum = 'reverse1220' and not exists (select 1 from ko98.inventory v where v.item_num = i.num);" && echo "GERİ ALINDI.";;
  *) echo "kullanım: bash $0 [test|uygula|geri]";;
esac
docker exec supabase-db rm -f /tmp/reverse-esya.csv >/dev/null 2>&1; rm -f /tmp/reverse-esya.csv
