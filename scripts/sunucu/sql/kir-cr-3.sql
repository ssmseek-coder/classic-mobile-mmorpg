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
