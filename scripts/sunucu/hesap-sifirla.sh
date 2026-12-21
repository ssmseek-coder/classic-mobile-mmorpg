#!/bin/bash
# ASGARD — tüm hesapları siler (GM dahil). Kullanım (root):  bash hesap-sifirla.sh        → TEST (hiçbir şey değişmez, ne silineceğini gösterir)
#                                                           bash hesap-sifirla.sh uygula → tam yedek alır, sonra siler
set -e
cd "$(dirname "$0")"
SQL=sql/hesap-sifirla.sql; [ -f "$SQL" ] || { echo "HATA: $SQL yok"; exit 1; }
DB="docker exec -i supabase-db psql -U supabase_admin -d postgres -v ON_ERROR_STOP=1 -tA"
if [ "$1" != "uygula" ]; then
  echo "=== TEST: silme denenecek ve GERİ ALINACAK ==="; { echo "begin;"; cat "$SQL"; echo "rollback;"; } | $DB; echo "=== TEST BİTTİ (hiçbir şey silinmedi). Gerçekten silmek için: bash hesap-sifirla.sh uygula"; exit 0
fi
read -r -p "TÜM hesaplar ve karakterler kalıcı olarak silinecek (önce yedek alınır). Emin misin? 'SIL' yaz: " C
[ "$C" = "SIL" ] || { echo "iptal"; exit 1; }
Z=$(date +%Y%m%d_%H%M%S); Y=/opt/asgard/yedek-sql; mkdir -p $Y
docker exec supabase-db pg_dump -U supabase_admin -d postgres -n ko98 -n auth -Fc > $Y/hesap-sifirla-oncesi-$Z.dump && [ -s $Y/hesap-sifirla-oncesi-$Z.dump ] || { echo "HATA: yedek alınamadı, hiçbir şey silinmedi"; exit 1; }
echo "yedek: $Y/hesap-sifirla-oncesi-$Z.dump ($(du -h $Y/hesap-sifirla-oncesi-$Z.dump | cut -f1))"
{ echo "begin;"; cat "$SQL"; echo "commit;"; } | $DB
echo "TAMAM: hesaplar silindi. Siteden yeni hesap açabilirsin; GM yetkisi için karakterini açınca bana adını yaz."
