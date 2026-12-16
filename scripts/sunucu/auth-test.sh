#!/bin/bash
# Yeni Supabase Auth denemesi: kayıt, giriş, zayıf şifre. Gizli anahtar kullanmaz (yalnız herkese açık anahtar).
K=$(grep '^SUPABASE_PUBLISHABLE_KEY=' /opt/asgard/supabase-bilgi.txt | cut -d= -f2)
U=https://api.euroko.pro
T=$(date +%s)
E1="authtest$T@koweb.local"; P='Deneme-Sifre-2026!x'
echo "--- 1) kayit (guclu sifre)"
curl -s -m 20 -w '\nHTTP %{http_code}\n' -X POST "$U/auth/v1/signup" -H "apikey: $K" -H 'Content-Type: application/json' -d "{\"email\":\"$E1\",\"password\":\"$P\",\"data\":{\"account\":\"authtest$T\"}}" | sed -E 's/"(access_token|refresh_token)":"[^"]*"/"\1":"..."/g' | cut -c1-400
echo "--- 2) giris (dogru sifre)"
curl -s -m 20 -w '\nHTTP %{http_code}\n' -X POST "$U/auth/v1/token?grant_type=password" -H "apikey: $K" -H 'Content-Type: application/json' -d "{\"email\":\"$E1\",\"password\":\"$P\"}" | sed -E 's/"(access_token|refresh_token)":"[^"]*"/"\1":"..."/g' | cut -c1-300
echo "--- 3) giris (yanlis sifre) 400 beklenir"
curl -s -m 20 -w '\nHTTP %{http_code}\n' -X POST "$U/auth/v1/token?grant_type=password" -H "apikey: $K" -H 'Content-Type: application/json' -d "{\"email\":\"$E1\",\"password\":\"yanlis-sifre\"}" | cut -c1-200
echo "--- 4) kayit (zayif sifre 123) 422 beklenir"
curl -s -m 20 -w '\nHTTP %{http_code}\n' -X POST "$U/auth/v1/signup" -H "apikey: $K" -H 'Content-Type: application/json' -d "{\"email\":\"authzayif$T@koweb.local\",\"password\":\"123\"}" | cut -c1-250
echo "--- 5) hesap tablosu kaydi (ko98.hesaplar/profil) olustu mu"
docker exec supabase-db psql -U supabase_admin -d postgres -Atc "select count(*) from auth.users where email like 'authtest%@koweb.local'" 2>&1 | head -3
echo "--- test hesabi: $E1 (devirde yeniden kopyalamada silinecek)"
