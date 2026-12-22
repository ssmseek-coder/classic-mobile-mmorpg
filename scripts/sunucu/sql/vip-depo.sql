-- (k227) VIP Storage Key + envanterde VIP sekmesi (48 yuvalık, her yerden erişilen VIP depo; hesap geneli)
--   • Eşya: VIP Storage Key (990100000) — Power-Up Store "Diğer eşyalar" kategorisinde 500 KC; kullanınca 30 gün VIP (süre üst üste eklenir)
--   • Süre bitince VIP depo kilitlenir, eşyalar silinmez; yeni anahtar kullanınca geri açılır.
--   Tekrar çalıştırmak zararsız (mevcut eşya / mağaza satırı değiştirilmez, yalnız yoksa eklenir).
set search_path to ko98;

-- 1) eşya (Knight Cash 100 satırından kopyalanır, alanlar değiştirilir; varsa dokunulmaz)
insert into ko98.items
select (jsonb_populate_record(null::ko98.items, to_jsonb(i) || jsonb_build_object(
  'num', 990100000, 'name', 'VIP Storage Key', 'kind', 255, 'countable', 0, 'duration', 1, 'effect1', 0, 'effect2', 0,
  'buy_price', 0, 'sell_price', 0, 'icon', -1, 'icon_key', 'ozel:vip-key', 'approx_icon', false, 'custom', true,
  'aciklama', 'Çift tıkla veya sağ tıkla: 30 gün VIP depo açılır (envanterde VIP sekmesi, her yerden erişilen 48 ek yuva). Süre üst üste eklenir.'))).*
from ko98.items i where i.num = 990001000
on conflict do nothing;

-- 2) Power-Up Store (yalnız yoksa)
-- (id sayacı tablodaki en büyük id'nin gerisinde kalmış olabilir: elle eklenen satırlar)
select setval(pg_get_serial_sequence('ko98.pus_esya', 'id'), greatest((select coalesce(max(id), 1) from ko98.pus_esya), 1));
insert into ko98.pus_esya (kategori, item_num, ad, fiyat, adet, sira, aktif, aciklama, beta)
select 7, 990100000, 'VIP Storage Key (30 gün)', 500, 1, 0, true, 'Envanterde VIP sekmesi: 30 gün boyunca her yerden erişilen 48 yuvalık VIP depo.', b
from (values (false), (true)) v(b)
where not exists (select 1 from ko98.pus_esya p where p.item_num = 990100000 and p.beta = v.b);

-- 3) tablolar
create table if not exists ko98.vip_depo_sure (owner uuid primary key, bitis timestamptz not null);
create table if not exists ko98.vip_depo (owner uuid not null, slot smallint not null check (slot between 0 and 47), item_num int not null, count int not null default 1,
  durability int, kilit_hash text, uid bigint, primary key (owner, slot));
alter table ko98.vip_depo_sure enable row level security;
alter table ko98.vip_depo enable row level security;
revoke all on ko98.vip_depo_sure, ko98.vip_depo from anon, authenticated;

create or replace function ko98._vip_bitis(p_owner uuid) returns timestamptz language sql stable security definer set search_path to 'ko98' as $$
  select bitis from vip_depo_sure where owner = p_owner $$;

-- 4) anahtarı kullan
create or replace function ko98.vip_anahtar_kullan(p_char bigint, p_slot int) returns jsonb language plpgsql security definer set search_path to 'ko98' as $$
declare c characters; v inventory; b timestamptz;
begin
  c := _own(p_char);
  select * into v from inventory where char_id = c.id and slot = p_slot for update;
  if v.char_id is null or v.item_num <> 990100000 then return jsonb_build_object('ok', false, 'reason', 'VIP Storage Key bulunamadı.'); end if;
  if v.count > 1 then update inventory set count = count - 1 where char_id = c.id and slot = p_slot; else delete from inventory where char_id = c.id and slot = p_slot; end if;
  insert into vip_depo_sure (owner, bitis) values (c.owner, now() + interval '30 days')
    on conflict (owner) do update set bitis = greatest(vip_depo_sure.bitis, now()) + interval '30 days'
    returning bitis into b;
  return jsonb_build_object('ok', true, 'bitis', b);
end $$;

-- 5) liste
create or replace function ko98.vip_list(p_char bigint) returns jsonb language plpgsql security definer set search_path to 'ko98' as $$
declare c characters; b timestamptz;
begin
  c := _own(p_char); b := _vip_bitis(c.owner);
  return jsonb_build_object('bitis', b, 'aktif', b is not null and b > now(),
    'items', coalesce((select jsonb_agg(jsonb_build_object('slot', d.slot, 'num', d.item_num, 'count', d.count, 'durability', d.durability, 'kilit', d.kilit_hash is not null) order by d.slot)
                       from vip_depo d where d.owner = c.owner), '[]'::jsonb));
