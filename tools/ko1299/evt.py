import re, os, json, sys, csv
Q='/home/claude/openko-src/OPENKO SRC - V1299 - Ko-Yardim/OPENKO SRC - V1299 - Ko-Yardim/Server/bin/Release/QUESTS/'
def parse(path):
    ev={}; cur=None
    for raw in open(path, encoding='latin-1'):
        l=raw.split(';')[0].strip()
        if not l: continue
        t=l.split()
        if t[0]=='EVENT': cur=int(t[1]); ev[cur]={'A':[], 'E':[]}
        elif t[0]=='END': cur=None
        elif cur is not None and t[0] in ('A','E'):
            ev[cur][t[0]].append((t[1], [int(x) for x in t[2:] if re.fullmatch(r'-?\d+', x)]))
    return ev
if __name__=='__main__':
    for z in sys.argv[1:]:
        ev=parse(Q+z+'.evt'); print(z, len(ev))

def items_ok(lo, hi): return lo <= hi
class St:
    __slots__=('it','qs','cls','lv','noah','ex','ret')
    def __init__(s): s.it={}; s.qs={}; s.cls=None; s.lv=(0,999); s.noah=(0,10**12); s.ex=[]; s.ret=False
    def cp(s):
        n=St(); n.it=dict(s.it); n.qs=dict(s.qs); n.cls=s.cls; n.lv=s.lv; n.noah=s.noah; n.ex=list(s.ex); n.ret=s.ret; return n
def cond(st, c, a):
    if c in ('CHECK_EXIST_ITEM','HOWMUCH_ITEM'):
        num=a[0]; lo,hi=((a[1] if len(a)>1 else 1), 10**9) if c=='CHECK_EXIST_ITEM' else ((a[1] if len(a)>1 else 0), a[2] if len(a)>2 else 10**9)
        if c=='CHECK_EXIST_ITEM' and lo==0: lo=1
        p=st.it.get(num,(0,10**9)); n=(max(p[0],lo), min(p[1],hi))
        if n[0]>n[1]: return False
        st.it[num]=n; return True
    if c=='CHECK_NOEXIST_ITEM':
        p=st.it.get(a[0],(0,10**9)); n=(p[0],min(p[1],0))
        if n[0]>n[1]: return False
        st.it[a[0]]=n; return True
    if c=='CHECK_EXIST_EVENT':
        q,v=a[0],a[1]
        if q in st.qs and st.qs[q]!=v: return False
        st.qs[q]=v; return True
    if c=='CHECK_CLASS':
        s=set(x for x in a if x>0); n=s if st.cls is None else st.cls & s
        if not n: return False
        st.cls=n; return True
    if c=='CHECK_LV':
        n=(max(st.lv[0],a[0]), min(st.lv[1],a[1] if len(a)>1 else 999))
        if n[0]>n[1]: return False
        st.lv=n; return True
    if c=='CHECK_NOAH':
        n=(max(st.noah[0],a[0]), min(st.noah[1],a[1] if len(a)>1 else 10**12))
        if n[0]>n[1]: return False
        st.noah=n; return True
    return True
def run(ev, eid, st, depth=0, cap=48):
    e=ev.get(eid)
    if e is None or depth>40: return []
    st=st.cp()
    for c,a in e['A']:
        if not cond(st,c,a): return []
    states=[st]
    for c,a in e['E']:
        nxt=[]
        for s in states:
            if s.ret: nxt.append(s); continue
            if c=='RUN_EVENT':
                taken=run(ev, a[0], s, depth+1, cap)
                nxt.extend(taken); nxt.append(s)   # dal alınmadı (koşulu tutmadı)
            elif c=='RETURN':
                s2=s.cp(); s2.ret=True; nxt.append(s2)
            else:
                s2=s.cp(); s2.ex.append((c,a))
                if c=='SAVE_EVENT': s2.qs[a[0]]=a[1]
                nxt.append(s2)
        states=nxt[:cap]
    return states
