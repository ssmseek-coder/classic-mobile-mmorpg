-- (k244) CR ödülü: 10 Blessed Upgrade Scroll + Red / Green / Blue Treasure Chest'ten rastgele 1 tane
--   + %30 şansla taş listesinden (cr_tas) rastgele 1 taş. Abyss Gem kaldırıldı.
--   Taşlar (Black / Blue / Bifrost) oyunda henüz yok; eklenince cr_tas tablosuna yazılır.
set search_path to ko98;

create table if not exists ko98.cr_tas (item_num int primary key, ad text);
alter table ko98.cr_tas enable row level security;

create or replace function ko98._cr_odul_ver(p_tur bigint, p_char bigint) returns boolean language plpgsql security definer set search_path to 'ko98' as $$
declare bos int; tas int;
begin
  select count(*) into bos from generate_series(14, 41) g where not exists (select 1 from inventory v where v.char_id = p_char and v.slot = g);
  if bos < 3 then return false; end if;
  perform _esya_ekle(p_char, 379021000, 10);   -- Blessed Upgrade Scroll
  perform _esya_ekle(p_char, (array[379154000, 379155000, 379156000])[1 + floor(random() * 3)::int], 1);   -- Red / Green / Blue Treasure Chest (biri)
  if random() < 0.30 then
    select item_num into tas from cr_tas t where exists (select 1 from items i where i.num = t.item_num) order by random() limit 1;
    if tas is not null then perform _esya_ekle(p_char, tas, 1); end if;
  end if;
  update cr_ilerleme set odul_verildi = true where tur_id = p_tur and char_id = p_char;
  return true;
end $$;
revoke all on function ko98._cr_odul_ver(bigint, bigint) from public, anon, authenticated;

-- cr_odul_al'daki yer mesajı
do $$
declare d text;
begin
  d := pg_get_functiondef('ko98.cr_odul_al(bigint)'::regprocedure);
  d := replace(d, 'Çantanda en az 5 boş yer aç.', 'Çantanda en az 3 boş yer aç.');
  execute d;
end $$;

-- başlangıç duyurusundaki ödül metni
do $$
declare d text;
begin
  d := pg_get_functiondef('ko98._cr_aktif()'::regprocedure);
  d := replace(d, 'Bitiren Abyss Gem, 10 Blessed Upgrade Scroll ve 3 Treasure Chest kazanır.', 'Bitiren 10 Blessed Upgrade Scroll ve 1 Treasure Chest kazanır, %%30 şansla taş.');
  execute d;
end $$;

select 'CR ödülü güncellendi; taş listesinde ' || count(*) || ' eşya' from ko98.cr_tas;
