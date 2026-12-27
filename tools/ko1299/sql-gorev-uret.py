import json
G=json.load(open('/home/claude/gen/gorevler.json'))
by={g['id']:g for g in G}
# metindeki (Quest_Content) bilgiyle düzeltmeler
if 12 in by: by[12]['ister']['noah']=0; by[12]['odul']['noah']=10000; by[12]['gunluk']=True   # "1,500 exp + 10,000 Coins … tekrar tekrar"
for i in (1062,2062):
    if i in by and not by[i]['odul']['exp'] and not by[i]['odul']['noah']: by[i]['odul']['noah']=100000   # "earn 100,000 coins"
if 1065 in by and 2065 not in by: by[2065]=dict(by[1065], id=2065, npc=14410, ulus=2)
for zid,npc,ul in ((1061,24402 if False else 14202,1),(2061,14202,2)):
    pass
q=lambda s: "'"+str(s).replace("'","''")+"'"
J=lambda o: q(json.dumps(o, ensure_ascii=False))+'::jsonb'
vals=[]
for g in sorted(by.values(), key=lambda g:g['id']):
    vals.append(f"({g['id']},{g['npc']},{g['seviye']},{q(g['ad'])},{J(g['gruplar'])},{J(g['odul'])},{J(g['ister'])},{J(g['sinif']) if g['sinif'] else 'null'},{J(g['dusur'])},{g['ulus']},{'true' if g.get('gunluk') else 'false'})")
sql=f"""-- ASGARD (k322): görevler birebir KO 1299 sunucu görev betiklerinden (OPENKO SRC Server/bin/Release/QUESTS 1.evt, 2.evt, 21.evt):
--   her görevin NPC'si (SELECT_MSG), istenen eşyalar (ROB_ITEM / RUN_EXCHANGE), ödüller (EXP_CHANGE, GIVE_NOAH, GIVE_ITEM, ITEM_EXCHANGE) ve sınıfa göre ödüller.
--   Kimlik: Moradon = 1299 görev no, Karus = 1000 + no, El Morad = 2000 + no. 2. iş (51-54) görevleri oyunun iş değiştirme sisteminde kalır.
-- Eski görevler ve oyuncu görev ilerlemesi yedeklenir (ko98.y1299_quest_defs, ko98.y1299_char_quests), sonra silinir. İkinci kez çalışmaz.
set local search_path to ko98;
do $$ begin if to_regclass('ko98.y1299_quest_defs') is not null then raise exception 'DURDU: zaten uygulanmış (ko98.y1299_quest_defs var).'; end if; end $$;
create table y1299_quest_defs as select * from quest_defs; alter table y1299_quest_defs enable row level security;
create table y1299_char_quests as select * from char_quests; alter table y1299_char_quests enable row level security;
delete from char_quests;
delete from quest_defs;
insert into quest_defs (id, npc, seviye, ad, gruplar, odul, ister, sinif, dusur, ulus, gunluk) values
{','.join(vals)};
select 'görev' ne, count(*)::text from quest_defs union all select 'NPC', count(distinct npc)::text from quest_defs;
"""
open('/home/claude/classic-mobile-mmorpg/scripts/sunucu/sql/ko1299-gorev.sql','w').write(sql)
print(len(vals))
