#!/usr/bin/env bash
# (k314) Harita / ses / model dosyalarını (Supabase "zones" kovası, 5.512 dosya, ~1,5 GB) eski Supabase projesinden VDS'teki Supabase'e taşır.
# Kullanım (root, VDS'te):  bash depo-tasi.sh            → taşı (yeniden çalıştırılabilir: taşınmış dosyaları atlar)
#                           bash depo-tasi.sh sina       → hiçbir şey yazmadan yalnız erişimi ve durumu gösterir
# Gizli anahtar yalnız /opt/supabase-yeni/.env'den okunur, ekrana yazılmaz.
set -uo pipefail
KIP="${1:-tasi}"
ENVD="${ENVD:-/opt/supabase-yeni/.env}"
LISTE="${LISTE:-/root/zones-liste.tsv}"
ESKI="${ESKI:-https://vjduauwcxpnlxztvjdin.supabase.co/storage/v1/object/public/zones}"
YEREL="${YEREL:-http://127.0.0.1:8000}"
GECICI=/var/tmp/zones-kopya
HATA=/root/zones-hata.txt
PARALEL=8

[ "$(id -u)" = 0 ] || { echo "root olarak çalıştır"; exit 1; }
[ -f "$LISTE" ] || { echo "liste yok: $LISTE"; exit 1; }
KEY=$(grep '^SERVICE_ROLE_KEY=' "$ENVD" | head -1 | cut -d= -f2- | tr -d '"'"'"'')
[ -n "$KEY" ] || { echo "SERVICE_ROLE_KEY bulunamadı ($ENVD)"; exit 1; }
export KEY ESKI YEREL GECICI

TOPLAM=$(grep -c . "$LISTE"); BOYUT=$(awk -F'\t' '{s+=$2} END {print s}' "$LISTE")
echo "liste: $TOPLAM dosya, $((BOYUT / 1048576)) MB"

# 1) eski depo açık mı? (kısıtlıysa 402 / "restricted" döner)
ILK=$(head -1 "$LISTE" | cut -f1)
KOD=$(curl -s -o /tmp/depo-sina.txt -w '%{http_code}' -m 20 "$ESKI/${ILK// /%20}")
echo "eski depo: HTTP $KOD"
if [ "$KOD" != 200 ]; then echo "eski depo kapalı, taşınamaz:"; head -c 300 /tmp/depo-sina.txt; echo; exit 2; fi

# 2) yerel depo erişimi
YKOD=$(curl -s -o /dev/null -w '%{http_code}' -m 10 "$YEREL/storage/v1/bucket" -H "apikey: $KEY" -H "Authorization: Bearer $KEY")
echo "yerel depo (VDS): HTTP $YKOD"
[ "$YKOD" = 200 ] || { echo "yerel depoya erişilemedi"; exit 3; }

if [ "$KIP" = sina ]; then
  VAR=$(curl -s -m 10 "$YEREL/storage/v1/bucket/zones" -H "apikey: $KEY" -H "Authorization: Bearer $KEY" | grep -c '"id":"zones"')
  echo "yerel 'zones' kovası: $([ "$VAR" -gt 0 ] && echo var || echo yok)"; echo "sınama tamam (hiçbir şey yazılmadı)"; exit 0
fi

# 3) herkese açık 'zones' kovası (varsa dokunmaz)
curl -s -o /dev/null -m 10 -X POST "$YEREL/storage/v1/bucket" -H "apikey: $KEY" -H "Authorization: Bearer $KEY" -H 'content-type: application/json' \
  -d '{"id":"zones","name":"zones","public":true,"file_size_limit":104857600}' || true

# 4) dosyaları kopyala: yerelde aynı boyutta varsa atla, yoksa indir → boyutu doğrula → yükle
mkdir -p "$GECICI"; : > "$HATA"
tasi() {
  local ad="$1" boy="$2" tur="${3:-application/octet-stream}" u y t kod
  u="${ad// /%20}"
  y=$(curl -sI -m 20 "$YEREL/storage/v1/object/public/zones/$u" | tr -d '\r' | awk -F': ' 'tolower($1)=="content-length"{print $2}' | tail -1)
  if [ "$y" = "$boy" ]; then echo "ATLA"; return 0; fi
  t=$(mktemp -p "$GECICI")
  for deneme in 1 2 3; do
    kod=$(curl -s -m 300 -o "$t" -w '%{http_code}' "$ESKI/$u")
    [ "$kod" = 200 ] && [ "$(stat -c %s "$t")" = "$boy" ] && break
    kod="indir:$kod"; sleep $((deneme * 2))
  done
  if [ "$kod" != 200 ]; then rm -f "$t"; echo "HATA $ad $kod"; return 0; fi
  kod=$(curl -s -m 300 -o /dev/null -w '%{http_code}' -X POST "$YEREL/storage/v1/object/zones/$u" -H "apikey: $KEY" -H "Authorization: Bearer $KEY" \
    -H "x-upsert: true" -H "content-type: $tur" -H "cache-control: max-age=86400" --data-binary @"$t")
  rm -f "$t"
  if [ "$kod" = 200 ]; then echo "TAMAM"; else echo "HATA $ad yukle:$kod"; fi
}
export -f tasi
SONUC=/tmp/zones-sonuc.txt
tr '\t' '\037' < "$LISTE" | xargs -d '\n' -P "$PARALEL" -I{} bash -c 'IFS=$'"'"'\037'"'"' read -r a b c <<< "$1"; tasi "$a" "$b" "$c"' _ {} > "$SONUC"
grep '^HATA' "$SONUC" > "$HATA" || true
echo "--- sonuç: tamam $(grep -c '^TAMAM' "$SONUC"), zaten vardı $(grep -c '^ATLA' "$SONUC"), hata $(grep -c '^HATA' "$SONUC") / $TOPLAM"
[ -s "$HATA" ] && { echo "hatalı ilk 10 (tamamı $HATA):"; head -10 "$HATA"; echo "aynı komutu yeniden çalıştırınca yalnız eksikler denenir"; }
rmdir "$GECICI" 2>/dev/null || true
