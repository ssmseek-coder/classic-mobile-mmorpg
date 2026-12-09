-- PUS scroll temizliği: gerçek KO eşya adları; KO'da Exp Scroll diye bir ürün olmayan satır (aslında Mount Scroll) kaldırıldı.
update public.pus_esya set aktif = false where item_num = 800050000;
update public.pus_esya_standart set aktif = false where item_num = 800050000;

create temp table _pus_ad(item_num int, ad text) on commit drop;
insert into _pus_ad values
  (800013000,'Scroll of 1500HP Up'), (800010000,'Scroll of Armor 300'), (800005000,'Scroll of Dexterity(L)'),
  (800004000,'Scroll of Health(L)'), (800006000,'Scroll of Intelligence(L)'), (800007000,'Scroll of Magic Power(L)'),
  (800008000,'Spell of Lion''s Strength'), (900133000,'Scroll of 2000HP Up'), (800032000,'Scroll of Identity'),
  (800036000,'Resurrection Scroll(60%)'), (800003000,'Scroll of Strength(L)');
update public.pus_esya p set ad = n.ad from _pus_ad n where p.item_num = n.item_num;
update public.pus_esya_standart p set ad = n.ad from _pus_ad n where p.item_num = n.item_num;
