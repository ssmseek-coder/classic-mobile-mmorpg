-- ASGARD — GB Al / Sat (oyuncular arası, IBAN ile, emanetli). 1 GB = 100.000.000 Noah.
--   İlan açılınca GB satıcının karakterinden alınıp emanete konur. Alıcı miktar ayırtır (30 dk) → IBAN yalnız ona görünür →
--   havale yapıp "Ödemeyi yaptım" der → satıcı "Ödeme geldi" der → GB alıcının karakterine eklenir (21 milyar sınırını aşan kısım depoya).
--   Satıcı "Ödeme gelmedi" derse: alıcı ödedim dememişse ayırtma iptal; dediyse itiraz (GB ayrılı kalır, GM karar verir).
create table if not exists ko98.gb_ilan (
  id bigserial primary key, owner uuid not null, char_id bigint not null references ko98.characters(id) on delete restrict,
  gb integer not null check (gb > 0), kalan integer not null check (kalan >= 0), fiyat numeric(10,2) not null check (fiyat > 0),
  min_gb integer not null default 1 check (min_gb > 0), iban text not null, iban_ad text not null, notu text not null default '',
  durum text not null default 'acik' check (durum in ('acik', 'kapali', 'bitti')),
  created_at timestamptz not null default now(), updated_at timestamptz not null default now());
create table if not exists ko98.gb_alim (
  id bigserial primary key, ilan_id bigint not null references ko98.gb_ilan(id) on delete restrict, owner uuid not null,
  char_id bigint not null references ko98.characters(id) on delete restrict, gb integer not null check (gb > 0), tutar numeric(12,2) not null,
  kod text not null, durum text not null default 'ayrildi' check (durum in ('ayrildi', 'bildirildi', 'tamam', 'iptal', 'itiraz')),
  son timestamptz not null, created_at timestamptz not null default now(), updated_at timestamptz not null default now(), notu text);
create index if not exists gb_ilan_durum on ko98.gb_ilan (durum, fiyat);
create index if not exists gb_alim_ilan on ko98.gb_alim (ilan_id, durum);
create index if not exists gb_alim_owner on ko98.gb_alim (owner, created_at desc);
alter table ko98.gb_ilan enable row level security;
alter table ko98.gb_alim enable row level security;   -- doğrudan okuma yok: her şey aşağıdaki fonksiyonlarla

create or replace function ko98._gb_ayrili(p_ilan bigint) returns integer language sql stable set search_path to 'ko98' as $$
  select coalesce(sum(gb), 0)::int from gb_alim where ilan_id = p_ilan and (durum in ('bildirildi', 'itiraz') or (durum = 'ayrildi' and son > now()));
$$;
-- GB'yi karaktere ekler (altın sınırı 21 milyar; taşan kısım hesabın depo altınına)
create or replace function ko98._gb_ver(p_char bigint, p_gb integer, p_konu text, p_metin text) returns void
language plpgsql set search_path to 'ko98' as $$
declare c characters; noah bigint := p_gb::bigint * 100000000; sigar bigint;
begin
  select * into c from characters where id = p_char for update;
  sigar := greatest(0, least(noah, 21000000000 - coalesce(c.gold, 0)));
  update characters set gold = coalesce(gold, 0) + sigar where id = c.id;
  if noah > sigar then
    insert into depo_noah (owner, gold) values (c.owner, noah - sigar) on conflict (owner) do update set gold = depo_noah.gold + excluded.gold;
  end if;
  insert into mail (to_char, to_owner, from_name, konu, metin) values (c.id, c.owner, 'GB Pazarı', p_konu,
    p_metin || case when noah > sigar then format(' (%s Noah karakterine sığmadığı için depona eklendi.)', to_char(noah - sigar, 'FM999G999G999G999')) else '' end);
end $$;
-- İlan kapanmışsa / bittiyse geri dönen GB satıcıya
create or replace function ko98._gb_iade(p_ilan bigint, p_gb integer) returns void language plpgsql set search_path to 'ko98' as $$
declare i gb_ilan;
begin
  select * into i from gb_ilan where id = p_ilan;
  update gb_ilan set kalan = kalan - p_gb, updated_at = now() where id = i.id;
  perform _gb_ver(i.char_id, p_gb, 'GB ilanı', format('#%s numaralı ilanından %s GB geri döndü.', i.id, p_gb));
end $$;

