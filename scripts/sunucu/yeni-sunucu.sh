#!/usr/bin/env bash
# ASGARD — oyun sunucusunun YENİ veritabanına bağlı DENEME örneği (asgard-yeni, 127.0.0.1:8091). (root)
# Canlı servise (asgard, :8080) dokunmaz; dışarıya açılmaz. Anahtarlar sunucuda .env'den okunur, ekrana basılmaz.
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "root olarak çalıştırın"; exit 1; }
ENVF=/opt/supabase-yeni/.env
g() { grep -E "^$1=" "$ENVF" | head -1 | cut -d= -f2- | tr -d '"' || true; }
PUB=$(g SUPABASE_PUBLISHABLE_KEY); [ -n "$PUB" ] || PUB=$(g ANON_KEY)
SEC=$(g SUPABASE_SECRET_KEY);      [ -n "$SEC" ] || SEC=$(g SERVICE_ROLE_KEY)
[ -n "$PUB" ] && [ -n "$SEC" ] || { echo "HATA: .env'de anahtar bulunamadı"; exit 1; }
install -d -m 755 /etc/asgard
umask 027
cat > /etc/asgard/ortam-yeni.env <<EOF
PORT=8091
HOST=127.0.0.1
SUPABASE_URL=http://127.0.0.1:8000
SUPABASE_ANON_KEY=$PUB
SUPABASE_SECRET=$SEC
EOF
chown root:oyun /etc/asgard/ortam-yeni.env; chmod 640 /etc/asgard/ortam-yeni.env

cat > /etc/systemd/system/asgard-yeni.service <<'EOF'
[Unit]
Description=ASGARD oyun sunucusu (YENI veritabani denemesi)
After=network-online.target docker.service
[Service]
User=oyun
Group=oyun
WorkingDirectory=/opt/asgard/uygulama
EnvironmentFile=/etc/asgard/ortam-yeni.env
ExecStart=/usr/bin/node src/index.js
Restart=on-failure
RestartSec=2
LimitNOFILE=65535
NoNewPrivileges=true
ProtectSystem=full
PrivateTmp=true
EOF
systemctl daemon-reload
systemctl restart asgard-yeni
sleep 3
{
echo "== asgard-yeni: $(systemctl is-active asgard-yeni)"
echo "== saglik (8091):"; curl -s -m 5 127.0.0.1:8091/saglik; echo
echo "== yeni DB okuma (service anahtari, ko98.mob_instances):"
curl -s -m 8 -o /dev/null -w 'HTTP %{http_code}\n' "http://127.0.0.1:8000/rest/v1/mob_instances?select=id&limit=1" -H "apikey: $SEC" -H "Authorization: Bearer $SEC" -H "Accept-Profile: ko98"
echo "== sv_ fonksiyonlari service_role icin acik, anon icin kapali mi:"
curl -s -m 8 -o /dev/null -w 'anon -> HTTP %{http_code} (401/403/404 beklenir)\n' -X POST "http://127.0.0.1:8000/rest/v1/rpc/sv_mob_attack" -H "apikey: $PUB" -H "Content-Profile: ko98" -H 'Content-Type: application/json' -d '{}'
curl -s -m 8 -w '\nservice -> HTTP %{http_code} (400 = parametre eksik, yani fonksiyon var)\n' -X POST "http://127.0.0.1:8000/rest/v1/rpc/sv_mob_attack" -H "apikey: $SEC" -H "Authorization: Bearer $SEC" -H "Content-Profile: ko98" -H 'Content-Type: application/json' -d '{}' | cut -c1-200
} | tee /opt/asgard/yeni-sunucu-rapor.txt
chmod 644 /opt/asgard/yeni-sunucu-rapor.txt
echo BITTI.
