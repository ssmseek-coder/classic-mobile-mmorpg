-- (k247) CR'nin tamamı tek seferde: cr-etkinlik + cr-havuz-2 + kir-cr-3 (sırayla). Tekrar çalıştırmak zararsız.
-- (k242) CR (Collection Race) — Ronark Land. Her saat başı yeni tur başlar, 1 saat sürer.
--   Her turda bölgedeki moblardan rastgele 3 tür seçilir, her birinden 15 kesmek gerekir.
--   Bitiren oyuncu: 1 Abyss Gem, 10 Blessed Upgrade Scroll, Red + Green + Blue Treasure Chest (birer tane).
--   Çantada 5 boş yer yoksa ödül bekler; oyuncu yer açıp CR penceresindeki "Ödülü al" ile alır.
--   Tur zamanlayıcıya gerek duymaz: saatin ilk öldürmesinde / ilk bakışında kendiliğinden açılır.
set search_path to ko98;

create table if not exists ko98.cr_tur (
  id bigserial primary key, baslangic timestamptz not null unique, bitis timestamptz not null, zone text not null default 'freezone_b', liste jsonb not null);
create table if not exists ko98.cr_ilerleme (
  tur_id bigint not null references ko98.cr_tur(id) on delete cascade, char_id bigint not null, sayac jsonb not null default '{}'::jsonb,
  bitti_at timestamptz, sira int, odul_verildi boolean not null default false, primary key (tur_id, char_id));
alter table ko98.cr_tur enable row level security;
alter table ko98.cr_ilerleme enable row level security;

-- CR'de istenebilecek moblar (Ronark'ta doğurucusu yoksa listeye girmez)
create table if not exists ko98.cr_havuz (ad text primary key, n int not null default 15);
alter table ko98.cr_havuz enable row level security;
insert into ko98.cr_havuz (ad, n) values ('Lycaon', 15), ('Berk', 15), ('Duke', 15), ('Barkira', 15), ('Bone Collecter', 15), ('Bach', 15),
  ('Bishop', 15), ('Riote', 15), ('Lesath', 15), ('Atross', 15), ('Baron', 15), ('Cardinal', 15), ('Lupus', 15), ('Harunga', 15), ('Lamia', 15), ('Deruvish', 15)
on conflict (ad) do nothing;

create or replace function ko98._cr_aktif() returns ko98.cr_tur language plpgsql security definer set search_path to 'ko98' as $$
declare t cr_tur; bas timestamptz := date_trunc('hour', now()); l jsonb;
begin
  select * into t from cr_tur where baslangic = bas;
  if t.id is not null then return t; end if;
  select coalesce(jsonb_agg(jsonb_build_object('ad', q.ad, 'n', q.n)), '[]'::jsonb) into l from (
    select h.ad, h.n from cr_havuz h
    where exists (select 1 from spawners s join monsters m on m.sid = s.sid where s.zone = 'freezone_b' and s.enabled and not coalesce(s.egg, false) and lower(m.name) = lower(h.ad))
    order by random() limit 3) q;
  if jsonb_array_length(l) = 0 then return null; end if;
  insert into cr_tur (baslangic, bitis, liste) values (bas, bas + interval '1 hour', l) on conflict (baslangic) do nothing returning * into t;
  if t.id is null then select * into t from cr_tur where baslangic = bas; return t; end if;
  begin
    insert into announcements (char_id, name, text, zone) values (null, 'CR', format('[CR] Collection Race başladı! Ronark Land: %s. Bitiren Abyss Gem, 10 Blessed Upgrade Scroll ve 3 Treasure Chest kazanır.',
      (select string_agg((x->>'ad') || ' ' || (x->>'n'), ', ') from jsonb_array_elements(l) x)), 'freezone_b');
  exception when others then null; end;
  delete from cr_tur where baslangic < now() - interval '3 days';
  return t;
end $$;