create or replace function ko98.gb_karakterlerim() returns jsonb language sql stable security definer set search_path to 'ko98' as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'ad', c.name, 'ulus', c.nation, 'gold', coalesce(c.gold, 0)) order by c.level desc), '[]'::jsonb)
  from characters c where c.owner = auth.uid() and c.silindi is null and c.server_id is not null;
$$;

create or replace function ko98.gb_ilan_ac(p_char bigint, p_gb integer, p_fiyat numeric, p_min integer, p_iban text, p_iban_ad text, p_not text default '') returns jsonb
language plpgsql security definer set search_path to 'ko98' as $$
declare c characters; ib text := upper(regexp_replace(coalesce(p_iban, ''), '\s', '', 'g')); yeni bigint;
begin
  select * into c from characters where id = p_char and owner = auth.uid() and silindi is null for update;
  if c.id is null then return jsonb_build_object('ok', false, 'reason', 'Karakter bulunamadı.'); end if;
  if ib !~ '^TR[0-9]{24}$' then return jsonb_build_object('ok', false, 'reason', 'IBAN geçersiz (TR ile başlayan 26 karakter olmalı).'); end if;
  if char_length(trim(coalesce(p_iban_ad, ''))) not between 3 and 60 then return jsonb_build_object('ok', false, 'reason', 'IBAN sahibinin adını yaz.'); end if;
  if p_gb is null or p_gb < 1 or p_gb > 2000 then return jsonb_build_object('ok', false, 'reason', 'GB miktarı geçersiz.'); end if;
  if p_fiyat is null or p_fiyat < 0.01 or p_fiyat > 100000 then return jsonb_build_object('ok', false, 'reason', 'Fiyat geçersiz.'); end if;
  if p_min is null or p_min < 1 or p_min > p_gb then return jsonb_build_object('ok', false, 'reason', 'En az alım 1 ile ilandaki GB arasında olmalı.'); end if;
  if coalesce(c.gold, 0) < p_gb::bigint * 100000000 then return jsonb_build_object('ok', false, 'reason', format('Karakterinde yeterli Noah yok (%s GB var).', floor(coalesce(c.gold, 0) / 100000000))); end if;
  if (select count(*) from gb_ilan where owner = auth.uid() and durum = 'acik') >= 5 then return jsonb_build_object('ok', false, 'reason', 'En fazla 5 açık ilanın olabilir.'); end if;
  update characters set gold = gold - p_gb::bigint * 100000000 where id = c.id;
  insert into gb_ilan (owner, char_id, gb, kalan, fiyat, min_gb, iban, iban_ad, notu)
    values (auth.uid(), c.id, p_gb, p_gb, round(p_fiyat, 2), p_min, ib, trim(p_iban_ad), left(trim(coalesce(p_not, '')), 200)) returning id into yeni;
  return jsonb_build_object('ok', true, 'id', yeni, 'gold', (select gold from characters where id = c.id));
end $$;

-- herkese açık liste: IBAN yok; yalnız ayırtılabilir miktarı olan açık ilanlar
create or replace function ko98.gb_ilanlar() returns jsonb language sql stable security definer set search_path to 'ko98' as $$
  select coalesce(jsonb_agg(x order by (x->>'fiyat')::numeric, (x->>'id')::bigint), '[]'::jsonb) from (
    select jsonb_build_object('id', i.id, 'ad', c.name, 'ulus', c.nation, 'gb', i.gb, 'kalan', i.kalan - _gb_ayrili(i.id), 'fiyat', i.fiyat, 'min', i.min_gb,
      'not', i.notu, 'zaman', i.created_at, 'benim', i.owner = auth.uid()) x
    from gb_ilan i join characters c on c.id = i.char_id where i.durum = 'acik') q where (x->>'kalan')::int > 0;
$$;

