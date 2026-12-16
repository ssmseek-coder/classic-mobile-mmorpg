#!/usr/bin/env bash
# ASGARD oyun sunucusu — ilk kurulum (Ubuntu 24.04 LTS, root olarak bir kez çalıştırılır).
# Kullanım:  bash kurulum.sh "ssh-ed25519 AAAA... deploy-anahtari"
# Argüman: GitHub Actions'ın bağlanacağı GENEL anahtar (gizli anahtar sunucuya konmaz).
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "root olarak çalıştır"; exit 1; }
GENEL_ANAHTAR="${1:-}"
[ -n "$GENEL_ANAHTAR" ] || { echo "genel anahtar argümanı gerekli"; exit 1; }

export DEBIAN_FRONTEND=noninteractive
apt-get update -y && apt-get upgrade -y
apt-get install -y curl ca-certificates gnupg ufw fail2ban unattended-upgrades rsync logrotate

# Node.js 22 (NodeSource)
if ! command -v node >/dev/null || ! node -v | grep -q '^v22'; then
  curl -fsSL https://deb.nodesource.com/setup_22.x | bash -
  apt-get install -y nodejs
fi

# kullanıcılar
id oyun >/dev/null 2>&1 || useradd --system --create-home --home-dir /opt/asgard --shell /usr/sbin/nologin oyun
id deploy >/dev/null 2>&1 || useradd --create-home --shell /bin/bash deploy
install -d -m 700 -o deploy -g deploy /home/deploy/.ssh
echo "$GENEL_ANAHTAR" > /home/deploy/.ssh/authorized_keys
chown deploy:deploy /home/deploy/.ssh/authorized_keys; chmod 600 /home/deploy/.ssh/authorized_keys
chmod 755 /opt/asgard
install -d -m 755 -o deploy -g oyun /opt/asgard/uygulama

# ortam dosyası (SUPABASE_URL ve SUPABASE_ANON_KEY'i sonra sen / ben doldururuz)
install -d -m 750 -o root -g oyun /etc/asgard
[ -f /etc/asgard/ortam.env ] || cat > /etc/asgard/ortam.env <<'EOF'
PORT=8080
SUPABASE_URL=
SUPABASE_ANON_KEY=
EOF
chown root:oyun /etc/asgard/ortam.env; chmod 640 /etc/asgard/ortam.env

# systemd servisi
cat > /etc/systemd/system/asgard.service <<'EOF'
[Unit]
Description=ASGARD oyun sunucusu
After=network-online.target
Wants=network-online.target
[Service]
User=oyun
Group=oyun
WorkingDirectory=/opt/asgard/uygulama
EnvironmentFile=/etc/asgard/ortam.env
ExecStart=/usr/bin/node src/index.js
Restart=always
RestartSec=2
LimitNOFILE=65535
NoNewPrivileges=true
ProtectSystem=full
PrivateTmp=true
[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload; systemctl enable asgard

# deploy kullanıcısı yalnız bu komutlara sudo yetkisi alır
cat > /etc/sudoers.d/asgard-deploy <<'EOF'
deploy ALL=(root) NOPASSWD: /usr/bin/systemctl restart asgard, /usr/bin/systemctl status asgard, /usr/bin/systemctl is-active asgard, /usr/bin/journalctl -u asgard *, /usr/bin/chown -R deploy\:oyun /opt/asgard/uygulama
EOF
chmod 440 /etc/sudoers.d/asgard-deploy; visudo -cf /etc/sudoers.d/asgard-deploy

# güvenlik duvarı: SSH (22) ve oyun portu (8080). Cloudflare arkasına alınınca 8080 yalnız Cloudflare IP'lerine kısıtlanır.
ufw default deny incoming; ufw default allow outgoing
ufw allow 22/tcp; ufw allow 8080/tcp
ufw --force enable

# fail2ban (SSH deneme saldırıları) ve otomatik güvenlik güncellemesi
systemctl enable --now fail2ban
dpkg-reconfigure -f noninteractive unattended-upgrades

# günlük boyutu sınırı (disk dolmasın)
mkdir -p /etc/systemd/journald.conf.d
printf '[Journal]\nSystemMaxUse=500M\nMaxRetentionSec=14day\n' > /etc/systemd/journald.conf.d/sinir.conf
systemctl restart systemd-journald

# 2 GB takas (bellek tepelerinde süreç ölmesin)
if ! swapon --show | grep -q swapfile; then fallocate -l 2G /swapfile; chmod 600 /swapfile; mkswap /swapfile; swapon /swapfile; echo '/swapfile none swap sw 0 0' >> /etc/fstab; fi

echo "KURULUM TAMAM. Node: $(node -v). Sıradaki: GitHub'dan 'Sunucu' iş akışıyla yayın (deploy)."
