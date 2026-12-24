-- (k272) 1) Görev penceresi "Teleport": aktif av görevinin hedef moblarından birinin yanına ışınlar.
--          Önce bulunduğun harita, sonra kendi ulus haritan, sonra ortak haritalar; düşman ulus haritası, Ronark Land, klan savaşı ve BDW hariç.
--        2) CR: partide, 50 m içindeki parti üyelerinin kestiği CR mobları da sayılır.
--        3) CR ödülü: 10 → 3 Blessed Upgrade Scroll.
--        4) CR her turda karakter başına 2 kez tamamlanabilir (ilk bitişte sayaç sıfırlanır, ödül her bitişte verilir).
set search_path to ko98;

-- ---------- 1) görev ışınlanması
create or replace function ko98.gorev_isinla(p_char bigint, p_q int) returns jsonb language plpgsql security definer set search_path to 'ko98' as $$
declare c characters; d quest_defs; q char_quests; mobs int[]; r record; dusman text;
begin
  c := _own(p_char);
  select * into q from char_quests where char_id = c.id and quest_id = p_q;
  if q.char_id is null or q.durum <> 1 then return jsonb_build_object('ok', false, 'mesaj', 'Bu görev sende yok.'); end if;
  if c.dead then return jsonb_build_object('ok', false, 'mesaj', 'Ölüyken ışınlanamazsın.'); end if;
  if c.zone in ('in_dungeon04', 'clanfight_b') then return jsonb_build_object('ok', false, 'mesaj', 'Bu haritadan görev ışınlanması yapılamaz.'); end if;
  select * into d from quest_defs where id = p_q;
  select array_agg(distinct (m)::int) into mobs from jsonb_array_elements(d.gruplar) g, jsonb_array_elements_text(g -> 'mobs') m;
  if mobs is null then return jsonb_build_object('ok', false, 'mesaj', 'Bu görevin avlanacak mobu yok.'); end if;
  dusman := case when c.nation = 1 then 'elmo2004' when c.nation = 2 then 'karus2004' else '' end;
  select i.zone, coalesce(i.x, s.x) x, coalesce(i.z, s.z) z into r
  from mob_instances i left join spawners s on s.id = i.spawner_id
  join zones zn on zn.id = i.zone and coalesce(zn.available, true)
  where i.sid = any(mobs) and i.zone not in ('in_dungeon04', 'clanfight_b', 'freezone_b', dusman)
    and coalesce(i.x, s.x) is not null and (i.dead_until is null or i.dead_until < now())
  order by (i.zone = c.zone) desc, (i.zone = case when c.nation = 1 then 'karus2004' else 'elmo2004' end) desc, random()
  limit 1;
  if r.zone is null then return jsonb_build_object('ok', false, 'mesaj', 'Bu görevin moblarına şu an ışınlanılamıyor.'); end if;
  r.x := r.x + (random() - 0.5) * 12; r.z := r.z + (random() - 0.5) * 12;
  update characters set zone = r.zone, x = r.x, z = r.z where id = c.id;
  return jsonb_build_object('ok', true, 'zone', r.zone, 'x', round(r.x::numeric, 1), 'z', round(r.z::numeric, 1), 'degisti', r.zone is distinct from c.zone);
end $$;
revoke all on function ko98.gorev_isinla(bigint, int) from public, anon;
grant execute on function ko98.gorev_isinla(bigint, int) to authenticated;

-- ---------- 2-4) CR
alter table ko98.cr_ilerleme add column if not exists tamam_sayi int not null default 0;
alter table ko98.cr_ilerleme add column if not exists bekleyen int not null default 0;
-- eski kayıtlar: bitmiş ve ödülü verilmemiş tur → 1 bekleyen ödül
update ko98.cr_ilerleme set tamam_sayi = greatest(tamam_sayi, 1), bekleyen = case when not odul_verildi then 1 else 0 end where bitti_at is not null and tamam_sayi = 0;