create or replace function ko98._cr_odul_ver(p_tur bigint, p_char bigint) returns boolean language plpgsql security definer set search_path to 'ko98' as $$
declare bos int;
begin
  select count(*) into bos from generate_series(14, 41) g where not exists (select 1 from inventory v where v.char_id = p_char and v.slot = g);
  if bos < 5 then return false; end if;
  perform _esya_ekle(p_char, 379106000, 1);    -- Abyss Gem
  perform _esya_ekle(p_char, 379021000, 10);   -- Blessed Upgrade Scroll
  perform _esya_ekle(p_char, 379154000, 1);    -- Red Treasure Chest
  perform _esya_ekle(p_char, 379155000, 1);    -- Green Treasure Chest
  perform _esya_ekle(p_char, 379156000, 1);    -- Blue Treasure Chest
  update cr_ilerleme set odul_verildi = true where tur_id = p_tur and char_id = p_char;
  return true;
end $$;

-- mob öldürünce (_mob_hit / sv_mob_hit). Hata olursa savaşı asla bozmaz.
create or replace function ko98._cr_oldur(p_char bigint, p_zone text, p_ad text) returns void language plpgsql security definer set search_path to 'ko98' as $$
declare t cr_tur; x jsonb; hedef int; g cr_ilerleme; s jsonb; tamam boolean := true; nm text;
begin
  if p_zone is distinct from 'freezone_b' then return; end if;
  t := _cr_aktif(); if t.id is null then return; end if;
  select e into x from jsonb_array_elements(t.liste) e where lower(e->>'ad') = lower(p_ad) limit 1;
  if x is null then return; end if;
  hedef := (x->>'n')::int;
  insert into cr_ilerleme (tur_id, char_id) values (t.id, p_char) on conflict do nothing;
  select * into g from cr_ilerleme where tur_id = t.id and char_id = p_char for update;
  if g.bitti_at is not null or coalesce((g.sayac->>(x->>'ad'))::int, 0) >= hedef then return; end if;
  s := g.sayac || jsonb_build_object(x->>'ad', coalesce((g.sayac->>(x->>'ad'))::int, 0) + 1);
  for x in select e from jsonb_array_elements(t.liste) e loop
    if coalesce((s->>(x->>'ad'))::int, 0) < (x->>'n')::int then tamam := false; end if;
  end loop;
  if not tamam then update cr_ilerleme set sayac = s where tur_id = t.id and char_id = p_char; return; end if;
  update cr_ilerleme set sayac = s, bitti_at = now(), sira = (select count(*) + 1 from cr_ilerleme where tur_id = t.id and bitti_at is not null)
  where tur_id = t.id and char_id = p_char returning * into g;
  perform _cr_odul_ver(t.id, p_char);
  select name into nm from characters where id = p_char;
  begin
    insert into announcements (char_id, name, text, zone) values (p_char, nm, format('[CR] %s Collection Race''i %s. sırada tamamladı!', nm, g.sira), 'freezone_b');
  exception when others then null; end;
exception when others then
  raise warning 'cr: %', sqlerrm;
end $$;

