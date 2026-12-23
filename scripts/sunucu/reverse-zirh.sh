#!/usr/bin/env bash
# ASGARD — KO Reverse (rebirth) ZIRH eşyalarını (ItemType 11 / 12) canlı items tablosuna ekler.
#   reverse-esya.sh yalnız silah / takıları eklemişti; zırhlar (Chitin Shell, Full Plate…) istemcinin zirh.tsv'sinde (depo).
#   Kaynak: https://vjduauwcxpnlxztvjdin.supabase.co/storage/v1/object/public/zones/esya/zirh.tsv (salt okunur eski kopya, oyunun da kullandığı)
#   bash reverse-zirh.sh          -> TEST (ROLLBACK)
#   bash reverse-zirh.sh uygula   -> ko98 yedeği + COMMIT
#   Yalnız YENİ satır eklenir (num varsa atlanır); mevcut items satırlarına dokunulmaz. İşaret: surum = 'reverse1220'
set -uo pipefail
docker exec supabase-db true 2>/dev/null || { echo "HATA: veritabanı kapsayıcısına erişim yok (root olarak çalıştırın)"; exit 1; }
DIZIN=$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" 2>/dev/null && pwd); SQL="$DIZIN/sql/reverse-esya.sql"
[ -f "$SQL" ] || SQL=/tmp/reverse-esya.sql
[ -f "$SQL" ] || curl -fsSL https://raw.githubusercontent.com/ssmseek-coder/classic-mobile-mmorpg/main/scripts/sunucu/sql/reverse-esya.sql -o "$SQL" || { echo "HATA: reverse-esya.sql indirilemedi"; exit 1; }
curl -fsSL https://vjduauwcxpnlxztvjdin.supabase.co/storage/v1/object/public/zones/esya/zirh.tsv -o /tmp/zirh.tsv || { echo "HATA: zirh.tsv indirilemedi"; exit 1; }
# ItemType (25. sütun) 11 / 12 → CSV (66 sütun: 65 + kategori). Ad tırnak içinde; boş approx_icon → false
awk -F'\t' 'BEGIN{OFS=","} NF>=65 && ($25=="11" || $25=="12") {
  gsub(/"/, "\"\"", $2); $2 = "\"" $2 "\""; if ($64 == "") $64 = "false"; else if ($64 == "1") $64 = "true"; else if ($64 == "0") $64 = "false";
  line = $1; for (i = 2; i <= 65; i++) line = line "," $i; print line ",zirh" }' /tmp/zirh.tsv > /tmp/reverse-esya.csv
echo "zirh.tsv içindeki reverse zırh satırı: $(wc -l < /tmp/reverse-esya.csv)"
[ -s /tmp/reverse-esya.csv ] || { echo "HATA: hiç satır bulunamadı"; exit 1; }
docker cp /tmp/reverse-esya.csv supabase-db:/tmp/reverse-esya.csv || { echo "HATA: veri kopyalanamadı"; exit 1; }
PSQL() { docker exec -i supabase-db psql -U supabase_admin -d postgres -q -v ON_ERROR_STOP=1 "$@"; }
case "${1:-test}" in
  test) { echo "begin;"; cat "$SQL"; echo "select 'Rogue Chitin Shell Pauldron (+7) reb: ' || coalesce((select (ko98._reb_hedef(i, 1)).name from ko98.items i where i.name = 'Rogue Chitin Shell Pauldron (+7)' order by i.num limit 1), 'YOK');"; echo "rollback;"; } | PSQL -tA 2>&1 | grep -v NOTICE; echo "TEST BİTTİ (hiçbir şey değişmedi). Sorun yoksa: bash $0 uygula";;
  uygula)
    Z=$(date +%Y%m%d_%H%M%S); Y=/opt/asgard/yedek-sql; mkdir -p $Y 2>/dev/null; [ -w $Y ] || { Y=$HOME/yedek-sql; mkdir -p $Y; }
    docker exec supabase-db pg_dump -U supabase_admin -d postgres -n ko98 -Fc > $Y/ko98-tam-$Z.dump && [ -s $Y/ko98-tam-$Z.dump ] || { echo "HATA: yedek alınamadı, hiçbir şey değişmedi"; exit 1; }
    ls -lh $Y/ko98-tam-$Z.dump
    { echo "begin;"; cat "$SQL"; echo "select 'Rogue Chitin Shell Pauldron (+7) reb: ' || coalesce((select (ko98._reb_hedef(i, 1)).name from ko98.items i where i.name = 'Rogue Chitin Shell Pauldron (+7)' order by i.num limit 1), 'YOK');"; echo "commit;"; echo "notify pgrst, 'reload schema';"; } | PSQL -tA 2>&1 | grep -v NOTICE || { echo "HATA: uygulanamadı, geri alındı"; exit 1; }
    echo "UYGULANDI.";;
  *) echo "kullanım: bash $0 [test|uygula]";;
esac
docker exec supabase-db rm -f /tmp/reverse-esya.csv >/dev/null 2>&1; rm -f /tmp/reverse-esya.csv /tmp/zirh.tsv
