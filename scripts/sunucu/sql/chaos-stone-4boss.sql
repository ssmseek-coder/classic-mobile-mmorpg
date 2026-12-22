-- (k235) Chaos Stone kırılınca her seferinde tam 4 farklı boss çıkar; havuza Attila eklenir.
--   Seçim havuzdaki 'sans' değerine göre ağırlıklı ama her zaman 4 tane. Diğer Chaos kullanımları (_chaos_bosslar) aynen kalır.
set search_path to ko98;

insert into chaos_boss_havuz (ad, sid, sans)
select 'Attila', 1400, 25 where not exists (select 1 from chaos_boss_havuz where sid in (1400, 1403, 1404, 1450));

create or replace function ko98._chaos_stone_bosslar(p_zone text, p_x real, p_z real)
returns jsonb language plpgsql security definer set search_path to 'ko98' as $function$
declare b record; s spawners; a real; r real; liste jsonb := '[]'::jsonb;
begin
  for b in select * from chaos_boss_havuz where sans > 0 order by -ln(1 - random()) / sans limit 4 loop
    a := random() * 2 * pi(); r := 6 + sqrt(random()) * 12;
    insert into spawners(zone, sid, x, z, radius, max_count, regen_sec, enabled, egg, source, bitis)   -- öldürülmezse 30 dk sonra yok olur (chaos_temizle)
    values (p_zone, b.sid, p_x + cos(a) * r, p_z + sin(a) * r, 3, 1, 60, true, true, 'chaos', now() + interval '30 minutes') returning * into s;
    perform _sync_spawner(s.id);
    liste := liste || to_jsonb(b.ad);
  end loop;
  return liste;
end $function$;

do $$
declare d text; y text;
begin
  d := pg_get_functiondef('ko98._anit_hit(bigint,integer,real,real,numeric,numeric,boolean)'::regprocedure);
  if position('k234 chaos' in d) = 0 then raise exception 'Önce chaos-stone-bowl.sql çalıştırılmalı'; end if;
  y := replace(d, 'bl jsonb := _chaos_bosslar(t.zone, t.x, t.z);', 'bl jsonb := _chaos_stone_bosslar(t.zone, t.x, t.z);');
  if y <> d then execute y; raise notice '_anit_hit: Chaos Stone artık 4 boss çıkarıyor'; else raise notice '_anit_hit zaten 4 boss'; end if;
end $$;

select 'Havuz: ' || count(*) || ' boss, Attila: ' || count(*) filter (where ad = 'Attila') from ko98.chaos_boss_havuz;
