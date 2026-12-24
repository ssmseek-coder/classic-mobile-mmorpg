-- (k263) Border Defence War (BDW) — harita in_dungeon04. Her gün 14:00, 18:00, 22:00 (İstanbul).
--   Kayıt: savaştan 10 dk önce açılır, savaşın ilk 5 dk'sına kadar sürer. Savaş 20 dk. Takım 8'e 8 (Karus / El Morad);
--   eksik yerleri oyun sunucusunun botları doldurur. Puan: düşman takımdan her ölüm +1 (oyuncu ya da bot).
--   Ödül (posta ile): kazanan 1.000 ulus puanı + EXP Scroll + Blue Treasure Chest, kaybeden EXP Scroll + Red Treasure Chest
--   (beraberlikte herkes kaybeden ödülünü alır). EXP Scroll: çift tıkla → 1 saat EXP +%50.
--   Yalnız yeni tablo / fonksiyon; in_dungeon04 zones satırına doğuş noktaları yazılır. Tekrar çalıştırmak zararsız.
set search_path to ko98;

-- ───── harita: savaş bölgesi + doğuş noktaları (GM bdw-nokta.sql ile değiştirebilir)
create or replace function ko98._savas_bolgesi(p_zone text) returns boolean language sql immutable set search_path to 'ko98', 'extensions', 'pg_temp'
as $$ select p_zone in ('freezone_a', 'freezone_b', 'freezone_c', 'in_dungeon04') $$;
update ko98.zones set karus_x = coalesce(karus_x, 64), karus_z = coalesce(karus_z, 128), elmo_x = coalesce(elmo_x, 192), elmo_z = coalesce(elmo_z, 128),
  start_x = coalesce(start_x, 128), start_z = coalesce(start_z, 128), available = true where id = 'in_dungeon04';

-- bot kayıt tablosu BDW haritasına izin versin (botlar takımları tamamlar)
do $$ begin
  if to_regclass('ko98.bot_registry') is not null then
    alter table ko98.bot_registry drop constraint if exists bot_registry_zone_check;
    alter table ko98.bot_registry add constraint bot_registry_zone_check check (zone in ('moradon', 'freezone_b', 'freezone_c', 'elmo2004', 'karus2004', 'eslantzone', 'in_dungeon04'));
  end if;
end $$;

-- ───── EXP Scroll (800281000, KO simgesi 9_1002_20_0): yoksa eklenir
insert into ko98.items
select (jsonb_populate_record(null::ko98.items, to_jsonb(i) || jsonb_build_object(
  'num', 800281000, 'name', 'EXP Scroll', 'kind', 255, 'countable', 1, 'buy_price', 2500, 'sell_price', 0, 'icon', -1, 'icon_key', '9_1002_20_0',
  'approx_icon', false, 'custom', true, 'org_num', 800281000, 'kaynak_num', null, 'aciklama', 'Çift tıkla: 1 saat boyunca EXP +%50.'))).*
from ko98.items i where i.num = 379106000
on conflict do nothing;

create or replace function ko98._exp_scroll_ek(p_buffs jsonb) returns numeric language sql stable set search_path to 'ko98' as $$
  select case when coalesce((p_buffs -> 'exp_scroll' ->> 'until')::numeric, 0) > extract(epoch from now()) then coalesce((p_buffs -> 'exp_scroll' ->> 'exp_yuzde')::numeric, 0) else 0 end
$$;
do $$
declare f record; d text; y text;
begin
  for f in select p.oid, p.proname from pg_proc p where p.pronamespace = 'ko98'::regnamespace and p.proname in ('_mob_hit', 'sv_mob_hit') loop
    d := pg_get_functiondef(f.oid);
    if position('_exp_scroll_ek' in d) > 0 then continue; end if;
    y := replace(d, '(100 + _logos_ek(c.buffs, ''exp_yuzde'')) / 100.0', '(100 + _logos_ek(c.buffs, ''exp_yuzde'') + _exp_scroll_ek(c.buffs)) / 100.0');
    if y = d then raise warning '%: EXP satırı bulunamadı (EXP Scroll bu fonksiyonda etkisiz)', f.proname; continue; end if;
    execute y; raise notice '%: EXP Scroll etkin', f.proname;
  end loop;
end $$;

