-- (k239) Moradon pazarında dolaşan alıcı botlar: oyuncuların kurduğu pazarlardan (satış tezgâhı) alışveriş yapar.
--   Kurallar (ekonomi bozulmasın diye):
--   * yalnız Noah ile satılan eşyalar (KC satışları alınmaz), yalnız Moradon
--   * birim fiyat, eşyanın NPC fiyatının en çok %50'si olmalı (pahalı koyulan eşyayı bot almaz)
--   * bir pazardan 10 dakikada en çok 1 alım, bir oyuncudan günde en çok 8 alım
--   Botların yürümesi ve sırası oyun sunucusunda (botlar.js); burada yalnız hedef seçimi ve satın alma.
set search_path to ko98;

create table if not exists ko98.bot_pazar_alim (
  id bigserial primary key, satici bigint not null, item_num int not null, adet int not null, tutar bigint not null, bot text, at timestamptz not null default now());
create index if not exists bot_pazar_alim_satici_at on ko98.bot_pazar_alim (satici, at desc);
alter table ko98.bot_pazar_alim enable row level security;

create or replace function ko98._bot_alim_uygun(p_satici bigint) returns boolean language sql stable set search_path to 'ko98' as $$
  select not exists (select 1 from bot_pazar_alim a where a.satici = p_satici and a.at > now() - interval '10 minutes')
     and (select count(*) from bot_pazar_alim a where a.satici = p_satici and a.at > now() - interval '1 day') < 8
$$;

-- en çok 3 aday: [{s: satıcı, i: eşya sırası, x, z}]
create or replace function ko98.bot_pazar_alici_hedef() returns jsonb language sql security definer set search_path to 'ko98' as $$
  select coalesce(jsonb_agg(jsonb_build_object('s', q.char_id, 'i', q.idx, 'x', q.x, 'z', q.z)), '[]'::jsonb) from (
    select distinct on (st.char_id) st.char_id, m.idx, st.x, st.z
    from merchant_stalls st join merchant_items m on m.char_id = st.char_id join items it on it.num = m.item_num
    where st.zone = 'moradon' and coalesce(st.tur, 'sat') <> 'al' and st.char_id > 0
      and not m.kc and it.buy_price > 0 and m.price <= it.buy_price * 0.5 and _bot_alim_uygun(st.char_id)
    order by st.char_id, random()) q
  order by random() limit 3
$$;

create or replace function ko98.bot_pazar_alici_al(p_satici bigint, p_idx int, p_bot text default null) returns jsonb language plpgsql security definer set search_path to 'ko98' as $$
declare st merchant_stalls; m merchant_items; it items; adet int; tutar bigint;
begin
  select * into st from merchant_stalls where char_id = p_satici for update;
  if st.char_id is null or st.zone <> 'moradon' or coalesce(st.tur, 'sat') = 'al' then return jsonb_build_object('ok', false, 'reason', 'pazar yok'); end if;
  if not _bot_alim_uygun(p_satici) then return jsonb_build_object('ok', false, 'reason', 'sınır'); end if;
  select * into m from merchant_items where char_id = p_satici and idx = p_idx for update;
  if m.char_id is null or m.kc then return jsonb_build_object('ok', false, 'reason', 'eşya yok'); end if;
  select * into it from items where num = m.item_num;
  if coalesce(it.buy_price, 0) <= 0 or m.price > it.buy_price * 0.5 then return jsonb_build_object('ok', false, 'reason', 'pahalı'); end if;
  adet := case when it.countable > 0 then least(m.count, 1 + floor(random() * least(m.count, 10))::int) else 1 end;
  tutar := m.price * adet;
  update characters set gold = least(gold + tutar, 2100000000) where id = p_satici;
  update merchant_stalls set satilan_adet = satilan_adet + adet, kazanc = kazanc + tutar where char_id = p_satici;
  perform _gunluk_puan(p_satici, 0, 1);
  insert into bot_pazar_alim (satici, item_num, adet, tutar, bot) values (p_satici, m.item_num, adet, tutar, left(p_bot, 32));
  if m.count > adet then update merchant_items set count = count - adet where char_id = p_satici and idx = p_idx;
  else delete from merchant_items where char_id = p_satici and idx = p_idx; end if;
  if not exists (select 1 from merchant_items where char_id = p_satici) then
    perform _pazar_ozet_posta(p_satici, 0);
    delete from merchant_stalls where char_id = p_satici;
    return jsonb_build_object('ok', true, 'ad', it.name, 'adet', adet, 'tutar', tutar, 'kapandi', true);
  end if;
  return jsonb_build_object('ok', true, 'ad', it.name, 'adet', adet, 'tutar', tutar);
end $$;

revoke all on function ko98.bot_pazar_alici_hedef(), ko98.bot_pazar_alici_al(bigint, int, text), ko98._bot_alim_uygun(bigint) from public, anon, authenticated;
grant execute on function ko98.bot_pazar_alici_hedef(), ko98.bot_pazar_alici_al(bigint, int, text), ko98._bot_alim_uygun(bigint) to service_role;

select 'Alıcı bot fonksiyonları hazır; şu an uygun aday: ' || jsonb_array_length(ko98.bot_pazar_alici_hedef());
