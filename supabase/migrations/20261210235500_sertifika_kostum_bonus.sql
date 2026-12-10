-- Valkyrie / Gryphon's / Bahamut / Yeniçeri Helmet & Armor Certificate seçenekleri (4 seçenek sırası: HP, Defense, EXP, Noah)
-- Helmet: HP +100 · Defense +20 · EXP +%2 · Noah +%3     Armor: HP +200 · Defense +30 · EXP +%4 · Noah +%6
delete from public.kostum_bonus where num in (
  508013318,508013319,508013320,508013321, 508473453,508473454,508473455,508473456, 508053466,508053467,508053468,508053469, 518003636,518003637,518003638,518003639,
  508011441,508011442,508011443,508011444, 508471453,508471454,508471455,508471456, 508051466,508051467,508051468,508051469, 518001636,518001637,518001638,518001639);
insert into public.kostum_bonus (num, hp, ac, exp, noah, etiket)
select b + o, case o when 0 then h_hp else 0 end, case o when 1 then h_ac else 0 end, case o when 2 then h_exp else 0 end, case o when 3 then h_noah else 0 end,
       case o when 0 then 'HP +' || h_hp when 1 then 'Defense +' || h_ac when 2 then 'EXP +' || h_exp || '%' else 'Noah +' || h_noah || '%' end
from (values
  (508013318,100,20,2,3),(508473453,100,20,2,3),(508053466,100,20,2,3),(518003636,100,20,2,3),
  (508011441,200,30,4,6),(508471453,200,30,4,6),(508051466,200,30,4,6),(518001636,200,30,4,6)
) v(b,h_hp,h_ac,h_exp,h_noah), generate_series(0,3) o;
