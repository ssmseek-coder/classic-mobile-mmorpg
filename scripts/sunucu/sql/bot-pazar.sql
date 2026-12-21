-- ASGARD — sunucu botlarının pazarından (Moradon, örs çevresi) satın alma (k191).
--   Stok oyun sunucusu tarafından yazılır (bot_pazar_kayit, 2 saatte bir tazelenir). Oyuncu bot_pazar_al ile Noah ödeyip alır; eşya çantasına girer.
create table if not exists ko98.bot_pazar (
  k integer not null, idx smallint not null, item_num integer not null, count integer not null check (count >= 0), price bigint not null check (price > 0),
  ad text not null, x real not null, z real not null, primary key (k, idx));
alter table ko98.bot_pazar enable row level security;
drop policy if exists bot_pazar_oku on ko98.bot_pazar;
create policy bot_pazar_oku on ko98.bot_pazar for select using (true);
grant select on ko98.bot_pazar to anon, authenticated;

create or replace function ko98.bot_pazar_kayit(p jsonb) returns integer language plpgsql security definer set search_path to 'ko98' as $$
declare n int;
begin
  delete from bot_pazar where true;   -- pg_safeupdate: WHERE zorunlu
  insert into bot_pazar (k, idx, item_num, count, price, ad, x, z)
    select (e->>'k')::int, (e->>'idx')::smallint, (e->>'item')::int, (e->>'count')::int, (e->>'price')::bigint, left(e->>'ad', 20), (e->>'x')::real, (e->>'z')::real
    from jsonb_array_elements(p) e join items i on i.num = (e->>'item')::int;
  get diagnostics n = row_count; return n;
end $$;
revoke all on function ko98.bot_pazar_kayit(jsonb) from public, anon, authenticated;
grant execute on function ko98.bot_pazar_kayit(jsonb) to service_role;

create or replace function ko98.bot_pazar_al(p_char bigint, p_k integer, p_idx integer, p_count integer, p_x real, p_z real) returns jsonb
language plpgsql security definer set search_path to 'ko98' as $$
declare c characters; m bot_pazar; it items; adet int; tutar bigint; s smallint;
begin
  c := _own(p_char);
  if c.dead then return jsonb_build_object('ok', false, 'reason', 'You are dead.'); end if;
  select * into m from bot_pazar where k = p_k and idx = p_idx for update;
  if m.k is null or m.count <= 0 then return jsonb_build_object('ok', false, 'reason', 'Bu eşya satıldı.'); end if;
  if c.zone <> 'moradon' or sqrt((m.x - p_x) ^ 2 + (m.z - p_z) ^ 2) > 12 then return jsonb_build_object('ok', false, 'reason', 'Satıcıya çok uzaksın.'); end if;
  select * into it from items where num = m.item_num;
  adet := greatest(1, least(coalesce(p_count, 1), m.count));
  tutar := m.price * adet;
  if c.gold < tutar then return jsonb_build_object('ok', false, 'reason', 'Yeterli Noah yok.'); end if;
  if coalesce(it.countable, 0) > 0 then s := _esya_ekle(c.id, m.item_num, adet);
  else adet := 1; tutar := m.price; s := _bos_yuva(c.id); if s is not null then insert into inventory(char_id, slot, item_num, count, durability) values (c.id, s, m.item_num, 1, it.duration); end if; end if;
  if s is null then return jsonb_build_object('ok', false, 'reason', 'Çantan dolu.'); end if;
  update characters set gold = gold - tutar where id = c.id returning * into c;
  update bot_pazar set count = count - adet where k = m.k and idx = m.idx;
  return jsonb_build_object('ok', true, 'ad', it.name, 'adet', adet, 'tutar', tutar, 'kc', false, 'gold', c.gold, 'kalan', m.count - adet);
end $$;
revoke all on function ko98.bot_pazar_al(bigint, integer, integer, integer, real, real) from public, anon;
grant execute on function ko98.bot_pazar_al(bigint, integer, integer, integer, real, real) to authenticated;
notify pgrst, 'reload schema';
select 'bot pazarı hazır (stok sunucu tarafından yazılır)';