-- oyuncunun CR durumu (Ronark'taki CR penceresi)
create or replace function ko98.cr_durum(p_char bigint) returns jsonb language plpgsql security definer set search_path to 'ko98' as $$
declare c characters; t cr_tur; g cr_ilerleme;
begin
  c := _own(p_char);
  t := _cr_aktif(); if t.id is null then return jsonb_build_object('aktif', false); end if;
  select * into g from cr_ilerleme where tur_id = t.id and char_id = c.id;
  return jsonb_build_object('aktif', true, 'bitis', t.bitis,
    'liste', (select jsonb_agg(jsonb_build_object('ad', e->>'ad', 'n', (e->>'n')::int, 'k', coalesce((g.sayac->>(e->>'ad'))::int, 0))) from jsonb_array_elements(t.liste) e),
    'bitti', g.bitti_at is not null, 'sira', g.sira, 'odul_bekliyor', g.bitti_at is not null and not g.odul_verildi,
    'bitiren', (select count(*) from cr_ilerleme where tur_id = t.id and bitti_at is not null));
end $$;

create or replace function ko98.cr_odul_al(p_char bigint) returns jsonb language plpgsql security definer set search_path to 'ko98' as $$
declare c characters; g cr_ilerleme;
begin
  c := _own(p_char);
  select * into g from cr_ilerleme where char_id = c.id and bitti_at is not null and not odul_verildi and bitti_at > now() - interval '1 day' order by bitti_at desc limit 1 for update;
  if g.char_id is null then return jsonb_build_object('ok', false, 'reason', 'Bekleyen CR ödülü yok.'); end if;
  if not _cr_odul_ver(g.tur_id, c.id) then return jsonb_build_object('ok', false, 'reason', 'Çantanda en az 5 boş yer aç.'); end if;
  return jsonb_build_object('ok', true);
end $$;

revoke all on function ko98._cr_aktif(), ko98._cr_odul_ver(bigint, bigint), ko98._cr_oldur(bigint, text, text) from public, anon, authenticated;
revoke all on function ko98.cr_durum(bigint), ko98.cr_odul_al(bigint) from public, anon;
grant execute on function ko98.cr_durum(bigint), ko98.cr_odul_al(bigint) to authenticated;

-- öldürme sayacına bağla (_mob_hit ve sv_mob_hit)
do $$
declare f record; d text; y text; n int := 0;
begin
  for f in select p.oid, p.proname from pg_proc p where p.pronamespace = 'ko98'::regnamespace and p.proname in ('_mob_hit', 'sv_mob_hit') loop
    d := pg_get_functiondef(f.oid);
    if position('k242 cr' in d) > 0 then n := n + 1; continue; end if;
    y := replace(d, 'v_gorev := _gorev_oldur(c.id, m.sid);', 'v_gorev := _gorev_oldur(c.id, m.sid); perform _cr_oldur(c.id, c.zone, m.name);   /* k242 cr */');
    if y = d then raise warning '%: öldürme satırı bulunamadı', f.proname; continue; end if;
    execute y; n := n + 1;
  end loop;
  raise notice 'CR öldürme sayacı bağlandı: % fonksiyon', n;
end $$;

select 'CR havuzunda Ronark''ta bulunan mob: ' || count(*) from ko98.cr_havuz h
where exists (select 1 from ko98.spawners s join ko98.monsters m on m.sid = s.sid where s.zone = 'freezone_b' and s.enabled and not coalesce(s.egg, false) and lower(m.name) = lower(h.ad));
-- (k243) CR mob listesi: bosslar çıkarıldı. Her turda Atross + Riote sabit, üçüncü mob
--   Cardinal / Ancient / Treant / Dragon Tooth Soldier / Dragon Tooth Commander arasından sırayla değil rastgele döner.
--   Her biri 15 kesim. Ronark'ta doğurucusu olmayan mob seçilmez (çıktıda hangilerinin bulunduğu yazar).
--   Önce cr-etkinlik.sql çalıştırılmış olmalı.
set search_path to ko98;

alter table ko98.cr_havuz add column if not exists tur text not null default 'donen';
delete from ko98.cr_havuz where true;
insert into ko98.cr_havuz (ad, n, tur) values
  ('Atross', 15, 'sabit'), ('Riote', 15, 'sabit'),
  ('Cardinal', 15, 'donen'), ('Ancient', 15, 'donen'), ('Treant', 15, 'donen'), ('Dragon Tooth Soldier', 15, 'donen'), ('Dragon Tooth Commander', 15, 'donen');

create or replace function ko98._cr_aktif() returns ko98.cr_tur language plpgsql security definer set search_path to 'ko98' as $$
declare t cr_tur; bas timestamptz := date_trunc('hour', now()); l jsonb;
begin
  select * into t from cr_tur where baslangic = bas;
  if t.id is not null then return t; end if;
  with var as (
    select h.* from cr_havuz h
    where exists (select 1 from spawners s join monsters m on m.sid = s.sid where s.zone = 'freezone_b' and s.enabled and not coalesce(s.egg, false) and lower(m.name) = lower(h.ad)))
  select coalesce(jsonb_agg(jsonb_build_object('ad', q.ad, 'n', q.n) order by q.s), '[]'::jsonb) into l from (
    select ad, n, 0 s from var where tur = 'sabit'
    union all (select ad, n, 1 from var where tur = 'donen' order by random() limit 1)) q;
  if jsonb_array_length(l) = 0 then return null; end if;
  insert into cr_tur (baslangic, bitis, liste) values (bas, bas + interval '1 hour', l) on conflict (baslangic) do nothing returning * into t;
  if t.id is null then select * into t from cr_tur where baslangic = bas; return t; end if;
  begin
    insert into announcements (char_id, name, text, zone) values (null, 'CR', format('[CR] Collection Race başladı! Ronark Land: %s. Bitiren Abyss Gem, 10 Blessed Upgrade Scroll ve 3 Treasure Chest kazanır.',
      (select string_agg((x->>'ad') || ' ' || (x->>'n'), ', ') from jsonb_array_elements(l) x)), 'freezone_b');
  exception when others then null; end;
  delete from cr_tur where baslangic < now() - interval '3 days';
  return t;
end $$;
revoke all on function ko98._cr_aktif() from public, anon, authenticated;

-- şu anki turu yeni listeyle yeniden başlat (ilerlemeler sıfırlanır)
delete from ko98.cr_tur where baslangic = date_trunc('hour', now());

select h.tur || ': ' || h.ad || case when exists (select 1 from ko98.spawners s join ko98.monsters m on m.sid = s.sid where s.zone = 'freezone_b' and s.enabled and not coalesce(s.egg, false) and lower(m.name) = lower(h.ad)) then ' ✓ Ronark''ta var' else ' ✗ Ronark''ta YOK (seçilmez)' end
from ko98.cr_havuz h order by h.tur desc, h.ad;
-- (k247) 1) Treasure Chest (Red / Green / Blue) ve 7 Bifrost Fragment çantada çift tıklayınca kırılır (her yerde; Moira gerekmez)
--        Ödül tabloları sandik_degisim'deki (Moira ile aynı).
--        2) CR ödülü: 10 Blessed Upgrade Scroll + rastgele 1 Treasure Chest + rastgele 2 Fragment (değerli taş daha nadir).
set search_path to ko98;

