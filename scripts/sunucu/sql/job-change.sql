-- (k292) Job Change: PUS'ta 999 KC. Çantada kullanınca aynı ulus içinde başka bir sınıfa geçilir (Warrior / Rogue / Magician / Priest).
--   Seviye, exp, eşyalar, para korunur. Sınıf kademesi korunur (temel → temel, 1. iş → 1. iş, usta → usta).
--   Şart: üzerinde giyili eşya olmamalı, ölü olmamalı. Statlar ve yetenek puanları ücretsiz sıfırlanır (puanlar geri verilir).
--   Sonra karakter seçimine dönülür; ilk girişte yeni sınıfa uygun ırk / yüz / saç seçilir (Nation Transfer ile aynı ekran).
-- (k292) Tüm klanlar Grade 1 (Knight I): klan derecesi ulus puanından bağımsız olarak 1. Accredited / Royal klanlar olduğu gibi kalır.
set search_path to ko98;

-- 1) Job Change eşyası (yeni satır; mevcut satırlara dokunulmaz). Simge Nation Transfer'den (yoksa Magic Hammer'dan) alınır.
insert into ko98.items
select (jsonb_populate_record(null::ko98.items, to_jsonb(i) || jsonb_build_object(
  'num', 810097000, 'org_num', 810097000, 'name', 'Job Change', 'custom', true, 'surum', 'job-change', 'kaynak_num', i.num,
  'countable', 1, 'buy_price', 0, 'sell_price', 0, 'bound', 0,
  'aciklama', 'Changes your class within your nation (Warrior, Rogue, Magician, Priest). Level, items and Noah are kept; master status carries over. Stats and skills are reset for free. Remove all equipped items first.'))).*
from ko98.items i
where i.num = (select num from ko98.items where num in (810096000, 800016000, 379099000) order by array_position(array[810096000, 800016000, 379099000], num) limit 1)
  and not exists (select 1 from ko98.items where num = 810097000);

-- 2) Power-Up Store: 999 KC ("Diğer eşyalar" kategorisi 7)
select setval(pg_get_serial_sequence('ko98.pus_esya', 'id'), greatest((select coalesce(max(id), 1) from ko98.pus_esya), 1));
insert into ko98.pus_esya (kategori, item_num, ad, fiyat, adet, sira, aktif, aciklama, beta)
select 7, 810097000, 'Job Change', 999, 1, 2, true, 'Aynı ulus içinde sınıf değiştirir (Warrior / Rogue / Magician / Priest). Seviye, eşya ve para korunur; usta olduysan yeni sınıfta da ustasın. Stat ve yetenekler ücretsiz sıfırlanır. Kullanmadan önce giyili eşyaları çıkar.', b
from (values (false), (true)) v(b)
where not exists (select 1 from ko98.pus_esya p where p.item_num = 810097000 and p.beta = v.b);
update ko98.pus_esya set fiyat = 999, aktif = true where item_num = 810097000;

