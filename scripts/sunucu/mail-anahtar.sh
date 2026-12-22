#!/bin/bash
# Site iletişim formunun e-posta göndermesi için Gmail hesabını ayarlar (şifre ekranda görünmez, kimseye gönderilmez).
# Gmail'de 2 adımlı doğrulama açık olmalı; şifre olarak Google Hesabı > Güvenlik > Uygulama şifreleri'nden alınan 16 haneli şifre kullanılır.
# Kullanım (root):  bash mail-anahtar.sh
set -e
F=/etc/asgard/ortam.env
[ -f "$F" ] || { echo "HATA: $F yok"; exit 1; }
read -r -p "Gönderen Gmail adresi (ör. ssmseek@gmail.com): " U
read -r -s -p "Gmail uygulama şifresi (16 hane, görünmez): " P; echo
read -r -p "Mesajların geleceği adres [ssmseek@gmail.com]: " A; A=${A:-ssmseek@gmail.com}
P=${P// /}
[ -n "$U" ] && [ -n "$P" ] || { echo "HATA: boş alan"; exit 1; }
cp -a "$F" "$F.yedek-$(date +%Y%m%d-%H%M%S)"
grep -vE '^(SMTP_HOST|SMTP_PORT|SMTP_USER|SMTP_PASS|ILETISIM_ALICI)=' "$F" > "$F.yeni" || true
printf 'SMTP_HOST=smtp.gmail.com\nSMTP_PORT=465\nSMTP_USER=%s\nSMTP_PASS=%s\nILETISIM_ALICI=%s\n' "$U" "$P" "$A" >> "$F.yeni"
unset P
chown root:oyun "$F.yeni"; chmod 640 "$F.yeni"; mv "$F.yeni" "$F"
systemctl restart asgard && sleep 2 && systemctl is-active asgard && echo "TAMAM: iletişim e-postası etkin"