create or replace function ko98.exp_scroll_kullan(p_char bigint, p_slot int) returns jsonb language plpgsql security definer set search_path to 'ko98' as $$
declare c characters; v inventory; bit numeric := extract(epoch from now()) + 3600;
begin
  c := _own(p_char);
  select * into v from inventory where char_id = c.id and slot = p_slot for update;
  if v.char_id is null or v.item_num <> 800281000 then return jsonb_build_object('ok', false, 'reason', 'EXP Scroll bulunamadı.'); end if;
  update characters set buffs = jsonb_set(coalesce(buffs, '{}'::jsonb), array['exp_scroll'], jsonb_build_object('ad', 'EXP Scroll (EXP +50%)', 'exp_yuzde', 50, 'until', bit)) where id = c.id;
  if v.count > 1 then update inventory set count = count - 1 where char_id = c.id and slot = p_slot; else delete from inventory where char_id = c.id and slot = p_slot; end if;
  return jsonb_build_object('ok', true, 'until', bit);
end $$;
revoke all on function ko98.exp_scroll_kullan(bigint, int) from public, anon;
grant execute on function ko98.exp_scroll_kullan(bigint, int) to authenticated;

-- ───── maç ve katılımcılar
create table if not exists ko98.bdw_mac (
  id bigserial primary key, baslangic timestamptz not null unique, bitis timestamptz not null,
  puan_k int not null default 0, puan_e int not null default 0, kazanan smallint, bitti boolean not null default false);
create table if not exists ko98.bdw_oyuncu (
  mac_id bigint not null references ko98.bdw_mac(id) on delete cascade, char_id bigint not null, ulus smallint not null,
  girdi boolean not null default false, kayit_at timestamptz not null default now(), primary key (mac_id, char_id));
alter table ko98.bdw_mac enable row level security;
alter table ko98.bdw_oyuncu enable row level security;

-- bugünün / yarının savaş saatleri (İstanbul)
create or replace function ko98._bdw_saatler() returns setof timestamptz language sql stable set search_path to 'ko98' as $$
  select ((d::date + h) at time zone 'Europe/Istanbul') from generate_series((now() at time zone 'Europe/Istanbul')::date - 1, (now() at time zone 'Europe/Istanbul')::date + 1, interval '1 day') d,
    unnest(array[interval '14 hours', interval '18 hours', interval '22 hours']) h order by 1
$$;

-- biten maçları kapatır (ödüller posta ile), şu anki maçı (kayıt / savaş penceresi) döndürür
create or replace function ko98._bdw_mac() returns ko98.bdw_mac language plpgsql security definer set search_path to 'ko98' as $$
declare m bdw_mac; s timestamptz; o record; kaz smallint; mz zones;
begin
  for m in select * from bdw_mac where not bitti and bitis <= now() for update skip locked loop
    kaz := case when m.puan_k > m.puan_e then 1 when m.puan_e > m.puan_k then 2 else 0 end;
    update bdw_mac set bitti = true, kazanan = kaz where id = m.id;
    for o in select * from bdw_oyuncu where mac_id = m.id and girdi loop
      if kaz <> 0 and o.ulus = kaz then
        update characters set ulus_puani = least(2100000000, coalesce(ulus_puani, 0) + 1000),
          ulus_puani_ay = least(2100000000, case when ulus_puani_donem = to_char(now() at time zone 'Europe/Istanbul', 'YYYYMM')::int then coalesce(ulus_puani_ay, 0) else 0 end + 1000),
          ulus_puani_donem = to_char(now() at time zone 'Europe/Istanbul', 'YYYYMM')::int where id = o.char_id;
        insert into mail (to_char, from_name, konu, metin, esya_num, esya_adet) values
          (o.char_id, 'Border Defence War', 'BDW zafer ödülü', 'Takımın kazandı! +1.000 ulus puanı hesabına eklendi.', 800281000, 1),
          (o.char_id, 'Border Defence War', 'BDW zafer ödülü', 'Blue Treasure Chest', 379156000, 1);
      else
        insert into mail (to_char, from_name, konu, metin, esya_num, esya_adet) values
          (o.char_id, 'Border Defence War', 'BDW katılım ödülü', 'Savaşa katıldığın için teşekkürler.', 800281000, 1),
          (o.char_id, 'Border Defence War', 'BDW katılım ödülü', 'Red Treasure Chest', 379154000, 1);
      end if;
    end loop;
    begin
      insert into announcements (char_id, name, text) values (null, 'BDW', format('[BDW] Border Defence War bitti: Karus %s - %s El Morad. %s', m.puan_k, m.puan_e,
        case kaz when 1 then 'Karus kazandı!' when 2 then 'El Morad kazandı!' else 'Berabere.' end));
    exception when others then null; end;
    -- içeride kalanlar Moradon'a
    select * into mz from zones where id = 'moradon';
    update characters set zone = 'moradon', x = coalesce(mz.start_x, 340) + (random() - 0.5) * 6, z = coalesce(mz.start_z, 360) + (random() - 0.5) * 6, dead = false, hp = greatest(hp, 1)
    where zone = 'in_dungeon04';
  end loop;
  select max(t) into s from _bdw_saatler() t where now() between t - interval '10 minutes' and t + interval '20 minutes';
  if s is null then return null; end if;
  insert into bdw_mac (baslangic, bitis) values (s, s + interval '20 minutes') on conflict (baslangic) do nothing returning * into m;
  if m.id is not null then begin
    insert into announcements (char_id, name, text) values (null, 'BDW', format('[BDW] Border Defence War kaydı açıldı! Savaş %s''de başlıyor (8''e 8). Katılmak için ekrandaki BDW penceresinden "Katıl"a bas.',
      to_char(s at time zone 'Europe/Istanbul', 'HH24:MI')));
  exception when others then null; end; end if;
  select * into m from bdw_mac where baslangic = s;
  if m.bitti then return null; end if;
  return m;
