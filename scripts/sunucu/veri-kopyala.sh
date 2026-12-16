#!/usr/bin/env bash
# ASGARD — Aşama 2: ESKİ Supabase'teki oyun verisini (ko98 + private şemaları, hesaplar) VDS'teki yeni kuruluma KOPYALAR.
# Eski veritabanından yalnız OKUR. Bağlantı dizesi gizli istemden alınır, hiçbir yere yazılmaz.
# Kullanım (root): bash veri-kopyala.sh      (yeniden çalıştırılabilir: yeni taraftaki ko98/private silinip baştan yüklenir)
set -uo pipefail
[ "$(id -u)" = 0 ] || { echo "root olarak çalıştırın"; exit 1; }
cd /opt/supabase-yeni || { echo "önce supabase-kur.sh çalışmalı"; exit 1; }
docker ps --format '{{.Names}}' | grep -qx supabase-db || { echo "supabase-db çalışmıyor"; exit 1; }

echo "Eski Supabase bağlantı dizesini yapıştırın (Project Settings → Database → Connection string → Session pooler)."
echo "Yazdığınız ekranda görünmez. [YOUR-PASSWORD] yerine veritabanı şifresini yazmış olmalısınız."
read -r -s -p "Bağlantı dizesi: " KAYNAK; echo
case "$KAYNAK" in postgres://*|postgresql://*) ;; *) echo "Geçersiz biçim (postgresql://... olmalı)"; exit 1 ;; esac

HEDEF() { docker exec -i supabase-db psql -U supabase_admin -d postgres -q -v ON_ERROR_STOP=0 "$@"; }
DUMP()  { docker exec -i -e K="$KAYNAK" supabase-db sh -c 'pg_dump "$K" "$@"' sh "$@"; }
SORGU() { docker exec -i -e K="$KAYNAK" supabase-db sh -c 'psql "$K" -tA -c "$1"' sh "$1"; }
HATA=/opt/asgard/kopya-hata.log; RAPOR=/opt/asgard/kopya-rapor.txt; : > "$HATA"

echo "[1/7] Sürüm kontrolü"
SK=$(SORGU 'show server_version_num' 2>>"$HATA" | tr -d '[:space:]' || true); HK=$(HEDEF -tA -c 'show server_version_num' | tr -d '[:space:]' || true)
echo "  eski=$SK  yeni=$HK"
[ -n "$SK" ] || { echo "Eski veritabanına bağlanılamadı (dize/şifre/ağ). Hata:"; sed -E 's#://[^@ ]*@#://***@#g' "$HATA" | tail -5 | cut -c1-300; exit 1; }
[ "$(( ${HK:-0} / 10000 ))" -ge "$(( SK / 10000 ))" ] || { echo "Yeni ana sürüm eskiden düşük; dur. (eski=$SK yeni=$HK)"; exit 1; }   # yalnız ANA sürüm önemli (17.6 ← 17.12 sorunsuz)

echo "[2/7] Yeni tarafta eski ko98/private temizleniyor"
HEDEF -c 'drop schema if exists ko98 cascade; drop schema if exists private cascade;' 2>>"$HATA"

echo "[3/7] Hesaplar (auth.users, auth.identities) kopyalanıyor"
HEDEF -c 'truncate auth.identities, auth.users cascade;' 2>>"$HATA"   # ko98 bu noktada yok: hesaplar önce yüklenir (yabancı anahtarlar için)
DUMP --data-only --column-inserts --rows-per-insert=100 --disable-triggers -t auth.users -t auth.identities 2>>"$HATA" | HEDEF 2>>"$HATA" >/dev/null

echo "[4/7] Oyun şeması (ko98 + private) kopyalanıyor"
DUMP --no-owner --schema=ko98 --schema=private 2>>"$HATA" | HEDEF 2>>"$HATA" >/dev/null

echo "[5/7] Tetikleyiciler, Realtime yayını, PostgREST şeması"
HEDEF 2>>"$HATA" <<'SQL'
create trigger hizli_kayit_onay before insert on auth.users for each row execute function private.hizli_kayit_onay();
create trigger on_auth_user_created after insert on auth.users for each row execute function private.handle_new_user();
alter publication supabase_realtime set table ko98.alim_items, ko98.announcements, ko98.arazi_parca, ko98.duello, ko98.dunya_objeleri, ko98.gm_bildirim, ko98.inventory, ko98.kral, ko98.kral_duyuru, ko98.loot_boxes, ko98.mail, ko98.merchant_items, ko98.merchant_stalls, ko98.mob_instances, ko98.muhafizlar, ko98.npc_placements, ko98.oyun_saati, ko98.parti_davet, ko98.parti_uye, ko98.pm_mesaj, ko98.reklam_alanlari, ko98.spawners, ko98.takas, ko98.towers;
SQL
if grep -q '^PGRST_DB_SCHEMAS=' .env; then sed -i 's|^PGRST_DB_SCHEMAS=.*|PGRST_DB_SCHEMAS=public,storage,graphql_public,ko98|' .env; else echo 'PGRST_DB_SCHEMAS=public,storage,graphql_public,ko98' >> .env; fi
sh run.sh recreate rest >/dev/null 2>>"$HATA" || true
HEDEF -c "select pg_notify('pgrst','reload schema'), pg_notify('pgrst','reload config');" >/dev/null 2>>"$HATA"

echo "[6/7] Zamanlanmış iş (pazar çevrimdışı kapatma, 5 sn'de bir)"
HEDEF 2>>"$HATA" <<'SQL' || true
create extension if not exists pg_cron;
select cron.schedule('pazar_cevrimdisi_kapat', '5 seconds', 'select ko98.pazar_cevrimdisi_kapat()');
SQL

echo "[7/7] Rapor"
{
  echo "zaman=$(date -u +%FT%TZ)"; echo "eski_surum_no=$SK yeni_surum_no=$HK"
  echo "hata_satiri=$(grep -ciE 'error|fatal' "$HATA" || true)"
  echo "--- yeni taraf sayim (tablo=satir)"
  HEDEF -tA -c "select table_name||'='||(xpath('/row/c/text()', query_to_xml(format('select count(*) c from %I.%I', table_schema, table_name), false, true, '')))[1]::text from information_schema.tables where table_schema='ko98' and table_type='BASE TABLE' order by 1"
  echo "auth_users=$(HEDEF -tA -c 'select count(*) from auth.users' | tr -d '[:space:]')"
  echo "ko98_fonksiyon=$(HEDEF -tA -c "select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='ko98'" | tr -d '[:space:]')"
  echo "--- hata kaydi (ilk 40 satir, gizli bilgi icermez)"
  grep -iE 'error|fatal' "$HATA" | cut -c1-220 | head -40
} > "$RAPOR" 2>&1
chmod 644 "$RAPOR" "$HATA"
unset KAYNAK K
echo "BITTI. Rapor: $RAPOR  (hata kaydı: $HATA). Eski Supabase'te hiçbir şey değiştirilmedi."
