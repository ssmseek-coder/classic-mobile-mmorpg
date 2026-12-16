#!/usr/bin/env bash
# YENİ veritabanında sv_* fonksiyonları var mı + yerel gecikme. Var olmayan karakterle (-1) çağrılır: veri değişmez. (root)
set -uo pipefail
[ "$(id -u)" = 0 ] || { echo "root olarak çalıştırın"; exit 1; }
SEC=$(grep -E '^SUPABASE_SECRET=' /etc/asgard/ortam-yeni.env | cut -d= -f2-)
U=http://127.0.0.1:8000/rest/v1
H=(-H "apikey: $SEC" -H "Authorization: Bearer $SEC" -H 'Content-Type: application/json' -H 'Content-Profile: ko98' -H 'Accept-Profile: ko98')
MOB=$(curl -s -m 8 "$U/mob_instances?select=id&limit=1" "${H[@]}" | sed -E 's/.*"id":("?[^",}]*"?).*/\1/')
echo "ornek mob id: $MOB"
{
echo "== sv_mob_attack (var olmayan karakter -1):"
curl -s -m 8 -w '\nHTTP %{http_code}\n' -X POST "$U/rpc/sv_mob_attack" "${H[@]}" -d "{\"p_char\":-1,\"p_mob\":$MOB,\"p_x\":0,\"p_z\":0,\"p_mx\":0,\"p_mz\":0}" | cut -c1-300
echo "== sv_skill_use (var olmayan karakter -1):"
curl -s -m 8 -w '\nHTTP %{http_code}\n' -X POST "$U/rpc/sv_skill_use" "${H[@]}" -d "{\"p_char\":-1,\"p_skill\":1,\"p_mob\":$MOB,\"p_x\":0,\"p_z\":0,\"p_mx\":0,\"p_mz\":0}" | cut -c1-300
echo "== gecikme: sv_mob_attack x30 (yerel, ms):"
for i in $(seq 1 30); do curl -s -m 8 -o /dev/null -w '%{time_total}\n' -X POST "$U/rpc/sv_mob_attack" "${H[@]}" -d "{\"p_char\":-1,\"p_mob\":$MOB,\"p_x\":0,\"p_z\":0,\"p_mx\":0,\"p_mz\":0}"; done | awk '{s+=$1; if($1>m)m=$1} END {printf "ort=%.1f ms  maks=%.1f ms\n", s/NR*1000, m*1000}'
} | tee /opt/asgard/yeni-test-rapor.txt
chmod 644 /opt/asgard/yeni-test-rapor.txt
echo BITTI.