-- 3) Sınıf değiştirme
create or replace function ko98.sinif_degistir(p_char bigint, p_slot int, p_hedef int) returns jsonb language plpgsql security definer set search_path to 'ko98' as $$
declare c characters; v inventory; eski int; kademe int; yeni int; b record; ob record; harcanan int; irk int;
begin
  c := _own(p_char);
  select * into c from characters where id = c.id for update;
  select * into v from inventory where char_id = c.id and slot = p_slot for update;
  if v.char_id is null or v.item_num <> 810097000 then return jsonb_build_object('ok', false, 'reason', 'Çantanda Job Change yok.'); end if;
  if p_hedef not in (1, 2, 3, 4) then return jsonb_build_object('ok', false, 'reason', 'Geçersiz sınıf.'); end if;
  if c.dead then return jsonb_build_object('ok', false, 'reason', 'Ölüyken sınıf değiştirilemez.'); end if;
  eski := _sinif_taban(c.class);
  if eski not in (1, 2, 3, 4) then return jsonb_build_object('ok', false, 'reason', 'Kurian sınıfı değiştirilemez.'); end if;
  if eski = p_hedef then return jsonb_build_object('ok', false, 'reason', 'Zaten bu sınıftasın.'); end if;
  if exists (select 1 from inventory where char_id = c.id and (slot between 0 and 13 or slot between 42 and 51)) then
    return jsonb_build_object('ok', false, 'reason', 'Sınıf değiştirmek için üzerindeki tüm eşyaları çıkarmalısın. Hâlâ giyili: ' ||
      (select string_agg(i.name, ', ' order by x.slot) from inventory x join items i on i.num = x.item_num where x.char_id = c.id and (x.slot between 0 and 13 or x.slot between 42 and 51)) || '.');
  end if;
  kademe := case when c.class in (6, 8, 10, 12) then 2 when c.class in (5, 7, 9, 11) then 1 else 0 end;
  yeni := case kademe when 2 then 4 + 2 * p_hedef when 1 then 3 + 2 * p_hedef else p_hedef end;
  irk := case when c.race = any(_irk_izin(c.nation, yeni)) then c.race else (_irk_izin(c.nation, yeni))[1] end;
  -- statlar: eski ırk tabanına göre harcanan puan geri verilir, yeni ırk tabanından başlanır
  select str, sta, dex, intel, cha into ob from race_bases where race = c.race;
  if ob.str is null then ob := row(60, 60, 60, 60, 50); end if;
  select str, sta, dex, intel, cha into b from race_bases where race = irk;
  if b.str is null then b := row(60, 60, 60, 60, 50); end if;
  harcanan := greatest(0, (c.str - ob.str) + (c.sta - ob.sta) + (c.dex - ob.dex) + (c.intel - ob.intel) + (c.cha - ob.cha));
  update characters set class = yeni, race = irk, irk_ayar = true,
    str = b.str, sta = b.sta, dex = b.dex, intel = b.intel, cha = b.cha,
    points = greatest((c.level - 1) * 3 + 10, c.points + harcanan),
    skill_points = '{"5":0,"6":0,"7":0,"8":0}'::jsonb, skill_cd = null, buffs = null, donusum = null
  where id = c.id;
  delete from skill_preset where char_id = c.id;
  delete from stat_preset where char_id = c.id;
  perform _recalc(c.id);
  update characters set hp = max_hp, mp = max_mp where id = c.id;
  if v.count > 1 then update inventory set count = count - 1 where char_id = c.id and slot = p_slot; else delete from inventory where char_id = c.id and slot = p_slot; end if;
  return jsonb_build_object('ok', true, 'class', yeni, 'race', irk);
end $$;
revoke all on function ko98.sinif_degistir(bigint, int, int) from public, anon;
grant execute on function ko98.sinif_degistir(bigint, int, int) to authenticated;

-- 4) Tüm klanlar Grade 1 (Knight I)
create or replace function ko98._klan_derece(p integer) returns integer language sql immutable set search_path to 'ko98', 'extensions', 'pg_temp' as $f$ select 1 $f$;
create or replace function ko98._klan_seviye(p integer, r smallint) returns jsonb language sql stable set search_path to 'ko98', 'extensions', 'pg_temp' as $f$
  select case when r is not null then jsonb_build_object('tur', 'royal', 'derece', r) else jsonb_build_object('tur', 'mavi', 'derece', 1) end $f$;
create or replace function ko98._klan_sv(kid integer) returns jsonb language plpgsql stable security definer set search_path to 'ko98' as $f$
declare k klanlar; np bigint; uye int;
begin
  select * into k from klanlar where id = kid; if k.id is null then return null; end if;
  np := _klan_np(kid); select count(*) into uye from characters where klan_id = kid;
  if k.royal is not null then
    return jsonb_build_object('tur', 'royal', 'derece', k.royal, 'np', np, 'fon', k.fon, 'uye', uye, 'sonraki_tur', 'cp',
      'sonraki', case k.royal when 5 then 30000 when 4 then 35000 when 3 then 40000 when 2 then 45000 end);
  elsif k.akredite is not null then
    return jsonb_build_object('tur', 'akredite', 'derece', k.akredite, 'np', np, 'fon', k.fon, 'uye', uye, 'sonraki_tur', 'cp',
      'sonraki', case k.akredite when 5 then 7000 when 4 then 10000 when 3 then 15000 when 2 then 20000 else 12500 end);
  end if;
  return jsonb_build_object('tur', 'mavi', 'derece', 1, 'np', np, 'fon', k.fon, 'uye', uye, 'sonraki_tur', 'np', 'sonraki', null);
end $f$;

notify pgrst, 'reload schema';

select 'Job Change eşya: ' || (select count(*) from ko98.items where num = 810097000) || ', mağaza: ' || (select count(*) from ko98.pus_esya where item_num = 810097000 and fiyat = 999)
  || ', klan G1: ' || (select count(*) from ko98.klanlar where royal is null and akredite is null) || ' klan';