create or replace function ko98.esya_kir(p_char bigint, p_slot int) returns jsonb language plpgsql security definer set search_path to 'ko98' as $$
declare c characters; v inventory; secilen int; toplam int; zar int; r record; acc int := 0; kazanilan int; yeni smallint;
begin
  c := _own(p_char);
  select * into v from inventory where char_id = c.id and slot = p_slot and (slot between 14 and 41 or slot between 54 and 90) for update;
  if v.char_id is null then return jsonb_build_object('ok', false, 'mesaj', 'Eşya bulunamadı.'); end if;
  if v.item_num not in (379154000, 379155000, 379156000, 389160000, 389161000, 389162000, 389163000, 389164000, 389165000, 389166000) then
    return jsonb_build_object('ok', false, 'mesaj', 'Bu eşya kırılamaz.'); end if;
  if not exists (select 1 from sandik_degisim where sandik = v.item_num and oran > 0) then return jsonb_build_object('ok', false, 'mesaj', 'Bu eşyanın ödülü henüz tanımlı değil.'); end if;
  if v.count <= 1 then null; elsif _bos_yuva(c.id) is null then return jsonb_build_object('ok', false, 'mesaj', 'Çantanda boş yer yok.'); end if;
  select id into secilen from (select distinct id from sandik_degisim where sandik = v.item_num) q order by random() limit 1;
  select sum(oran) into toplam from sandik_degisim where id = secilen and oran > 0;
  zar := floor(random() * toplam)::int;
  for r in select item_num, oran from sandik_degisim where id = secilen and oran > 0 order by sira loop
    acc := acc + r.oran;
    if zar < acc then kazanilan := r.item_num; exit; end if;
  end loop;
  perform _esya_harca(c.id, p_slot);
  yeni := _esya_ekle(c.id, kazanilan, 1);
  perform _unique_duyur(c.id, kazanilan);
  return jsonb_build_object('ok', true, 'num', kazanilan, 'ad', (select name from items where num = kazanilan), 'slot', yeni);