create or replace function ko98.gb_ayir(p_ilan bigint, p_char bigint, p_gb integer) returns jsonb
language plpgsql security definer set search_path to 'ko98' as $$
declare i gb_ilan; c characters; uygun int; a gb_alim;
begin
  select * into i from gb_ilan where id = p_ilan and durum = 'acik' for update;
  if i.id is null then return jsonb_build_object('ok', false, 'reason', 'İlan bulunamadı ya da kapandı.'); end if;
  if i.owner = auth.uid() then return jsonb_build_object('ok', false, 'reason', 'Kendi ilanından alamazsın.'); end if;
  select * into c from characters where id = p_char and owner = auth.uid() and silindi is null;
  if c.id is null then return jsonb_build_object('ok', false, 'reason', 'GB''nin gönderileceği karakteri seç.'); end if;
  if (select count(*) from gb_alim where owner = auth.uid() and (durum = 'bildirildi' or (durum = 'ayrildi' and son > now()))) >= 2 then
    return jsonb_build_object('ok', false, 'reason', 'Aynı anda en fazla 2 bekleyen alımın olabilir.'); end if;
  uygun := i.kalan - _gb_ayrili(i.id);
  if p_gb is null or p_gb < 1 or p_gb > uygun or (p_gb < i.min_gb and p_gb <> uygun) then
    return jsonb_build_object('ok', false, 'reason', format('En az %s, en çok %s GB alabilirsin.', least(i.min_gb, uygun), uygun)); end if;
  insert into gb_alim (ilan_id, owner, char_id, gb, tutar, kod, son)
    values (i.id, auth.uid(), c.id, p_gb, round(p_gb * i.fiyat, 2), 'GB-' || lpad((floor(random() * 100000))::int::text, 5, '0'), now() + interval '30 minutes') returning * into a;
  return jsonb_build_object('ok', true, 'alim', a.id);
end $$;

-- alıcı: kendi alımlarının ayrıntısı (IBAN yalnız burada, yalnız alıcıya ve alım sürerken)
create or replace function ko98.gb_alimlarim() returns jsonb language sql stable security definer set search_path to 'ko98' as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', a.id, 'ilan', a.ilan_id, 'satici', c.name, 'gb', a.gb, 'tutar', a.tutar, 'kod', a.kod,
    'durum', case when a.durum = 'ayrildi' and a.son <= now() then 'sure' else a.durum end, 'son', a.son, 'zaman', a.created_at, 'karakter', k.name,
    'iban', case when a.durum in ('ayrildi', 'bildirildi', 'itiraz') and (a.durum <> 'ayrildi' or a.son > now()) then i.iban end,
    'iban_ad', case when a.durum in ('ayrildi', 'bildirildi', 'itiraz') and (a.durum <> 'ayrildi' or a.son > now()) then i.iban_ad end) order by a.created_at desc), '[]'::jsonb)
  from gb_alim a join gb_ilan i on i.id = a.ilan_id join characters c on c.id = i.char_id join characters k on k.id = a.char_id
  where a.owner = auth.uid() and a.created_at > now() - interval '30 days';
$$;

create or replace function ko98.gb_odedim(p_alim bigint) returns jsonb language plpgsql security definer set search_path to 'ko98' as $$
declare a gb_alim; i gb_ilan;
begin
  select * into a from gb_alim where id = p_alim and owner = auth.uid() for update;
  if a.id is null or a.durum <> 'ayrildi' then return jsonb_build_object('ok', false, 'reason', 'Bu alım bildirilemez.'); end if;
  if a.son <= now() then return jsonb_build_object('ok', false, 'reason', 'Ayırtma süresi doldu, yeniden ayırt.'); end if;
  update gb_alim set durum = 'bildirildi', updated_at = now() where id = a.id;
  select * into i from gb_ilan where id = a.ilan_id;
  insert into mail (to_char, to_owner, from_name, konu, metin) select i.char_id, i.owner, 'GB Pazarı', 'GB ödemesi bildirildi',
    format('%s GB için %s TL ödediğini bildiren bir alıcı var (açıklama: %s). Hesabına geldiyse sitede GB Al / Sat > İlanlarım bölümünden onayla.', a.gb, a.tutar, a.kod);
  return jsonb_build_object('ok', true);
end $$;

create or replace function ko98.gb_alim_iptal(p_alim bigint) returns jsonb language plpgsql security definer set search_path to 'ko98' as $$
begin
  update gb_alim set durum = 'iptal', updated_at = now(), notu = 'alıcı iptal etti' where id = p_alim and owner = auth.uid() and durum = 'ayrildi';
  if not found then return jsonb_build_object('ok', false, 'reason', 'Bu alım iptal edilemez.'); end if;
  return jsonb_build_object('ok', true);
end $$;