end $$;

-- ölüm: düşman takıma +1 (oyuncu da bot da)
create or replace function ko98._bdw_olum(p_ulus int) returns void language plpgsql security definer set search_path to 'ko98' as $$
begin
  update bdw_mac set puan_k = puan_k + case when p_ulus = 2 then 1 else 0 end, puan_e = puan_e + case when p_ulus = 1 then 1 else 0 end
  where not bitti and now() between baslangic and bitis;
end $$;
create or replace function ko98._bdw_char_olum_trg() returns trigger language plpgsql security definer set search_path to 'ko98' as $$
begin
  if new.dead and not coalesce(old.dead, false) and new.zone = 'in_dungeon04' then perform _bdw_olum(new.nation); end if;
  return new;
end $$;
drop trigger if exists trg_bdw_char_olum on ko98.characters;
create trigger trg_bdw_char_olum after update of dead on ko98.characters for each row when (new.dead and new.zone = 'in_dungeon04') execute function ko98._bdw_char_olum_trg();
do $$ begin
  if to_regclass('ko98.bot_registry') is not null then
    execute $f$create or replace function ko98._bdw_bot_olum_trg() returns trigger language plpgsql security definer set search_path to 'ko98' as $b$
      begin if new.hp <= 0 and coalesce(old.hp, 1) > 0 and new.zone = 'in_dungeon04' then perform _bdw_olum(new.nation); end if; return new; end $b$ $f$;
    execute 'drop trigger if exists trg_bdw_bot_olum on ko98.bot_registry';
    execute 'create trigger trg_bdw_bot_olum after update of hp on ko98.bot_registry for each row when (new.zone = ''in_dungeon04'') execute function ko98._bdw_bot_olum_trg()';
  end if;
end $$;

-- ───── oyuncu fonksiyonları
create or replace function ko98.bdw_durum(p_char bigint) returns jsonb language plpgsql security definer set search_path to 'ko98' as $$
declare c characters; m bdw_mac; o bdw_oyuncu; son bdw_mac; sonraki timestamptz;
begin
  c := _own(p_char);
  m := _bdw_mac();
  select min(t) into sonraki from _bdw_saatler() t where t - interval '10 minutes' > now();
  select * into son from bdw_mac where bitti and bitis > now() - interval '10 minutes' order by bitis desc limit 1;
  if m.id is null then
    return jsonb_build_object('durum', 'yok', 'sonraki', sonraki, 'icerde', c.zone = 'in_dungeon04',
      'son', case when son.id is null then null else jsonb_build_object('k', son.puan_k, 'e', son.puan_e, 'kazanan', son.kazanan,
        'ben', (select ulus from bdw_oyuncu where mac_id = son.id and char_id = c.id and girdi)) end);
  end if;
  select * into o from bdw_oyuncu where mac_id = m.id and char_id = c.id;
  return jsonb_build_object('durum', case when now() < m.baslangic then 'kayit' else 'savas' end, 'baslangic', m.baslangic, 'bitis', m.bitis,
    'kayit_bitis', m.baslangic + interval '5 minutes', 'kayitli', o.char_id is not null, 'girdi', coalesce(o.girdi, false), 'icerde', c.zone = 'in_dungeon04',
    'k', (select count(*) from bdw_oyuncu where mac_id = m.id and ulus = 1), 'e', (select count(*) from bdw_oyuncu where mac_id = m.id and ulus = 2),
    'puan_k', m.puan_k, 'puan_e', m.puan_e, 'ulus', c.nation, 'seviye_ok', c.level >= 30);
end $$;