end $$;
revoke all on function ko98.esya_kir(bigint, int) from public, anon;
grant execute on function ko98.esya_kir(bigint, int) to authenticated;

-- CR: Fragment ağırlıkları (değerli taş daha nadir)
create table if not exists ko98.cr_tas (item_num int primary key, ad text);
alter table ko98.cr_tas add column if not exists agirlik int not null default 1;
insert into ko98.cr_tas (item_num, ad, agirlik) values
  (389160000, 'Fragment of Arrogance', 30), (389161000, 'Fragment of Gluttony', 25), (389162000, 'Fragment of Rage', 18), (389163000, 'Fragment of Sloth', 12),
  (389164000, 'Fragment of Lechery', 8), (389165000, 'Fragment of Jealousy', 5), (389166000, 'Fragment of Avarice', 2)
on conflict (item_num) do update set agirlik = excluded.agirlik, ad = excluded.ad;
delete from ko98.cr_tas where item_num not between 389160000 and 389166000;

create or replace function ko98._cr_odul_ver(p_tur bigint, p_char bigint) returns boolean language plpgsql security definer set search_path to 'ko98' as $$
declare bos int; tas int; k int;
begin
  select count(*) into bos from generate_series(14, 41) g where not exists (select 1 from inventory v where v.char_id = p_char and v.slot = g);
  if bos < 4 then return false; end if;
  perform _esya_ekle(p_char, 379021000, 10);   -- 10 Blessed Upgrade Scroll
  perform _esya_ekle(p_char, (array[379154000, 379155000, 379156000])[1 + floor(random() * 3)::int], 1);   -- Red / Green / Blue Treasure Chest (biri)
  for k in 1 .. 2 loop   -- 2 Fragment, ağırlığa göre
    select item_num into tas from cr_tas t where exists (select 1 from items i where i.num = t.item_num) order by -ln(1 - random()) / greatest(t.agirlik, 1) limit 1;
    if tas is not null then perform _esya_ekle(p_char, tas, 1); end if;
  end loop;
  update cr_ilerleme set odul_verildi = true where tur_id = p_tur and char_id = p_char;
  return true;
end $$;
revoke all on function ko98._cr_odul_ver(bigint, bigint) from public, anon, authenticated;

do $$
declare d text;
begin
  d := pg_get_functiondef('ko98.cr_odul_al(bigint)'::regprocedure);
  d := replace(replace(d, 'Çantanda en az 3 boş yer aç.', 'Çantanda en az 4 boş yer aç.'), 'Çantanda en az 5 boş yer aç.', 'Çantanda en az 4 boş yer aç.');
  execute d;
  d := pg_get_functiondef('ko98._cr_aktif()'::regprocedure);
  d := regexp_replace(d, 'Bitiren [^'']*kazanır[^'']*', 'Bitiren 10 Blessed Upgrade Scroll, 1 Treasure Chest ve 2 Bifrost Fragment kazanır.');
  execute d;
end $$;

select 'esya_kir hazır; kırılabilir ödül tablosu olan eşya: ' || count(distinct sandik) || '/10, CR fragment ağırlıkları: ' || (select string_agg(ad || '=' || agirlik, ', ' order by agirlik desc) from ko98.cr_tas)
from ko98.sandik_degisim where sandik in (379154000, 379155000, 379156000, 389160000, 389161000, 389162000, 389163000, 389164000, 389165000, 389166000);
