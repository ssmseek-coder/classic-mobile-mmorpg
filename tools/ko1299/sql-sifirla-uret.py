import re, math, random
random.seed(1299)
D='/home/claude/okdb/ManualSetup/'
def rows(f):
    out=[]
    for l in open(D+f,encoding='utf-8',errors='ignore'):
        l=l.strip()
        if not l.startswith('('): continue
        l=l.rstrip(',').rstrip(';')
        body=l[1:-1]
        vals=[]; i=0
        while i<len(body):
            if body[i]==' ' or body[i]==',': i+=1; continue
            if body.startswith("N'",i) or body[i]=="'":
                j=i+ (2 if body[i]=='N' else 1); s=''
                while True:
                    if body[j]=="'" and j+1<len(body) and body[j+1]=="'": s+="'"; j+=2
                    elif body[j]=="'": break
                    else: s+=body[j]; j+=1
                vals.append(s); i=j+1
            else:
                j=i
                while j<len(body) and body[j]!=',': j+=1
                t=body[i:j].strip(); vals.append(None if t=='NULL' else float(t) if '.' in t else int(t)); i=j
        out.append(vals)
    return out
q=lambda s: "'"+str(s).replace("'","''")+"'"
MON=rows('6_InsertData_K_MONSTER.sql'); NPC=rows('6_InsertData_K_NPC.sql'); POS=rows('6_InsertData_K_NPCPOS.sql'); MIT=rows('6_InsertData_K_MONSTER_ITEM.sql')
assert len(MON)==723 and len(POS)==1730, (len(MON),len(POS))
monid={r[0] for r in MON}; npcd={r[0]:r for r in NPC}
ZON={1:'karus2004',2:'elmo2004',11:'eslantzone',12:'eslantzone',21:'moradon',30:'war_a',32:'dungeon_b1th',33:'dungeon_b2th',48:'arena',51:'clanfight_b',52:'clanfight_b',53:'clanfight_b',54:'clanfight_b',55:'clanfight_b',201:'freezone_b'}
mon_v=[]; 
for r in MON:
    (sid,name,pid,size,w1,w2,grp,act,typ,fam,rank,title,sell,lvl,exp,loy,hp,mp,atk,ac,hit,eva,dmg,adel,sp1,sp2,stand,m1,m2,m3,fr,cr,lr,mr,dr,pr,lightr,bulk,arng,srng,trng,money,item,da,ma,mt)=r[:46]
    mon_v.append(f"({sid},{q(name)},{pid},{size},{grp},{act},{lvl},{exp},{loy},{hp},{mp},{atk},{ac},{hit},{eva},{dmg},{sp1},{sp2},{fr},{cr},{lr},{mr},{dr},{pr},{arng},{srng},{trng},{money},{item})")
mit_v=[f"({r[0]},{r[1]},{r[2]},{r[3]},{r[4]},{r[5]},{r[6]},{r[7]},{r[8]},{r[9]},{r[10]})" for r in MIT]
sp_v=[]; np_v=[]
for r in POS:
    z,nid=r[0],r[1]
    if z not in ZON: continue
    L,T,R,B=r[7],r[8],r[9],r[10]; num=r[15]; reg=r[16]
    x=round((L+R)/2); zz=round((T+B)/2); w=abs(R-L); h=abs(T-B)
    if nid in monid:
        rad=round(math.sqrt(w*h)/2)
        sp_v.append(f"({q(ZON[z])},{nid},{x},{zz},{rad},{num},{reg})")
    elif nid in npcd:
        n=npcd[nid]
        for k in range(max(1,num)):
            px,pz=((L+R)/2,(T+B)/2) if num<=1 else (random.uniform(min(L,R),max(L,R)) if w>=3 else (L+R)/2+k*1.5, random.uniform(min(T,B),max(T,B)) if h>=3 else (T+B)/2)
            np_v.append(f"({q(ZON[z])},{nid},{q('npc_'+str(n[2]))},{q(n[1])},{px:.1f},{pz:.1f},{n[3]})")
sql=open('/home/claude/gen/sablon.sql').read()
sql=sql.replace('--MON--',',\n'.join(mon_v)).replace('--MIT--',',\n'.join(mit_v)).replace('--SP--',',\n'.join(sp_v)).replace('--NP--',',\n'.join(np_v))
open('/home/claude/classic-mobile-mmorpg/scripts/sunucu/sql/ko1299-sifirla.sql','w').write(sql)
print(len(mon_v),len(mit_v),len(sp_v),len(np_v))
