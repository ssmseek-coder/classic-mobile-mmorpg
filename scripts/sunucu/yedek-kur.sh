#!/usr/bin/env bash
# ASGARD — veritabanı yedekleme (VDS'teki yeni Supabase). Her 6 saatte bir tam yedek, 7 gün saklanır. (root)
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "root olarak çalıştırın"; exit 1; }
mkdir -p /var/backups/asgard; chmod 755 /var/backups/asgard

cat > /usr/local/sbin/asgard-yedek.sh <<'EOF'
#!/bin/bash
# tam veritabanı yedeği (özel biçim, sıkıştırılmış) + roller/ayarlar + .env (gizli, yalnız root okur)
set -euo pipefail
D=/var/backups/asgard; T=$(date -u +%Y%m%d-%H%M%S)
docker exec supabase-db pg_dump -U supabase_admin -d postgres -Fc -Z 6 > "$D/db-$T.dump.tmp"
mv "$D/db-$T.dump.tmp" "$D/db-$T.dump"
docker exec supabase-db pg_dumpall -U supabase_admin --globals-only > "$D/roller-$T.sql" 2>/dev/null || true
cp /opt/supabase-yeni/.env "$D/env-$T.bak"
chmod 600 "$D"/*-"$T".* ; chmod 644 "$D/db-$T.dump" 2>/dev/null || true
# 7 günden eskileri sil
find "$D" -type f -mtime +7 -delete
# doğrulama: yedek okunabilir mi (içindekileri listele, sayısını yaz)
N=$(docker exec -i supabase-db pg_restore -l < "$D/db-$T.dump" | wc -l)
echo "$(date -u +%FT%TZ) yedek=db-$T.dump boyut=$(stat -c %s "$D/db-$T.dump") ogeler=$N" >> "$D/gunluk.txt"
chmod 644 "$D/gunluk.txt"
EOF
chmod 700 /usr/local/sbin/asgard-yedek.sh

cat > /etc/systemd/system/asgard-yedek.service <<'EOF'
[Unit]
Description=ASGARD veritabani yedegi
After=docker.service
[Service]
Type=oneshot
ExecStart=/usr/local/sbin/asgard-yedek.sh
EOF
cat > /etc/systemd/system/asgard-yedek.timer <<'EOF'
[Unit]
Description=ASGARD yedek (6 saatte bir)
[Timer]
OnCalendar=*-*-* 00,06,12,18:15:00
Persistent=true
[Install]
WantedBy=timers.target
EOF
systemctl daemon-reload
systemctl enable --now asgard-yedek.timer
echo "Ilk yedek aliniyor..."
systemctl start asgard-yedek.service
sleep 1
tail -2 /var/backups/asgard/gunluk.txt
echo "BITTI. Yedekler: /var/backups/asgard  (zamanlayici: systemctl list-timers asgard-yedek.timer)"
