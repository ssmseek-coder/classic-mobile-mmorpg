#!/usr/bin/env bash
# ASGARD — GEÇİŞ: canlı oyun sunucusunu (asgard, :8080) YENİ veritabanına çevirir; deneme örneğini (asgard-yeni) kapatır. (root)
# Önkoşul: veri-kopyala.sh son kez çalıştırılmış ve raporu doğrulanmış olmalı. Anahtarlar ekrana basılmaz.
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "root olarak çalıştırın"; exit 1; }
[ -f /etc/asgard/ortam-yeni.env ] || { echo "HATA: önce yeni-sunucu.sh çalışmış olmalı"; exit 1; }
cp -a /etc/asgard/ortam.env /etc/asgard/ortam.env.eski-$(date +%Y%m%d-%H%M%S)
NEW=$(grep -E '^(SUPABASE_URL|SUPABASE_ANON_KEY|SUPABASE_SECRET)=' /etc/asgard/ortam-yeni.env)
DIGER=$(grep -vE '^(SUPABASE_URL|SUPABASE_ANON_KEY|SUPABASE_SECRET)=' /etc/asgard/ortam.env || true)
umask 027
printf '%s\n%s\n' "$DIGER" "$NEW" | grep -v '^$' > /etc/asgard/ortam.env.yeni
mv /etc/asgard/ortam.env.yeni /etc/asgard/ortam.env
chown root:oyun /etc/asgard/ortam.env; chmod 640 /etc/asgard/ortam.env
systemctl stop asgard-yeni 2>/dev/null || true
systemctl disable asgard-yeni 2>/dev/null || true
systemctl restart asgard
sleep 3
echo "asgard: $(systemctl is-active asgard)"
echo "ortam anahtarlari (degerler gizli): $(cut -d= -f1 /etc/asgard/ortam.env | tr '\n' ' ')"
echo "SUPABASE_URL=$(grep '^SUPABASE_URL=' /etc/asgard/ortam.env | cut -d= -f2-)"
curl -s -m 5 127.0.0.1:8080/saglik | cut -c1-300; echo
echo BITTI.