-- satıcı: ilanları ve bekleyen alımları (alıcının adı, miktar, tutar, kod)
create or replace function ko98.gb_ilanlarim() returns jsonb language sql stable security definer set search_path to 'ko98' as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', i.id, 'gb', i.gb, 'kalan', i.kalan, 'ayrili', _gb_ayrili(i.id), 'fiyat', i.fiyat, 'min', i.min_gb, 'durum', i.durum,
    'karakter', c.name, 'zaman', i.created_at,
    'alimlar', (select coalesce(jsonb_agg(jsonb_build_object('id', a.id, 'alici', k.name, 'gb', a.gb, 'tutar', a.tutar, 'kod', a.kod, 'durum', a.durum, 'son', a.son) order by a.created_at), '[]'::jsonb)
      from gb_alim a join characters k on k.id = a.char_id where a.ilan_id = i.id and (a.durum in ('bildirildi', 'itiraz') or (a.durum = 'ayrildi' and a.son > now()))))
    order by i.created_at desc), '[]'::jsonb)
  from gb_ilan i join characters c on c.id = i.char_id where i.owner = auth.uid() and (i.durum = 'acik' or i.updated_at > now() - interval '7 days');
$$;

-- satıcı onayı (ya da GM kararı): GB alıcıya
create or replace function ko98._gb_tamamla(p_alim bigint, p_not text) returns jsonb language plpgsql set search_path to 'ko98' as $$
declare a gb_alim; i gb_ilan;
begin
  select * into a from gb_alim where id = p_alim for update;
  select * into i from gb_ilan where id = a.ilan_id for update;
  update gb_alim set durum = 'tamam', updated_at = now(), notu = p_not where id = a.id;
  update gb_ilan set kalan = kalan - a.gb, updated_at = now(), durum = case when kalan - a.gb <= 0 then 'bitti' else durum end where id = i.id;
  perform _gb_ver(a.char_id, a.gb, 'GB satın alımın tamamlandı', format('%s GB (%s Noah) karakterine eklendi. Satıcı: %s, kod: %s.', a.gb,
    to_char(a.gb::bigint * 100000000, 'FM999G999G999G999'), (select name from characters where id = i.char_id), a.kod));
  -- kapatılmış ilanda alım bitince ayrılı bir şey kalmadıysa geri kalan satıcıya döner
  if i.durum = 'kapali' then perform _gb_kapanis(i.id); end if;
  return jsonb_build_object('ok', true);
end $$;
create or replace function ko98._gb_kapanis(p_ilan bigint) returns void language plpgsql set search_path to 'ko98' as $$
declare i gb_ilan; ayr int;
begin
  select * into i from gb_ilan where id = p_ilan for update;
  ayr := _gb_ayrili(i.id);
  if i.kalan - ayr > 0 then perform _gb_iade(i.id, i.kalan - ayr); end if;
  if ayr = 0 then update gb_ilan set durum = case when gb_ilan.kalan <= 0 then 'bitti' else 'kapali' end where id = i.id; end if;
end $$;

create or replace function ko98.gb_onay(p_alim bigint) returns jsonb language plpgsql security definer set search_path to 'ko98' as $$
declare a gb_alim; i gb_ilan;
begin
  select * into a from gb_alim where id = p_alim;
  select * into i from gb_ilan where id = a.ilan_id;
  if a.id is null or i.owner <> auth.uid() then return jsonb_build_object('ok', false, 'reason', 'Alım bulunamadı.'); end if;
  if a.durum not in ('ayrildi', 'bildirildi', 'itiraz') then return jsonb_build_object('ok', false, 'reason', 'Bu alım zaten sonuçlanmış.'); end if;
  return _gb_tamamla(a.id, 'satıcı onayladı');
end $$;

create or replace function ko98.gb_odeme_gelmedi(p_alim bigint) returns jsonb language plpgsql security definer set search_path to 'ko98' as $$
declare a gb_alim; i gb_ilan;
begin
  select * into a from gb_alim where id = p_alim for update;
  select * into i from gb_ilan where id = a.ilan_id;
  if a.id is null or i.owner <> auth.uid() then return jsonb_build_object('ok', false, 'reason', 'Alım bulunamadı.'); end if;
  if a.durum = 'ayrildi' then
    update gb_alim set durum = 'iptal', updated_at = now(), notu = 'satıcı: ödeme gelmedi' where id = a.id;
    if i.durum = 'kapali' then perform _gb_kapanis(i.id); end if;
    return jsonb_build_object('ok', true, 'sonuc', 'iptal');
  elsif a.durum = 'bildirildi' then
    update gb_alim set durum = 'itiraz', updated_at = now(), notu = 'satıcı: ödeme gelmedi (alıcı ödedim dedi)' where id = a.id;
    insert into mail (to_char, to_owner, from_name, konu, metin) values (a.char_id, a.owner, 'GB Pazarı', 'GB alımında itiraz',
      format('Satıcı %s GB için ödemenin gelmediğini bildirdi (kod %s). GM inceleyecek; dekontunu hazır tut.', a.gb, a.kod));
    return jsonb_build_object('ok', true, 'sonuc', 'itiraz');
  end if;
  return jsonb_build_object('ok', false, 'reason', 'Bu alım zaten sonuçlanmış.');
