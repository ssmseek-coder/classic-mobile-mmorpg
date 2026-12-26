#!/bin/bash
# (k318) salt okuma: ko98 tablolarının sütunları (PostgREST OpenAPI) + ko1299 sıfırlamasının uygulanıp uygulanmadığı
K=$(grep '^SUPABASE_PUBLISHABLE_KEY=' /opt/asgard/supabase-bilgi.txt | cut -d= -f2)
U=http://127.0.0.1:8000/rest/v1
curl -s -m 30 "$U/" -H "apikey: $K" -H "Authorization: Bearer $K" -H 'Accept-Profile: ko98' > /tmp/sema.json
python3 - <<'P'
import json
d = json.load(open('/tmp/sema.json'))
defs = d.get('definitions', {})
for t in ['monsters', 'monster_drops', 'item_grup', 'spawners', 'mob_instances', 'npc_placements', 'muhafizlar', 'y1299_monsters']:
    x = defs.get(t)
    if not x: print(t, ': YOK (ya da erişim yok)'); continue
    req = set(x.get('required', []))
    print(t, ':', ', '.join(f"{k}{'*' if k in req else ''}:{v.get('format','')}" for k, v in x.get('properties', {}).items()))
print('tablolar:', len(defs), [k for k in defs if k.startswith('y1299')])
P
G() { curl -s -m 20 "$U/$1" -H "apikey: $K" -H "Authorization: Bearer $K" -H 'Accept-Profile: ko98'; }
echo "spawner kaynaklari:"; G "spawners?select=source&limit=5000" | python3 -c "import json,sys,collections; print(collections.Counter(r['source'] for r in json.load(sys.stdin)))"
echo "1206 adi:"; G "monsters?sid=in.(1206,13001)&select=sid,name,pid,hp"
echo; echo "moradon npc ornek:"; G "npc_placements?zone=eq.moradon&npc_id=eq.13001&select=npc_id,name,model"
echo; journalctl -u asgard --since '-30 min' --no-pager 2>/dev/null | tail -5
