#!/usr/bin/env bash
# ASGARD — KO 1299 parşömen / iksir kuralları (scripts/sunucu/sql/scroll-ko.sql) canlı veritabanında
#   bash scroll-ko.sh          -> TEST: transaction + ROLLBACK (hiçbir şey kalıcı değil)
#   bash scroll-ko.sh uygula   -> ko98 tam yedeği (pg_dump) + COMMIT
#   bash scroll-ko.sh geri     -> eklenen tetikleyici ve fonksiyonları kaldırır (eski davranış)
set -uo pipefail
docker exec supabase-db true 2>/dev/null || { echo "HATA: veritabanı kapsayıcısına erişim yok (root olarak çalıştırın)"; exit 1; }
PSQL() { docker exec -i supabase-db psql -U supabase_admin -d postgres -q -v ON_ERROR_STOP=1 "$@"; }
DIZIN=$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" 2>/dev/null && pwd); SQL="${SK_SQL:-$DIZIN/scroll-ko.sql}"; [ -f "$SQL" ] || { echo "HATA: $SQL yok"; exit 1; }
RAPOR="select 'tetikleyici: '||count(*) from pg_trigger where tgname='trg_ko_buff_bolge';
select 'buff_giris fonksiyonu: '||count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='ko98' and p.proname='buff_giris';
select 'su an etkin parsomen/iksir: '||count(*) from ko98.characters c, jsonb_each(coalesce(c.buffs,'{}')) e where e.value->>'esya' is not null and (e.value->>'until')::numeric > extract(epoch from now());"
case "${1:-test}" in
  test) { echo "begin;"; cat "$SQL"; echo "$RAPOR"; echo "rollback;"; } | PSQL -tA 2>&1 | grep -v NOTICE; echo "TEST BİTTİ (hiçbir şey değişmedi). Uygulamak için: bash $0 uygula";;
  uygula)
    Z=$(date +%Y%m%d_%H%M%S); Y=/opt/asgard/yedek-sql; mkdir -p $Y 2>/dev/null; [ -w $Y ] || { Y=$HOME/yedek-sql; mkdir -p $Y; }
    docker exec supabase-db pg_dump -U supabase_admin -d postgres -n ko98 -Fc > $Y/ko98-tam-$Z.dump && [ -s $Y/ko98-tam-$Z.dump ] || { echo "HATA: yedek alınamadı, hiçbir şey değişmedi"; exit 1; }
    ls -lh $Y/ko98-tam-$Z.dump
    { echo "begin;"; cat "$SQL"; echo "$RAPOR"; echo "commit;"; echo "notify pgrst, 'reload schema';"; } | PSQL -tA 2>&1 | grep -v NOTICE || { echo "HATA: uygulanamadı, geri alındı"; exit 1; }
    echo "UYGULANDI. Geri almak için: bash $0 geri";;
  geri) PSQL -tA -c "begin; drop trigger if exists trg_ko_buff_bolge on ko98.characters; drop function if exists ko98.buff_giris(bigint); drop function if exists ko98._ko_buff_bolge_trg(); drop function if exists ko98._ko_esya_disi_buff_sil(bigint); commit; notify pgrst, 'reload schema';" && echo "GERİ ALINDI.";;
  *) echo "kullanım: bash $0 [test|uygula|geri]";;
esac
