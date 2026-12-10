-- Periler (Oreads, Dryad, Alseids, Nereids): PUS voucher'ları (699 Cash), Kaira takası (30 gün) ve orijinal özellikler.
--  Oreads: 5 m otomatik toplama (mevcut) · Dryad: açılan sandıklardan %100 fazla Noah · Alseids: HP +300, Defense +50, hasar +5%, ağırlık +300 · Nereids: ağırlık +200, NP +3
-- 1) Kaira (npc 29056): voucher -> 30 günlük peri
delete from public.kupon_takas where kupon in (900386000, 900385000, 999700042, 814661000);
insert into public.kupon_takas (kupon, npc, hedef, gun) values
  (900386000, 29056, 700039768, 30), (900385000, 29056, 700038767, 30),
  (999700042, 29056, 700042769, 30), (814661000, 29056, 700047795, 30);

-- 2) PUS satırları (gerçek + beta aynası + standart kopya)
do $$
declare r record; nid int; v_sira int;
begin
  select coalesce(max(sira), 0) into v_sira from public.pus_esya where kategori = 5;
  for r in select * from (values
    (900386000, 'Oreads Voucher ( 30 Days )', '30 günlük Oreads perisi ile takas edilir (Kaira). Çevredeki 5 m içindeki sandıkları otomatik toplar.'),
    (900385000, 'Dryad Voucher ( 30 Days )', '30 günlük Dryad perisi ile takas edilir (Kaira). Açılan sandıklardan %100 fazla Noah kazandırır.'),
    (999700042, 'Alseids Voucher ( 30 Days )', '30 günlük Alseids perisi ile takas edilir (Kaira). HP +300, Defense +50, hasar +5%, ağırlık +300.'),
    (814661000, 'Nereids Voucher ( 30 Days )', '30 günlük Nereids perisi ile takas edilir (Kaira). Ağırlık +200, öldürme başına Ulusal Puan +3.')
  ) t(num, ad, ac) loop
    if exists (select 1 from public.pus_esya where item_num = r.num and not beta) then continue; end if;
    v_sira := v_sira + 1;
    select greatest((select max(id) from public.pus_esya), (select max(id) from public.pus_esya_standart)) + 1 into nid;
    insert into public.pus_esya (id, kategori, item_num, ad, fiyat, adet, sira, aktif, aciklama, beta, kaynak)
      values (nid, 5, r.num, r.ad, 699, 1, v_sira, true, r.ac, false, null);
    insert into public.pus_esya_standart (id, kategori, item_num, ad, fiyat, adet, sira, aktif, aciklama)
      values (nid, 5, r.num, r.ad, 699, 1, v_sira, true, r.ac);
    insert into public.pus_esya (id, kategori, item_num, ad, fiyat, adet, sira, aktif, aciklama, beta, kaynak)
      values (nid + 1, 5, r.num, r.ad, 1, 1, v_sira, true, r.ac, true, nid);
  end loop;
end $$;

-- 3) _recalc: Alseids ağırlık +300, Nereids ağırlık +200 (oyunda gösterilen değer; iç değer ×10)
do $$
declare d text;
begin
  select pg_get_functiondef(p.oid) into d from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.proname = '_recalc';
  if position($a$case when po = 700047000 then 200 else 0 end + k_wt$a$ in d) = 0 then raise exception '_recalc satiri yok'; end if;
  d := replace(d, $a$case when po = 700047000 then 200 else 0 end + k_wt$a$, $b$case when po = 700047000 then 2000 when po = 700042000 then 3000 else 0 end + k_wt$b$);
  execute d;
end $$;

-- 4) loot_take: Dryad takılıyken sandıktan alınan Noah x2
do $$
declare d text;
begin
  select pg_get_functiondef(p.oid) into d from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.proname = 'loot_take';
  if position($a$declare v_al bigint;$a$ in d) = 0 or position($a$_parti_noah(c.id, b.gold, b.zone, b.x, b.z)$a$ in d) = 0 or position($a$'gold', b.gold,$a$ in d) = 0 then raise exception 'loot_take satiri yok'; end if;
  d := replace(d, $a$declare v_al bigint;$a$, $b$declare v_ka int := 1; v_al bigint;$b$);
  d := replace(d, $a$  c := _own(p_char);$a$, $b$  c := _own(p_char);
  select case when exists (select 1 from inventory v join items i on i.num = v.item_num where v.char_id = c.id and v.slot = 48 and i.org_num = 700038000 and (v.bitis is null or v.bitis > now())) then 2 else 1 end into v_ka;$b$);
  d := replace(d, $a$_parti_noah(c.id, b.gold, b.zone, b.x, b.z)$a$, $b$_parti_noah(c.id, b.gold * v_ka, b.zone, b.x, b.z)$b$);
  d := replace(d, $a$'gold', b.gold,$a$, $b$'gold', b.gold * v_ka,$b$);
  execute d;
end $$;
