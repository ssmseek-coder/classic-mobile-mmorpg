import sys, csv, re, json
sys.path.insert(0,'/home/claude/gen')
from evt import parse, run, St, Q
ns={}; exec(open('/home/claude/gen/sifirla.py').read().split("q=lambda")[0], ns)
NPC={r[0]:r for r in ns['rows']('6_InsertData_K_NPC.sql')}
IT={}
for l in open('/home/claude/okdb/ManualSetup/6_InsertData_ITEM.sql', encoding='latin-1'):
    m=re.match(r"\((\d+), N'((?:[^']|'')*)'", l)
    if m: IT[int(m[1])]=m[2].replace("''","'").strip()
EXC={}
for r in ns['rows']('6_InsertData_ITEM_EXCHANGE.sql'):
    EXC[r[0]]=dict(npc=r[1], rnd=r[4], org=[(r[5+2*i],r[6+2*i]) for i in range(5) if r[5+2*i]], exc=[(r[15+2*i],r[16+2*i]) for i in range(5) if r[15+2*i]])
T='/home/claude/donusum/tbl/'
QC={int(r[0]):r for r in list(csv.reader(open(T+'Quest_Content_us.tbl.csv',encoding='utf-8')))[1:]}
QM={int(r[0]):r[1] for r in list(csv.reader(open(T+'Quest_Menu_us.tbl.csv',encoding='utf-8')))[1:] if r[0].isdigit()}
ULUS={1:1,2:2,21:0}
def konusan(s, zone):
    if s in NPC: return s
    for k,r in NPC.items():
        if r[8]==s and (ULUS[zone]==0 or r[6]==ULUS[zone]): return k
    return None
quests={}
ELLE={12:13013,13:13012,14:13011,15:13014,16:13015,32:16011}
for zone in (1,2,21):
    ev=parse(Q+f'{zone}.evt')
    for eid,e in ev.items():
        for c,a in e['E']:
            if c!='SELECT_MSG' or len(a)<4: continue
            npc=konusan(a[0], zone)
            pairs=[(a[i],a[i+1]) for i in range(2,len(a)-1,2) if a[i+1]>0]
            for menu,tgt in pairs:
                for s in run(ev, tgt, St()):
                    done=[x[1][0] for x in s.ex if x[0]=='SAVE_EVENT' and x[1][1]==2]
                    for q in done:
                        key=(zone,q)
                        if key in quests and quests[key]['_n']>=6: continue
                        d=quests.setdefault(key, dict(id=q, zone=zone, npc=npc or ELLE.get(q), menu=QM.get(menu,''), var=[], _n=0))
                        ister=[]; noah_i=0; odul=dict(exp=0, noah=0, esya=[])
                        for c2,a2 in s.ex:
                            if c2=='ROB_ITEM': ister.append([a2[0], a2[1]])
                            elif c2=='ROB_NOAH': noah_i+=a2[0]
                            elif c2=='EXP_CHANGE': odul['exp']+=a2[0]
                            elif c2=='GIVE_NOAH': odul['noah']+=a2[0]
                            elif c2=='GIVE_ITEM': odul['esya'].append([a2[0], a2[1] if len(a2)>1 else 1])
                            elif c2=='RUN_EXCHANGE' and a2[0] in EXC:
                                x=EXC[a2[0]]; ister += [[n,k] for n,k in x['org']]; odul['esya'] += [[n,k] for n,k in (x['exc'][:1] if x['rnd'] else x['exc'])]
                        sig=json.dumps([sorted(map(tuple,ister)),odul,sorted(s.cls or [])])
                        if any(v['sig']==sig for v in d['var']): continue
                        d['var'].append(dict(sig=sig, ister=ister, noah=noah_i, odul=odul, cls=sorted(s.cls or []), lv=s.lv[0])); d['_n']+=1

def grp_of_item(n):
    p=n//10**7
    return {11:2,12:1,13:1,14:1,15:1,16:2,17:2,18:3,19:4}.get(n//10**7 if n<10**9 else 0, None) if False else {1:None}.get(0)
def wgrp(n):
    t=(n//10**6)%100 if n>=10**8 else 0   # 1 1 0 = silah tipi: 11x hançer, 12x kılıç, 16x yay, 18x asa, 19x topuz
    k=n//10**7
    return {11:2,12:1,13:1,14:1,15:1,16:2,17:2,18:3,19:4}.get(k)
SG=lambda c: c if 1<=c<=4 else (c-5)//2+1 if 5<=c<=12 else 1
out=[]
for (zone,q),d in sorted(quests.items()):
    if q in (51,52,53,54): continue   # 2. iş (promotion) görevleri: oyunun usta/iş değiştirme sistemi
    V=d['var']; v0=V[0]
    qc=QC.get(q)
    ad=(qc[3].strip() if qc else '') or d['menu'] or f'Quest {q}'
    sev=max(int(qc[1]) if qc else 1, v0['lv'] or 1)
    ist={}
    for n,k in v0['ister']: ist[n]=ist.get(n,0)+k
    ister=dict(esya=[[n,k] for n,k in ist.items()], noah=v0['noah'], esyaAd=[IT.get(n,'#'+str(n)) for n in ist])
    sinif=None
    if len(V)>1:
        m={}
        for v in V:
            g = SG(min(v['cls'])) if v['cls'] else (wgrp(v['odul']['esya'][0][0]) if v['odul']['esya'] else None)
            if g is None: continue
            if g in m:   # aynı sınıfa iki seçenek (ör. hançer / yay): seçmeli ödül
                m[g]['esya'] += v['odul']['esya']
            else: m[g]=json.loads(json.dumps(v['odul']))
        if len(m)>1: sinif={str(k):v for k,v in sorted(m.items())}
    zid={21:0,1:1000,2:2000}[zone]+q
    out.append(dict(id=zid, npc=d['npc'], seviye=sev, ad=ad, gruplar=[], odul=v0['odul'], ister=ister, sinif=sinif, dusur=[], ulus=ULUS[zone], gunluk=False))
for o in out: print(o['id'], o['npc'], NPC.get(o['npc'],[0,'?'])[1], o['seviye'], o['ad'], '| ister', o['ister']['esya'], o['ister']['noah'], '| odul', o['odul'], '| sinif', list((o['sinif'] or {}).keys()))
json.dump(out, open('/home/claude/gen/gorevler.json','w'))
