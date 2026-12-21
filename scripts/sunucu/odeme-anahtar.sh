#!/bin/bash
# Ödeme anahtarlarını oyun sunucusuna ekler (yazdıkların ekranda görünmez, kimseye gönderilmez). Kullanım (root):  bash odeme-anahtar.sh
set -e
F=/etc/asgard/ortam.env
[ -f "$F" ] || { echo "HATA: $F yok"; exit 1; }
echo "Ödeme sistemi:  1) PayTR   2) iyzico"; read -r -p "Seçim [1/2]: " T
cp -a "$F" "$F.yedek-$(date +%Y%m%d-%H%M%S)"
if [ "$T" = "1" ]; then
  echo "PayTR paneli > Bilgi sayfasındaki Mağaza No, Mağaza Parola, Mağaza Gizli Anahtar"
  read -r -p "Mağaza No (merchant_id): " I
  read -r -s -p "Mağaza Parola (merchant_key, görünmez): " K; echo
  read -r -s -p "Mağaza Gizli Anahtar (merchant_salt, görünmez): " S; echo
  read -r -p "Test modu mu? (e = deneme ödemeleri / h = gerçek) [e/h]: " M
  [ -n "$I" ] && [ -n "$K" ] && [ -n "$S" ] || { echo "HATA: boş alan"; exit 1; }
  TM=0; [ "$M" = "e" ] && TM=1
  grep -vE '^(PAYTR_MERCHANT_ID|PAYTR_MERCHANT_KEY|PAYTR_MERCHANT_SALT|PAYTR_TEST)=' "$F" > "$F.yeni" || true
  printf 'PAYTR_MERCHANT_ID=%s\nPAYTR_MERCHANT_KEY=%s\nPAYTR_MERCHANT_SALT=%s\nPAYTR_TEST=%s\n' "$I" "$K" "$S" "$TM" >> "$F.yeni"
  unset K S
elif [ "$T" = "2" ]; then
  echo "1) Deneme (sandbox)   2) Gerçek ödeme"; read -r -p "Seçim [1/2]: " S2
  case "$S2" in 1) U=https://sandbox-api.iyzipay.com ;; 2) U=https://api.iyzipay.com ;; *) echo "iptal"; exit 1 ;; esac
  read -r -s -p "iyzico API Anahtarı (görünmez): " A; echo
  read -r -s -p "iyzico Güvenlik Anahtarı (görünmez): " G; echo
  [ -n "$A" ] && [ -n "$G" ] || { echo "HATA: anahtar boş"; exit 1; }
  grep -vE '^(IYZICO_API_KEY|IYZICO_SECRET_KEY|IYZICO_URL)=' "$F" > "$F.yeni" || true
  printf 'IYZICO_API_KEY=%s\nIYZICO_SECRET_KEY=%s\nIYZICO_URL=%s\n' "$A" "$G" "$U" >> "$F.yeni"
  unset A G
else echo "iptal"; exit 1; fi
chown root:oyun "$F.yeni"; chmod 640 "$F.yeni"; mv "$F.yeni" "$F"
systemctl restart asgard && sleep 2 && systemctl is-active asgard && echo "TAMAM: ödeme anahtarları etkin"
