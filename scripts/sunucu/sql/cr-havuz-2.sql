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