end $$;

create or replace function ko98.gb_ilan_kapat(p_ilan bigint) returns jsonb language plpgsql security definer set search_path to 'ko98' as $$
declare i gb_ilan;
begin
  select * into i from gb_ilan where id = p_ilan and owner = auth.uid() and durum = 'acik' for update;
  if i.id is null then return jsonb_build_object('ok', false, 'reason', 'İlan bulunamadı.'); end if;
  update gb_ilan set durum = 'kapali', updated_at = now() where id = i.id;
  perform _gb_kapanis(i.id);
  return jsonb_build_object('ok', true, 'ayrili', _gb_ayrili(i.id));
end $$;

-- GM: itirazlı alımlar ve karar
create or replace function ko98.gb_gm_itirazlar() returns jsonb language plpgsql stable security definer set search_path to 'ko98' as $$
begin
  if not web_gm_mi() then return '[]'::jsonb; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', a.id, 'ilan', i.id, 'satici', s.name, 'alici', k.name, 'gb', a.gb, 'tutar', a.tutar, 'kod', a.kod,
    'iban_ad', i.iban_ad, 'zaman', a.updated_at) order by a.updated_at), '[]'::jsonb)
    from gb_alim a join gb_ilan i on i.id = a.ilan_id join characters s on s.id = i.char_id join characters k on k.id = a.char_id where a.durum = 'itiraz');
end $$;
create or replace function ko98.gb_gm_karar(p_alim bigint, p_alici_hakli boolean) returns jsonb language plpgsql security definer set search_path to 'ko98' as $$
declare a gb_alim; i gb_ilan;
begin
  if not web_gm_mi() then return jsonb_build_object('ok', false, 'reason', 'Yetki yok.'); end if;
  select * into a from gb_alim where id = p_alim and durum = 'itiraz' for update;
  if a.id is null then return jsonb_build_object('ok', false, 'reason', 'İtiraz bulunamadı.'); end if;
  if p_alici_hakli then return _gb_tamamla(a.id, 'GM: alıcı haklı'); end if;
  update gb_alim set durum = 'iptal', updated_at = now(), notu = 'GM: ödeme yok' where id = a.id;
  select * into i from gb_ilan where id = a.ilan_id;
  if i.durum = 'kapali' then perform _gb_kapanis(i.id); end if;
  return jsonb_build_object('ok', true);
end $$;

do $$ declare f text; begin
  foreach f in array array['gb_karakterlerim()', 'gb_ilan_ac(bigint, integer, numeric, integer, text, text, text)', 'gb_ayir(bigint, bigint, integer)',
    'gb_alimlarim()', 'gb_odedim(bigint)', 'gb_alim_iptal(bigint)', 'gb_ilanlarim()', 'gb_onay(bigint)', 'gb_odeme_gelmedi(bigint)', 'gb_ilan_kapat(bigint)',
    'gb_gm_itirazlar()', 'gb_gm_karar(bigint, boolean)'] loop
    execute format('revoke all on function ko98.%s from public, anon', f);
    execute format('grant execute on function ko98.%s to authenticated', f);
  end loop;
  execute 'revoke all on function ko98.gb_ilanlar() from public';
  execute 'grant execute on function ko98.gb_ilanlar() to anon, authenticated';
  foreach f in array array['_gb_ayrili(bigint)', '_gb_ver(bigint, integer, text, text)', '_gb_iade(bigint, integer)', '_gb_tamamla(bigint, text)', '_gb_kapanis(bigint)'] loop
    execute format('revoke all on function ko98.%s from public, anon, authenticated', f);
  end loop;
end $$;
notify pgrst, 'reload schema';
select 'GB pazarı hazır: açık ilan ' || count(*) from ko98.gb_ilan where durum = 'acik';
