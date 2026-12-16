#!/usr/bin/env bash
# ASGARD — yeni kurulumda Realtime tanılama (okuma amaçlı; hiçbir şeyi değiştirmez). Çıktı: /opt/asgard/realtime-log.txt (root)
set -uo pipefail
[ "$(id -u)" = 0 ] || { echo "root olarak çalıştırın"; exit 1; }
{
  echo "zaman=$(date -u +%FT%TZ)"
  echo "--- konteynerler"; docker ps --format '{{.Names}} {{.Status}}' | grep -i realtime
  echo "--- tenant limitleri"
  docker exec supabase-db psql -U supabase_admin -d postgres -tA -F' | ' -c "select external_id, max_concurrent_users, max_events_per_second, max_joins_per_second, max_channels_per_client, max_bytes_per_second, private_only from _realtime.tenants" 2>&1 | head -5
  echo "--- realtime günlüğü (son 400 satırdan uyarı/hata/limit, gizli bilgi süzülmüş)"
  docker logs --tail 400 realtime-dev.supabase-realtime 2>&1 | grep -iE "error|warn|limit|too many|reject|exceed|closed|unauthor|forbid" | sed -E 's/(apikey|token|jwt|secret)[=: "]+[A-Za-z0-9._-]{12,}/\1=***/Ig' | cut -c1-220 | tail -50
} > /opt/asgard/realtime-log.txt 2>&1
chmod 644 /opt/asgard/realtime-log.txt
echo "BITTI. Rapor: /opt/asgard/realtime-log.txt"