create or replace function ko98.bdw_katil(p_char bigint) returns jsonb language plpgsql security definer set search_path to 'ko98' as $$
declare c characters; m bdw_mac;
begin
  c := _own(p_char);
  m := _bdw_mac();
  if m.id is null or now() > m.baslangic + interval '5 minutes' then return jsonb_build_object('ok', false, 'mesaj', 'Şu an BDW kaydı açık değil.'); end if;
  if c.level < 30 then return jsonb_build_object('ok', false, 'mesaj', 'BDW için en az 30. seviye olmalısın.'); end if;
  if exists (select 1 from bdw_oyuncu where mac_id = m.id and char_id = c.id) then return jsonb_build_object('ok', true, 'zaten', true); end if;
  perform 1 from bdw_mac where id = m.id for update;
  if (select count(*) from bdw_oyuncu where mac_id = m.id and ulus = c.nation) >= 8 then return jsonb_build_object('ok', false, 'mesaj', 'Ulusunun takımı dolu (8/8).'); end if;
  insert into bdw_oyuncu (mac_id, char_id, ulus) values (m.id, c.id, c.nation);
  return jsonb_build_object('ok', true);
end $$;

create or replace function ko98.bdw_gir(p_char bigint) returns jsonb language plpgsql security definer set search_path to 'ko98' as $$
declare c characters; m bdw_mac; z zones;
begin
  c := _own(p_char);
  m := _bdw_mac();
  if m.id is null or now() < m.baslangic then return jsonb_build_object('ok', false, 'mesaj', 'Savaş henüz başlamadı.'); end if;
  if not exists (select 1 from bdw_oyuncu where mac_id = m.id and char_id = c.id) then return jsonb_build_object('ok', false, 'mesaj', 'Bu savaşa kayıtlı değilsin.'); end if;
  if c.dead then return jsonb_build_object('ok', false, 'mesaj', 'Ölüyken giremezsin.'); end if;
  select * into z from zones where id = 'in_dungeon04';
  update characters set zone = 'in_dungeon04',
    x = case when c.nation = 1 then z.karus_x else z.elmo_x end + (random() - 0.5) * 6, z = case when c.nation = 1 then z.karus_z else z.elmo_z end + (random() - 0.5) * 6
  where id = c.id;
  update bdw_oyuncu set girdi = true where mac_id = m.id and char_id = c.id;
  return jsonb_build_object('ok', true, 'zone', 'in_dungeon04');
end $$;

create or replace function ko98.bdw_cik(p_char bigint) returns jsonb language plpgsql security definer set search_path to 'ko98' as $$
declare c characters; mz zones;
begin
  c := _own(p_char);
  if c.zone <> 'in_dungeon04' then return jsonb_build_object('ok', true, 'zone', c.zone); end if;
  select * into mz from zones where id = 'moradon';
  update characters set zone = 'moradon', x = coalesce(mz.start_x, 340) + (random() - 0.5) * 6, z = coalesce(mz.start_z, 360) + (random() - 0.5) * 6, dead = false, hp = greatest(hp, 1) where id = c.id;
  return jsonb_build_object('ok', true, 'zone', 'moradon');
end $$;

-- oyun sunucusu (botlar): savaş sürüyor mu, her takımda kaç gerçek oyuncu var, doğuş noktaları
create or replace function ko98.bdw_bot_durum() returns jsonb language plpgsql security definer set search_path to 'ko98' as $$
declare m bdw_mac; z zones;
begin
  m := _bdw_mac(); select * into z from zones where id = 'in_dungeon04';
  return jsonb_build_object('savas', m.id is not null and now() >= m.baslangic, 'mac', m.id,
    'k', coalesce((select count(*) from bdw_oyuncu where mac_id = m.id and ulus = 1 and girdi), 0), 'e', coalesce((select count(*) from bdw_oyuncu where mac_id = m.id and ulus = 2 and girdi), 0),
    'kx', z.karus_x, 'kz', z.karus_z, 'ex', z.elmo_x, 'ez', z.elmo_z);
end $$;

revoke all on function ko98._bdw_mac(), ko98._bdw_olum(int), ko98.bdw_bot_durum() from public, anon, authenticated;
grant execute on function ko98.bdw_bot_durum() to service_role;
revoke all on function ko98.bdw_durum(bigint), ko98.bdw_katil(bigint), ko98.bdw_gir(bigint), ko98.bdw_cik(bigint) from public, anon;
grant execute on function ko98.bdw_durum(bigint), ko98.bdw_katil(bigint), ko98.bdw_gir(bigint), ko98.bdw_cik(bigint) to authenticated;

select 'BDW hazır. Sonraki savaş: ' || to_char((select min(t) from ko98._bdw_saatler() t where t > now()) at time zone 'Europe/Istanbul', 'DD.MM HH24:MI')
  || ', doğuş K(' || (select karus_x || ',' || karus_z || ') E(' || elmo_x || ',' || elmo_z from ko98.zones where id = 'in_dungeon04') || ')';
