#!/usr/bin/env bash
# ASGARD — eşya SEVİYE şartını kaldırır (yalnız stat şartları kalır): ko98._can_equip içindeki "req_level > seviye" satırı devre dışı. (root)
# Geri almak için: bash seviye-kaldir.sh geri
set -uo pipefail
[ "$(id -u)" = 0 ] || { echo "root olarak çalıştırın"; exit 1; }
PSQL() { docker exec -i supabase-db psql -U supabase_admin -d postgres -q -v ON_ERROR_STOP=1 "$@"; }
SATIR='if it.req_level > c.level then return false; end if;'
KAPALI='-- (seviye şartı kaldırıldı) '
DEF=$(PSQL -tA -c "select pg_get_functiondef(p.oid) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='ko98' and p.proname='_can_equip'") || { echo "HATA: fonksiyon okunamadı"; exit 1; }
[ -n "$DEF" ] || { echo "HATA: _can_equip bulunamadı"; exit 1; }
mkdir -p /opt/asgard/yedek-sql && printf '%s\n' "$DEF" > /opt/asgard/yedek-sql/can_equip-$(date +%Y%m%d-%H%M%S).sql
if [ "${1:-}" = geri ]; then
  YENI=${DEF//"$KAPALI"/}
  YENI=${YENI//"-- (seviye şartı kaldırıldı) "/}
  case "$DEF" in *"$SATIR"*) echo "Seviye şartı zaten açık."; exit 0;; esac
  YENI=$(printf '%s\n' "$DEF" | sed "s|-- (seviye şartı kaldırıldı)|$SATIR|")
else
  case "$DEF" in *"$SATIR"*) ;; *) echo "Seviye şartı zaten kaldırılmış."; exit 0;; esac
  YENI=$(printf '%s\n' "$DEF" | sed "s|$SATIR|-- (seviye şartı kaldırıldı)|")
fi
printf '%s\n' "$YENI" | PSQL || { echo "HATA: uygulanamadı (bir şey değişmedi)"; exit 1; }
SON=$(PSQL -tA -c "select pg_get_functiondef(p.oid) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='ko98' and p.proname='_can_equip'")
case "$SON" in *"$SATIR"*) echo "Durum: seviye şartı AÇIK";; *) echo "Durum: seviye şartı KAPALI (yalnız stat şartı geçerli)";; esac
echo BITTI.
