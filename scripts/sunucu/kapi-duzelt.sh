#!/usr/bin/env bash
# ASGARD — kale kapısı (ko98.kapi_warp): Ronark Land AÇ; Ronark Land Base ve Ardream satırlarını El Morad + Karus kapılarından KALDIR. Önce yedek tablo alınır. (root)
set -uo pipefail
[ "$(id -u)" = 0 ] || { echo "root olarak çalıştırın"; exit 1; }
PSQL() { docker exec -i supabase-db psql -U supabase_admin -d postgres -q -v ON_ERROR_STOP=1 "$@"; }
YEDEK="kapi_warp_yedek_$(date +%m%d%H%M)"
PSQL -c "create table ko98.$YEDEK as select * from ko98.kapi_warp" || { echo "HATA: yedek alınamadı, hiçbir şey değişmedi"; exit 1; }
PSQL <<SQL || { echo "HATA: uygulanamadı"; exit 1; }
begin;
update ko98.kapi_warp set kilit = null where hedef_zone = 'freezone_b';
delete from ko98.kapi_warp where zone in ('elmo2004','karus2004') and hedef_zone in ('freezone_a','freezone_c');
commit;
SQL
echo "Yedek tablo: ko98.$YEDEK"
PSQL -c "select zone, ad, hedef_zone, kilit from ko98.kapi_warp where zone in ('elmo2004','karus2004') order by zone, ad" | head -40
echo BITTI.
