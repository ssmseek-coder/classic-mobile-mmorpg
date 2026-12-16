#!/usr/bin/env bash
# ASGARD — Supabase'i (self-host) VDS'e PARALEL kurar. Canlı oyuna ve mevcut Supabase projesine DOKUNMAZ.
# Kullanım (root): bash supabase-kur.sh api.euroko.pro
# Yeniden çalıştırılabilir (idempotent). Gizli anahtarlar yalnız /opt/supabase-yeni/.env içinde (root, 600) kalır.
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "root olarak çalıştırın"; exit 1; }
ALAN="${1:-api.euroko.pro}"
SURUM="self-hosted/v0.8.6"
DIZIN=/opt/supabase-yeni
IP="$(curl -fsS https://api.ipify.org || true)"

echo "[1/7] Docker kuruluyor (Ubuntu paketleri)"
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq docker.io docker-compose-v2 git curl openssl ca-certificates >/dev/null
systemctl enable --now docker

echo "[2/7] Docker'ın yayınladığı portları internete kapatma (ufw'yi atlar): yalnız localhost + Caddy (80/443) erişir"
WAN="$(ip route get 1.1.1.1 | awk '{for(i=1;i<=NF;i++) if($i=="dev"){print $(i+1); exit}}')"
cat > /usr/local/sbin/docker-wan-kapat.sh <<EOF
#!/bin/sh
# WAN'dan konteynerlere yeni bağlantıyı kes (yanıtlara izin var); localhost (Caddy → 127.0.0.1) etkilenmez
iptables -N DOCKER-USER 2>/dev/null || true
iptables -D DOCKER-USER -i $WAN -j DROP 2>/dev/null || true
iptables -D DOCKER-USER -i $WAN -m conntrack --ctstate ESTABLISHED,RELATED -j RETURN 2>/dev/null || true
iptables -I DOCKER-USER -i $WAN -j DROP
iptables -I DOCKER-USER -i $WAN -m conntrack --ctstate ESTABLISHED,RELATED -j RETURN
EOF
chmod 755 /usr/local/sbin/docker-wan-kapat.sh
cat > /etc/systemd/system/docker-wan-kapat.service <<'EOF'
[Unit]
Description=Docker portlarini internete kapat
After=docker.service network-online.target
Requires=docker.service
[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/local/sbin/docker-wan-kapat.sh
[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload; systemctl enable --now docker-wan-kapat.service

echo "[3/7] Supabase dosyaları ($SURUM)"
if [ ! -d "$DIZIN" ]; then
  T="$(mktemp -d)"; cd "$T"
  git clone --filter=blob:none --no-checkout --depth=1 --quiet --branch "$SURUM" https://github.com/supabase/supabase
  cd supabase && git sparse-checkout init --cone && git sparse-checkout set docker && git checkout --quiet && cd ..
  mkdir -p "$DIZIN" && cp -rf supabase/docker/. "$DIZIN"
  cd "$DIZIN" && cp .env.example .env && printf 'ref=%s\n' "$SURUM" > .supabase-version
  rm -rf "$T"
fi
cd "$DIZIN"

echo "[4/7] Gizli anahtarlar + ayarlar"
if ! grep -q '^# ASGARD-AYARLANDI' .env; then
  sh utils/generate-keys.sh --update-env
  sh utils/add-new-auth-keys.sh --update-env
  DASH="Asg$(openssl rand -hex 12)"
  sed -i "s|^SUPABASE_PUBLIC_URL=.*|SUPABASE_PUBLIC_URL=https://$ALAN|; s|^API_EXTERNAL_URL=.*|API_EXTERNAL_URL=https://$ALAN/auth/v1|; s|^SITE_URL=.*|SITE_URL=https://www.euroko.pro|; s|^DASHBOARD_PASSWORD=.*|DASHBOARD_PASSWORD=$DASH|" .env
  echo '# ASGARD-AYARLANDI' >> .env
fi
chmod 600 .env

echo "[5/7] Başlatılıyor (ilk seferde imajlar indirilir, birkaç dakika sürer)"
docker compose pull -q
sh run.sh start

echo "[6/7] Herkese açık bilgi dosyası (gizli anahtar İÇERMEZ)"
mkdir -p /opt/asgard
{
  echo "alan=$ALAN"; echo "surum=$SURUM"; echo "zaman=$(date -u +%FT%TZ)"
  grep -E '^(SUPABASE_PUBLIC_URL|SUPABASE_PUBLISHABLE_KEY)=' .env || true
  echo "--- docker compose ps"; docker compose ps --format 'table {{.Name}}\t{{.Status}}' || true
  echo "--- bellek"; free -m | sed -n 1,2p
} > /opt/asgard/supabase-bilgi.txt
chmod 644 /opt/asgard/supabase-bilgi.txt

echo "[7/7] Caddy (HTTPS) için $ALAN"
if getent hosts "$ALAN" | grep -q "$IP"; then
  if ! grep -q "^$ALAN" /etc/caddy/Caddyfile 2>/dev/null; then
    printf '\n%s {\n\treverse_proxy 127.0.0.1:8000\n}\n' "$ALAN" >> /etc/caddy/Caddyfile
    systemctl reload caddy
  fi
  echo "TAMAM: https://$ALAN hazır olmalı."
else
  echo "UYARI: $ALAN henüz $IP adresine yönlenmiyor. Hostinger DNS'e A kaydı ekleyin ($ALAN → $IP), birkaç dakika bekleyip bu betiği yeniden çalıştırın."
fi
echo "BITTI. Dashboard parolası ve anahtarlar: $DIZIN/.env (root). Bilgi: /opt/asgard/supabase-bilgi.txt"
