#!/usr/bin/env bash
# ASGARD — veri-kopyala.sh sonrası düzeltme: hesaplardan önce yüklendiği için eklenemeyen 4 yabancı anahtarı ekler
# ve yeni taraftaki yapı sayımlarını rapor eder. Eski Supabase'e BAĞLANMAZ. (root)
set -uo pipefail
[ "$(id -u)" = 0 ] || { echo "root olarak çalıştırın"; exit 1; }
HEDEF() { docker exec -i supabase-db psql -U supabase_admin -d postgres -q -v ON_ERROR_STOP=0 "$@"; }
HEDEF <<'SQL'
alter table ko98.account_premium add constraint account_premium_owner_fkey foreign key (owner) references auth.users(id) on delete cascade;
alter table ko98.account_premium_settings add constraint account_premium_settings_owner_fkey foreign key (owner) references auth.users(id) on delete cascade;
alter table ko98.characters add constraint characters_owner_fkey foreign key (owner) references auth.users(id) on delete cascade;
alter table ko98.profiles add constraint profiles_id_fkey foreign key (id) references auth.users(id) on delete cascade;
SQL
{
  echo "zaman=$(date -u +%FT%TZ)"
  HEDEF -tA -c "select 'index='||count(*) from pg_indexes where schemaname in ('ko98','private') union all select 'constraint='||count(*) from pg_constraint c join pg_namespace n on n.oid=c.connamespace where n.nspname in ('ko98','private') union all select 'trigger='||count(*) from pg_trigger t join pg_class c on c.oid=t.tgrelid join pg_namespace n on n.oid=c.relnamespace where not t.tgisinternal and n.nspname in ('ko98','private') union all select 'policy='||count(*) from pg_policies where schemaname in ('ko98','private') union all select 'rls_tablo='||count(*) from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='ko98' and c.relkind='r' and c.relrowsecurity union all select 'view='||count(*) from pg_views where schemaname in ('ko98','private') union all select 'sequence='||count(*) from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname in ('ko98','private') and c.relkind='S' union all select 'tablo_acl='||count(*) from information_schema.table_privileges where table_schema='ko98' and grantee in ('anon','authenticated','service_role') union all select 'kolon_acl='||count(*) from information_schema.column_privileges where table_schema='ko98' and grantee in ('anon','authenticated','service_role') union all select 'fn_acl='||count(*) from information_schema.routine_privileges where routine_schema='ko98' and grantee in ('anon','authenticated','service_role')"
  echo "auth_users=$(HEDEF -tA -c 'select count(*) from auth.users' | tr -d '[:space:]')"
  echo "rest_sema=$(grep '^PGRST_DB_SCHEMAS=' /opt/supabase-yeni/.env)"
} > /opt/asgard/kopya-rapor2.txt 2>&1
chmod 644 /opt/asgard/kopya-rapor2.txt
echo "BITTI. Rapor: /opt/asgard/kopya-rapor2.txt"