end $$;

-- 6) çantadan VIP'ye (p_vslot null → aynı eşyanın yığınına ya da ilk boş yuvaya)
create or replace function ko98.vip_koy(p_char bigint, p_slot int, p_count int default null, p_vslot int default null) returns jsonb language plpgsql security definer set search_path to 'ko98' as $$
declare c characters; v inventory; it items; n int; d vip_depo; ds int := p_vslot;
begin
  c := _own(p_char);
  if coalesce(_vip_bitis(c.owner) > now(), false) is not true then return jsonb_build_object('ok', false, 'reason', 'VIP süren yok. VIP Storage Key kullanmalısın.'); end if;
  if p_slot not between 14 and 41 then return jsonb_build_object('ok', false, 'reason', 'Yalnızca çantadaki eşyalar VIP depoya konabilir.'); end if;
  select * into v from inventory where char_id = c.id and slot = p_slot for update;
  if v.char_id is null then return jsonb_build_object('ok', false, 'reason', 'Eşya yok.'); end if;
  if v.sure_sn is not null or v.bitis is not null or v.pet_id is not null or coalesce(v.kiralik, false) then return jsonb_build_object('ok', false, 'reason', 'Süreli, kiralık ya da pet eşyaları VIP depoya konamaz.'); end if;
  select * into it from items where num = v.item_num;
  n := least(v.count, greatest(1, coalesce(p_count, v.count)));
  if ds is null then
    if it.countable > 0 then select slot into ds from vip_depo where owner = c.owner and item_num = v.item_num and count + n <= 9999 order by slot limit 1; end if;
    if ds is null then select g into ds from generate_series(0, 47) g where not exists (select 1 from vip_depo x where x.owner = c.owner and x.slot = g) order by g limit 1; end if;
    if ds is null then return jsonb_build_object('ok', false, 'reason', 'VIP depo dolu.'); end if;
  end if;
  if ds not between 0 and 47 then return jsonb_build_object('ok', false, 'reason', 'Geçersiz VIP yuvası.'); end if;
  select * into d from vip_depo where owner = c.owner and slot = ds for update;
  if d.owner is null then
    insert into vip_depo (owner, slot, item_num, count, durability, kilit_hash, uid) values (c.owner, ds, v.item_num, n, v.durability, v.kilit_hash, v.uid);
  elsif d.item_num = v.item_num and it.countable > 0 then
    if d.count + n > 9999 then return jsonb_build_object('ok', false, 'reason', 'Bu yuvaya daha fazla konamaz.'); end if;
    update vip_depo set count = count + n where owner = c.owner and slot = ds;
  elsif n >= v.count then   -- yer değiştir
    update vip_depo set item_num = v.item_num, count = n, durability = v.durability, kilit_hash = v.kilit_hash, uid = v.uid where owner = c.owner and slot = ds;
    update inventory set item_num = d.item_num, count = d.count, durability = d.durability, kilit_hash = d.kilit_hash, uid = d.uid where char_id = c.id and slot = p_slot;
    return jsonb_build_object('ok', true, 'slot', ds, 'name', it.name, 'count', n, 'takas', true);
  else return jsonb_build_object('ok', false, 'reason', 'Bu VIP yuvası dolu.'); end if;
  if n >= v.count then delete from inventory where char_id = c.id and slot = p_slot; else update inventory set count = count - n where char_id = c.id and slot = p_slot; end if;
  return jsonb_build_object('ok', true, 'slot', ds, 'name', it.name, 'count', n);
end $$;

