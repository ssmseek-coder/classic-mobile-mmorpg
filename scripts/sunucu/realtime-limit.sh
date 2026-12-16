#!/usr/bin/env bash
# ASGARD — yeni kurulumda Realtime limitlerini oyun için yükseltir (yalnız YENİ kurulum). (root)
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "root olarak çalıştırın"; exit 1; }
P() { docker exec -i supabase-db psql -U supabase_admin -d postgres -q -tA "$@"; }
echo "Önce:"; P -F' | ' -c "select external_id, max_concurrent_users, max_events_per_second, max_joins_per_second, max_channels_per_client, max_bytes_per_second from _realtime.tenants"
P -c "update _realtime.tenants set max_concurrent_users=2000, max_events_per_second=20000, max_joins_per_second=2000, max_channels_per_client=200, max_bytes_per_second=50000000 where external_id='realtime-dev'"
docker restart realtime-dev.supabase-realtime >/dev/null
sleep 8
echo "Sonra:"; P -F' | ' -c "select external_id, max_concurrent_users, max_events_per_second, max_joins_per_second, max_channels_per_client, max_bytes_per_second from _realtime.tenants"
echo "BITTI. İki karakterle ?yeni=1 ile tekrar deneyin (sekmeleri kapatıp açın)."
