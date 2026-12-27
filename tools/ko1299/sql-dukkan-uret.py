import csv, glob, sys
ns={}; exec(open('/home/claude/gen/sifirla.py').read().split("q=lambda")[0], ns)
NPC=ns['rows']('6_InsertData_K_NPC.sql')
T='/home/claude/donusum/tbl/'
rows=lambda f: list(csv.reader(open(f,encoding='utf-8')))[1:]
org=rows(T+'Item_Org_us.tbl.csv'); ext={}
for f in glob.glob(T+'Item_Ext_*_us.tbl.csv'):
    ext[int(f.split('Item_Ext_')[1].split('_')[0])]={int(r[0]):r for r in rows(f)}
vals=[]
for n in NPC:
    sg=n[12]
    if not sg: continue
    g, e = sg//1000, sg%1000; s=0
    for r in org:
        if int(r[35])!=g: continue
        ei=int(r[1])
        if ei not in ext or e not in ext[ei]: continue
        num=int(r[0])+e; s+=1
        vals.append(f"({n[0]},{num},{s})")
sql=f"""-- ASGARD (k321): NPC dükkânları birebir KO 1299 kuralıyla (CUITransactionDlg): NPC'nin iSellingGroup'u (K_NPC) = Item_Org bySellGroup*1000 + Item_Ext dwID.
-- Fiyat: eşyanın items.buy_price'ı. Yedek: ko98.y1299_npc_shop. İkinci kez çalışmaz.
set local search_path to ko98;
do $$ begin if to_regclass('ko98.y1299_npc_shop') is not null then raise exception 'DURDU: zaten uygulanmış (ko98.y1299_npc_shop var).'; end if; end $$;
create table y1299_npc_shop as select * from npc_shop; alter table y1299_npc_shop enable row level security;
create temp table _ds(npc_id int, item_num int, sira int) on commit drop;
insert into _ds values
{','.join(vals)};
delete from npc_shop;
insert into npc_shop (npc_id, item_num, price, sira)
select d.npc_id, d.item_num, coalesce(i.buy_price, 0), d.sira from _ds d join items i on i.num = d.item_num;
select 'dükkân satırı' ne, count(*)::text from npc_shop union all select 'NPC', count(distinct npc_id)::text from npc_shop
union all select '1299 satırı (items''ta olmayan)', count(*)::text from _ds d where not exists (select 1 from items i where i.num = d.item_num);
"""
open('/home/claude/classic-mobile-mmorpg/scripts/sunucu/sql/ko1299-dukkan.sql','w').write(sql)
print(len(vals))