create or replace function ko98._cr_odul_ver(p_tur bigint, p_char bigint) returns boolean language plpgsql security definer set search_path to 'ko98' as $$
declare bos int; tas int; k int;
begin
  select count(*) into bos from generate_series(14, 41) g where not exists (select 1 from inventory v where v.char_id = p_char and v.slot = g);
  if bos < 4 then return false; end if;
  perform _esya_ekle(p_char, 379021000, 3);   -- (k272) 3 Blessed Upgrade Scroll
  perform _esya_ekle(p_char, (array[379154000, 379155000, 379156000])[1 + floor(random() * 3)::int], 1);   -- Red / Green / Blue Treasure Chest (biri)
  for k in 1 .. 2 loop   -- 2 Fragment, ağırlığa göre
    select item_num into tas from cr_tas t where exists (select 1 from items i where i.num = t.item_num) order by -ln(1 - random()) / greatest(t.agirlik, 1) limit 1;
    if tas is not null then perform _esya_ekle(p_char, tas, 1); end if;
  end loop;
  update cr_ilerleme set bekleyen = greatest(0, bekleyen - 1), odul_verildi = (bekleyen - 1 <= 0) where tur_id = p_tur and char_id = p_char;
  return true;
end $$;

-- tek karakter için sayaç (öldüren ya da yakındaki parti üyesi)
create or replace function ko98._cr_say(p_tur ko98.cr_tur, p_char bigint, p_ad text) returns void language plpgsql security definer set search_path to 'ko98' as $$
declare x jsonb; hedef int; g cr_ilerleme; s jsonb; tamam boolean := true; nm text; yeni int;
begin
  select e into x from jsonb_array_elements(p_tur.liste) e where lower(e->>'ad') = lower(p_ad) limit 1;
  if x is null then return; end if;
  hedef := (x->>'n')::int;
  insert into cr_ilerleme (tur_id, char_id) values (p_tur.id, p_char) on conflict do nothing;
  select * into g from cr_ilerleme where tur_id = p_tur.id and char_id = p_char for update;
  if g.bitti_at is not null or g.tamam_sayi >= 2 or coalesce((g.sayac->>(x->>'ad'))::int, 0) >= hedef then return; end if;
  s := g.sayac || jsonb_build_object(x->>'ad', coalesce((g.sayac->>(x->>'ad'))::int, 0) + 1);
  for x in select e from jsonb_array_elements(p_tur.liste) e loop
    if coalesce((s->>(x->>'ad'))::int, 0) < (x->>'n')::int then tamam := false; end if;
  end loop;
  if not tamam then update cr_ilerleme set sayac = s where tur_id = p_tur.id and char_id = p_char; return; end if;
  yeni := g.tamam_sayi + 1;
  update cr_ilerleme set tamam_sayi = yeni, bekleyen = bekleyen + 1, odul_verildi = false,
    sayac = case when yeni < 2 then '{}'::jsonb else s end,          -- ilk bitiş: ikinci tur için sayaç sıfırlanır
    bitti_at = case when yeni >= 2 then now() end,
    sira = coalesce(sira, (select count(*) + 1 from cr_ilerleme where tur_id = p_tur.id and tamam_sayi >= 1))
  where tur_id = p_tur.id and char_id = p_char returning * into g;
  perform _cr_odul_ver(p_tur.id, p_char);
  select name into nm from characters where id = p_char;
  begin
    insert into announcements (char_id, name, text, zone) values (p_char, nm, format('[CR] %s Collection Race''i tamamladı (%s/2)!', nm, yeni), 'freezone_b');
  exception when others then null; end;
end $$;

