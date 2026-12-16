#!/usr/bin/env bash
# ASGARD — yeni veritabanı ayarları (8 GB RAM / 6 çekirdek VDS; veri ~70 MB). Yalnız YENİ kuruluma dokunur. (root)
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "root olarak çalıştırın"; exit 1; }
P() { docker exec -i supabase-db psql -U supabase_admin -d postgres -q -tA "$@"; }
P <<'SQL'
alter system set shared_buffers = '512MB';
alter system set effective_cache_size = '3GB';
alter system set work_mem = '16MB';
alter system set maintenance_work_mem = '128MB';
alter system set track_functions = 'pl';
alter system set random_page_cost = 1.1;
alter system set checkpoint_completion_target = 0.9;
SQL
echo "Veritabanı yeniden başlatılıyor (yalnız yeni kurulum)..."
docker restart supabase-db >/dev/null
for i in $(seq 1 40); do P -c 'select 1' >/dev/null 2>&1 && break; sleep 2; done
{
  echo "zaman=$(date -u +%FT%TZ)"
  for k in shared_buffers effective_cache_size work_mem track_functions max_connections; do echo "$k=$(P -c "show $k")"; done
} > /opt/asgard/db-ayar.txt
chmod 644 /opt/asgard/db-ayar.txt
cat /opt/asgard/db-ayar.txt
echo "BITTI."
