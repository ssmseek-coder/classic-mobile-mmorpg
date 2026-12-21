#!/bin/bash
# iyzico anahtarlarını oyun sunucusuna ekler (anahtarlar ekranda görünmez, kimseye gönderilmez). Kullanım (root):  bash odeme-anahtar.sh
# Önce iyzico panelinden API Anahtarı ve Güvenlik Anahtarı'nı al. Deneme için sandbox anahtarı kullan (sandbox-merchant.iyzipay.com).
set -e
F=/etc/asgard/ortam.env
[ -f "$F" ] || { echo "HATA: $F yok"; exit 1; }
echo "1) Deneme (sandbox)   2) Gerçek ödeme (canlı)"; read -r -p "Seçim [1/2]: " S
case "$S" in 1) U=https://sandbox-api.iyzipay.com ;; 2) U=https://api.iyzipay.com ;; *) echo "iptal"; exit 1 ;; esac
read -r -s -p "iyzico API Anahtarı (yazdıkların görünmez): " A; echo
read -r -s -p "iyzico Güvenlik Anahtarı (Secret Key): " G; echo
[ -n "$A" ] && [ -n "$G" ] || { echo "HATA: anahtar boş"; exit 1; }
cp -a "$F" "$F.yedek-$(date +%Y%m%d-%H%M%S)"
grep -vE '^(IYZICO_API_KEY|IYZICO_SECRET_KEY|IYZICO_URL)=' "$F" > "$F.yeni" || true
printf 'IYZICO_API_KEY=%s\nIYZICO_SECRET_KEY=%s\nIYZICO_URL=%s\n' "$A" "$G" "$U" >> "$F.yeni"
chown root:oyun "$F.yeni"; chmod 640 "$F.yeni"; mv "$F.yeni" "$F"
unset A G
systemctl restart asgard && sleep 2 && systemctl is-active asgard && echo "TAMAM: iyzico ($U) etkin"