-- mob öldürünce (_mob_hit / sv_mob_hit): öldüren + 50 m içindeki yaşayan parti üyeleri (aynı harita)
create or replace function ko98._cr_oldur(p_char bigint, p_zone text, p_ad text) returns void language plpgsql security definer set search_path to 'ko98' as $$
declare t cr_tur; c characters; r record;
begin
  if p_zone is distinct from 'freezone_b' then return; end if;
  t := _cr_aktif(); if t.id is null then return; end if;
  if not exists (select 1 from jsonb_array_elements(t.liste) e where lower(e->>'ad') = lower(p_ad)) then return; end if;
  perform _cr_say(t, p_char, p_ad);
  if exists (select 1 from parti_uye where char_id = p_char) then
    select * into c from characters where id = p_char;
    for r in select * from _parti_cevrim(p_char) loop
      if r.id = p_char or r.zone is distinct from p_zone or r.olu or sqrt(power(coalesce(r.x, 0) - coalesce(c.x, 0), 2) + power(coalesce(r.z, 0) - coalesce(c.z, 0), 2)) > 50 then continue; end if;
      perform _cr_say(t, r.id, p_ad);
    end loop;
  end if;
exception when others then
  raise warning 'cr: %', sqlerrm;
end $$;

create or replace function ko98.cr_durum(p_char bigint) returns jsonb language plpgsql security definer set search_path to 'ko98' as $$
declare c characters; t cr_tur; g cr_ilerleme;
begin
  c := _own(p_char);
  t := _cr_aktif(); if t.id is null then return jsonb_build_object('aktif', false); end if;
  select * into g from cr_ilerleme where tur_id = t.id and char_id = c.id;
  return jsonb_build_object('aktif', true, 'bitis', t.bitis,
    'liste', (select jsonb_agg(jsonb_build_object('ad', e->>'ad', 'n', (e->>'n')::int, 'k', coalesce((g.sayac->>(e->>'ad'))::int, 0))) from jsonb_array_elements(t.liste) e),
    'bitti', g.bitti_at is not null, 'tamam', coalesce(g.tamam_sayi, 0), 'hak', 2, 'sira', g.sira, 'odul_bekliyor', coalesce(g.bekleyen, 0) > 0,
    'bitiren', (select count(*) from cr_ilerleme where tur_id = t.id and tamam_sayi >= 1));
end $$;

create or replace function ko98.cr_odul_al(p_char bigint) returns jsonb language plpgsql security definer set search_path to 'ko98' as $$
declare c characters; g cr_ilerleme;
begin
  c := _own(p_char);
  select * into g from cr_ilerleme where char_id = c.id and bekleyen > 0 and coalesce(bitti_at, now()) > now() - interval '1 day' order by tur_id desc limit 1 for update;
  if g.char_id is null then return jsonb_build_object('ok', false, 'reason', 'Bekleyen CR ödülü yok.'); end if;
  if not _cr_odul_ver(g.tur_id, c.id) then return jsonb_build_object('ok', false, 'reason', 'Çantanda en az 4 boş yer aç.'); end if;
  return jsonb_build_object('ok', true);
end $$;

revoke all on function ko98._cr_odul_ver(bigint, bigint), ko98._cr_say(ko98.cr_tur, bigint, text), ko98._cr_oldur(bigint, text, text) from public, anon, authenticated;
revoke all on function ko98.cr_durum(bigint), ko98.cr_odul_al(bigint) from public, anon;
grant execute on function ko98.cr_durum(bigint), ko98.cr_odul_al(bigint) to authenticated;

-- CR duyuru metnindeki ödül
do $$
declare d text;
begin
  d := pg_get_functiondef('ko98._cr_aktif()'::regprocedure);
  d := regexp_replace(d, 'Bitiren [^'']*kazanır[^'']*', 'Bitiren 3 Blessed Upgrade Scroll, 1 Treasure Chest ve 2 Bifrost Fragment kazanır. Her turda 2 kez tamamlanabilir.');
  execute d;
end $$;

notify pgrst, 'reload schema';
select 'görev ışınlanması + CR (parti, 3 Blessed, 2 tekrar) hazır';
