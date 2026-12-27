-- (k330) Moradon [Başlangıç İtemleri] NPC'si (npc_id 900060, 311, 347): karakter başına bir kez sınıfına göre başlangıç eşyaları.
--   Savaşçı : +7 Chitin Armor seti, Raptor (+7)
--   Rogue   : +7 Rogue Chitin Armor seti, 2 × Shard (+7), Iron Bow (+7)
--   Büyücü  : +7 Mage Linen seti, Elixir Staff (+7)
--   Rahip   : +7 Priest Chitin Armor seti, Priest Impact (+7), Plate Shield (+7)
--   Hepsine +0 unique takılar: 2 küpe (sınıfın Earring'i), kolye, 2 yüzük (Ring of Courage / Life / Magic), kemer.
-- İstemci: js/npc-pencere.js (900060 → "Give me my starter items." → baslangic_esya_al). Tekrar çalıştırmak zararsız.
set search_path to ko98;

create table if not exists baslangic_alim (char_id bigint primary key references characters(id) on delete cascade, alindi_at timestamptz not null default now());
alter table baslangic_alim enable row level security;

-- NPC: Moradon 311, 347 (Isaac[event] ve Proconsul'un yanı), Adien[Beginner helper] görünümü
delete from npc_placements where npc_id = 900060;
insert into npc_placements (zone, npc_id, model, name, x, z, dir, size) values ('moradon', 900060, 'npc_2040', 'Başlangıç İtemleri', 311, 347, 0, 100);

create or replace function ko98._baslangic_liste(p_sinif int) returns int[] language sql immutable set search_path to 'ko98' as $$
  select case p_sinif
    when 1 then array[205001007,205002007,205003007,205004007,205005007, 156210007,
                      310310005,310310005, 320610119, 330110255,330110255, 340510110]
    when 2 then array[245001007,245002007,245003007,245004007,245005007, 111210007,111210007,168410007,
                      310310006,310310006, 320510120, 330110255,330150257, 340610111]
    when 3 then array[262001007,262002007,262003007,262004007,262005007, 181110007,
                      310310004,310310004, 320310121, 330150256,330150256, 340510112]
    when 4 then array[285001007,285002007,285003007,285004007,285005007, 191110007,171510007,
                      310310007,310310007, 320510123, 330150257,330150257, 340110101]
  end;
$$;

create or replace function ko98.baslangic_esya_al(p_char bigint) returns jsonb language plpgsql security definer set search_path to 'ko98' as $$
declare c characters; s int; L int[]; bos int; x int; n int := 0;
begin
  c := _own(p_char);
  if not _npc_yakin(c, 900060) then return jsonb_build_object('ok', false, 'reason', 'You are too far away from the NPC.'); end if;
  perform 1 from characters where id = c.id for update;
  if exists (select 1 from baslangic_alim where char_id = c.id) then
    return jsonb_build_object('ok', false, 'reason', 'You have already received your starter items. Each character can receive them only once.');
  end if;
  s := case when c.class between 1 and 4 then c.class when c.class between 5 and 12 then (c.class - 5) / 2 + 1 else null end;
  L := _baslangic_liste(s);
  if L is null then return jsonb_build_object('ok', false, 'reason', 'There are no starter items for your class.'); end if;
  L := array(select u from unnest(L) u where exists (select 1 from items i where i.num = u));
  select count(*) into bos from generate_series(14, 41) g where not exists (select 1 from inventory v where v.char_id = c.id and v.slot = g);
  if bos < cardinality(L) then
    return jsonb_build_object('ok', false, 'reason', format('You need %s empty slots in your inventory (you have %s).', cardinality(L), bos));
  end if;
  foreach x in array L loop
    if _esya_ekle(c.id, x, 1) is not null then n := n + 1; end if;
  end loop;
  insert into baslangic_alim (char_id) values (c.id);
  return jsonb_build_object('ok', true, 'adet', n);
end $$;
revoke all on function ko98._baslangic_liste(int) from public, anon, authenticated;
revoke all on function ko98.baslangic_esya_al(bigint) from public, anon;
grant execute on function ko98.baslangic_esya_al(bigint) to authenticated;
notify pgrst, 'reload schema';

select 'NPC' ne, count(*)::text from npc_placements where npc_id = 900060
union all select 'liste (savaşçı/rogue/büyücü/rahip) items''ta bulunan',
  (select count(*) from unnest(_baslangic_liste(1)) u where exists (select 1 from items where num = u))::text || '/' ||
  (select count(*) from unnest(_baslangic_liste(2)) u where exists (select 1 from items where num = u))::text || '/' ||
  (select count(*) from unnest(_baslangic_liste(3)) u where exists (select 1 from items where num = u))::text || '/' ||
  (select count(*) from unnest(_baslangic_liste(4)) u where exists (select 1 from items where num = u))::text;
