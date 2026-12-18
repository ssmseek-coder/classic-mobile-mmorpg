#!/bin/bash
# Ronark Land (freezone_b) mob raporu — salt okuma, herkese açık anahtarla (oyuncunun istemcisinin gördüğünün aynısı).
K=$(grep '^SUPABASE_PUBLISHABLE_KEY=' /opt/asgard/supabase-bilgi.txt | cut -d= -f2)
U=http://127.0.0.1:8000/rest/v1
G() { curl -s -m 20 "$U/$1" -H "apikey: $K" -H "Authorization: Bearer $K" -H 'Accept-Profile: ko98'; }
G "spawners?zone=eq.freezone_b&select=id,sid,x,z,radius,max_count,regen_sec,enabled,egg,source,updated_at,monsters(name,boss)&order=updated_at.desc&limit=1000" > /tmp/rl-sp.json
G "mob_instances?zone=eq.freezone_b&select=id,spawner_id,sid,hp,dead_until&limit=5000" > /tmp/rl-in.json
python3 - <<'P'
import json, datetime
sp = json.load(open('/tmp/rl-sp.json')); ins = json.load(open('/tmp/rl-in.json'))
if not isinstance(sp, list) or not isinstance(ins, list): print('HATA', str(sp)[:300], str(ins)[:300]); raise SystemExit
now = datetime.datetime.now(datetime.timezone.utc)
def olu(i):
    d = i.get('dead_until')
    return bool(d) and datetime.datetime.fromisoformat(d.replace('Z', '+00:00')) > now
by = {}
for i in ins: by.setdefault(i['spawner_id'], []).append(i)
acik = [s for s in sp if s['enabled']]
print(f"Toplam dogurucu {len(sp)}  acik {len(acik)}  canli kayit {len(ins)}  (su an olu/bekleyen {sum(olu(i) for i in ins)})")
print("\n== ACIK dogurucular")
print(f"{'id':>6} {'sid':>5} {'ad':<18} {'x':>5} {'z':>5} {'adet':>4} {'regen':>6} {'kaynak':<12} {'guncel(TR)':<12} canli/olu")
for s in sorted(acik, key=lambda s: s['updated_at'] or '', reverse=True):
    l = by.get(s['id'], []); m = s.get('monsters') or {}
    t = (datetime.datetime.fromisoformat(s['updated_at'].replace('Z','+00:00')) + datetime.timedelta(hours=3)).strftime('%d.%m %H:%M') if s.get('updated_at') else '-'
    print(f"{s['id']:>6} {s['sid']:>5} {(m.get('name') or '?')[:18]:<18} {int(s['x']):>5} {int(s['z']):>5} {s['max_count']:>4} {s['regen_sec']:>6} {(s['source'] or '')[:12]:<12} {t:<12} {len(l)}/{sum(olu(i) for i in l)}{'  BOSS' if (m.get('boss') or 0) > 0 else ''}{'  YUMURTA' if s['egg'] else ''}")
son = [s for s in sp if not s['enabled'] and s.get('updated_at') and (now - datetime.datetime.fromisoformat(s['updated_at'].replace('Z','+00:00'))).total_seconds() < 6*3600 and s['source'] not in ('server','ekleme_1215')]
print(f"\n== Son 6 saatte guncellenmis KAPALI (sunucu/ekleme disi) dogurucular: {len(son)}")
for s in son[:40]:
    m = s.get('monsters') or {}; print(f"{s['id']:>6} {s['sid']:>5} {(m.get('name') or '?')[:18]:<18} {int(s['x']):>5} {int(s['z']):>5} adet {s['max_count']} kaynak {s['source']} guncel {s['updated_at'][:16]}")
yetim = [i for i in ins if i['spawner_id'] not in {s['id'] for s in acik}]
print(f"\n== Kapali/olmayan dogurucuya bagli canli kayit: {len(yetim)}")
P
