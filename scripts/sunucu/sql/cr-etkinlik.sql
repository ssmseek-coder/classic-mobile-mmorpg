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