-- 7) VIP'den çantaya (p_hedef null → çantada uygun ilk yer)
create or replace function ko98.vip_al(p_char bigint, p_vslot int, p_count int default null, p_hedef int default null) returns jsonb language plpgsql security definer set search_path to 'ko98' as $$
declare c characters; d vip_depo; it items; n int; v inventory; sl smallint; h int := p_hedef;
begin
  c := _own(p_char);
  if coalesce(_vip_bitis(c.owner) > now(), false) is not true then return jsonb_build_object('ok', false, 'reason', 'VIP süren bitti. Eşyaların duruyor; VIP Storage Key kullanınca geri açılır.'); end if;
  select * into d from vip_depo where owner = c.owner and slot = p_vslot for update;
  if d.owner is null then return jsonb_build_object('ok', false, 'reason', 'Eşya yok.'); end if;
  select * into it from items where num = d.item_num;
  n := least(d.count, greatest(1, coalesce(p_count, d.count)));
  if h is null then
    sl := _bag_add(c.id, d.item_num, n, d.durability);
    if sl is null then return jsonb_build_object('ok', false, 'reason', 'Çantan dolu.'); end if;
    update inventory set kilit_hash = coalesce(d.kilit_hash, kilit_hash), uid = coalesce(case when it.countable > 0 then null else d.uid end, uid) where char_id = c.id and slot = sl;
    h := sl;
  else
    if h not between 14 and 41 then return jsonb_build_object('ok', false, 'reason', 'Eşyayı çantaya bırakmalısın.'); end if;
    select * into v from inventory where char_id = c.id and slot = h for update;
    if v.char_id is null then
      insert into inventory (char_id, slot, item_num, count, durability, kilit_hash, uid) values (c.id, h, d.item_num, n, coalesce(d.durability, 0), d.kilit_hash, d.uid);
    elsif v.item_num = d.item_num and it.countable > 0 then
      if v.count + n > 9999 then return jsonb_build_object('ok', false, 'reason', 'Bu yuvaya daha fazla konamaz.'); end if;
      update inventory set count = count + n where char_id = c.id and slot = h;
    elsif n >= d.count and v.sure_sn is null and v.bitis is null and v.pet_id is null and not coalesce(v.kiralik, false) then   -- yer değiştir
      update inventory set item_num = d.item_num, count = n, durability = coalesce(d.durability, 0), kilit_hash = d.kilit_hash, uid = d.uid where char_id = c.id and slot = h;
      update vip_depo set item_num = v.item_num, count = v.count, durability = v.durability, kilit_hash = v.kilit_hash, uid = v.uid where owner = c.owner and slot = p_vslot;
      return jsonb_build_object('ok', true, 'slot', h, 'name', it.name, 'count', n, 'takas', true);
    else return jsonb_build_object('ok', false, 'reason', 'Bu çanta yuvası dolu.'); end if;
  end if;
  if n >= d.count then delete from vip_depo where owner = c.owner and slot = p_vslot; else update vip_depo set count = count - n where owner = c.owner and slot = p_vslot; end if;
  return jsonb_build_object('ok', true, 'slot', h, 'name', it.name, 'count', n);
end $$;

-- 8) VIP depo içinde yuva değiştir
create or replace function ko98.vip_tasi(p_char bigint, p_from int, p_to int) returns jsonb language plpgsql security definer set search_path to 'ko98' as $$
declare c characters; a vip_depo; b vip_depo;
begin
  c := _own(p_char);
  if coalesce(_vip_bitis(c.owner) > now(), false) is not true then return jsonb_build_object('ok', false, 'reason', 'VIP süren yok.'); end if;
  if p_from = p_to or p_to not between 0 and 47 then return jsonb_build_object('ok', false, 'reason', 'Geçersiz yuva.'); end if;
  select * into a from vip_depo where owner = c.owner and slot = p_from for update;
  if a.owner is null then return jsonb_build_object('ok', false, 'reason', 'Eşya yok.'); end if;
  select * into b from vip_depo where owner = c.owner and slot = p_to for update;
  delete from vip_depo where owner = c.owner and slot in (p_from, p_to);
  insert into vip_depo (owner, slot, item_num, count, durability, kilit_hash, uid) values (c.owner, p_to, a.item_num, a.count, a.durability, a.kilit_hash, a.uid);
  if b.owner is not null then insert into vip_depo (owner, slot, item_num, count, durability, kilit_hash, uid) values (c.owner, p_from, b.item_num, b.count, b.durability, b.kilit_hash, b.uid); end if;
  return jsonb_build_object('ok', true);
end $$;

revoke all on function ko98._vip_bitis(uuid) from public, anon, authenticated;
revoke all on function ko98.vip_anahtar_kullan(bigint, int), ko98.vip_list(bigint), ko98.vip_koy(bigint, int, int, int), ko98.vip_al(bigint, int, int, int), ko98.vip_tasi(bigint, int, int) from public, anon;
grant execute on function ko98.vip_anahtar_kullan(bigint, int), ko98.vip_list(bigint), ko98.vip_koy(bigint, int, int, int), ko98.vip_al(bigint, int, int, int), ko98.vip_tasi(bigint, int, int) to authenticated;

select 'VIP eşya: ' || (select count(*) from ko98.items where num = 990100000) || ', mağaza satırı: ' || (select count(*) from ko98.pus_esya where item_num = 990100000);
