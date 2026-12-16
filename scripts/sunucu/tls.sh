#!/usr/bin/env bash
# Oyun sunucusu için HTTPS/WSS (Caddy + otomatik Let's Encrypt). Root olarak bir kez çalıştırılır.
# Kullanım:  bash tls.sh ws.euroko.pro
# ÖN KOŞUL: alan adının DNS A kaydı bu sunucunun IP'sine işaret etmeli ve Cloudflare'de "DNS only" (gri bulut) olmalı.
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "root olarak çalıştır"; exit 1; }
ALAN="${1:-}"; [ -n "$ALAN" ] || { echo "alan adı gerekli"; exit 1; }
export DEBIAN_FRONTEND=noninteractive
apt-get install -y debian-keyring debian-archive-keyring apt-transport-https curl gpg
curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/gpg.key' | gpg --dearmor --yes -o /usr/share/keyrings/caddy-stable-archive-keyring.gpg
curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/debian.deb.txt' > /etc/apt/sources.list.d/caddy-stable.list
apt-get update -y && apt-get install -y caddy
cat > /etc/caddy/Caddyfile <<EOF
$ALAN {
    reverse_proxy 127.0.0.1:8080
}
EOF
ufw allow 80/tcp; ufw allow 443/tcp
systemctl enable --now caddy; systemctl reload caddy || systemctl restart caddy
echo "TLS KURULDU. Sıradaki: https://$ALAN/saglik adresini tarayıcıda aç."
