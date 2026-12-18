-- ASGARD mob doğurucu düzenlemesi (18.12). Çalışma kaynağı: ko98.spawners (+ ko98._sync_spawner -> ko98.mob_instances).
-- ko98.monster_spawns yalnız içe aktarma kaynağıdır (seed_server_spawners, 'server' kayıtları varken hiçbir şey eklemez): DOKUNULMAZ.
-- Bu dosya BEGIN/COMMIT içermez; çağıran betik test kipinde ROLLBACK, uygula kipinde COMMIT eder.
set local search_path to ko98;

-- tekrar çalıştırma koruması: Ronark'ta etkin normal doğurucu kalmadıysa bu düzenleme zaten uygulanmıştır (ikinci kez yarıya indirmesin)
do $$ begin
  if not exists (select 1 from spawners s left join monsters m on m.sid = s.sid where s.zone = 'freezone_b' and s.enabled and s.sid not in (1402, 1311) and coalesce(m.boss,0) <= 0) then
    raise exception 'DURDU: duzenleme zaten uygulanmis gorunuyor (Ronark Land''da etkin normal dogurucu yok)';
  end if;
end $$;
-- 0) önceki durum
create temp table _once on commit drop as
  select id, zone, sid, x, z, max_count, regen_sec, enabled, egg, source from spawners where zone in ('freezone_b','elmo2004','karus2004','moradon');
create temp table _once_inst on commit drop as select zone, count(*) n from mob_instances where zone in ('freezone_b','elmo2004','karus2004','moradon') group by zone;

-- 1) Ronark Land (freezone_b)
create temp table _boss(sid int primary key, sira int) on commit drop;
insert into _boss values (1206,1),(608,2),(607,3),(1207,4),(1106,5),(1205,6),(908,7),(507,8),(508,9);

do $$
declare secilen int[] := '{}'; px real[] := '{}'; pz real[] := '{}'; b record; c record; en_iyi int; en_iyi_d real; d real; i int; k int; tur int;
begin
  -- 1a) Atross (1402) ve Riote (1311): her biri 5 farklı noktada 1'er adet; mevcut doğma süresi korunur
  foreach tur in array array[1402, 1311] loop
    px := '{}'; pz := '{}'; secilen := '{}';
    for k in 1..5 loop
      en_iyi := null; en_iyi_d := -1;
      for c in select id, x, z from spawners where zone = 'freezone_b' and sid = tur and enabled order by id loop
        if c.id = any(secilen) then continue; end if;
        d := 1e9;
        for i in 1..coalesce(array_length(px,1),0) loop d := least(d, sqrt((c.x-px[i])^2 + (c.z-pz[i])^2)); end loop;
        if d > en_iyi_d then en_iyi := c.id; en_iyi_d := d; end if;
      end loop;
      exit when en_iyi is null or (array_length(px,1) is not null and en_iyi_d < 5);
      secilen := secilen || en_iyi;
      select x, z into c from spawners where id = en_iyi; px := px || c.x; pz := pz || c.z;
    end loop;
    if coalesce(array_length(secilen,1),0) < 5 then raise exception 'sid % icin 5 farkli nokta bulunamadi (bulunan %)', tur, coalesce(array_length(secilen,1),0); end if;
    update spawners set max_count = 1, updated_at = now() where id = any(secilen);
    update spawners set enabled = false, updated_at = now() where zone = 'freezone_b' and sid = tur and not (id = any(secilen));
  end loop;

  -- 1b) bosslar: tür başına 1 doğurucu, mevcut orta bölge noktalarından birbirine en uzak olanlar; doğma 7200 sn
  px := '{}'; pz := '{}';
  for b in select sid from _boss order by sira loop
    en_iyi := null; en_iyi_d := -1;
    for c in select id, x, z from spawners where zone = 'freezone_b' and sid = b.sid and enabled order by id loop
      if coalesce(array_length(px,1),0) = 0 then d := -sqrt((c.x-1024)^2 + (c.z-1024)^2);   -- ilk boss: merkeze en yakın nokta
      else d := 1e9; for i in 1..array_length(px,1) loop d := least(d, sqrt((c.x-px[i])^2 + (c.z-pz[i])^2)); end loop; end if;
      if en_iyi is null or d > en_iyi_d then en_iyi := c.id; en_iyi_d := d; end if;
    end loop;
    if en_iyi is null then raise exception 'boss % icin etkin dogurucu yok', b.sid; end if;
    update spawners set max_count = 1, regen_sec = 7200, updated_at = now() where id = en_iyi;
    update spawners set enabled = false, updated_at = now() where zone = 'freezone_b' and sid = b.sid and id <> en_iyi;
    select x, z into c from spawners where id = en_iyi; px := px || c.x; pz := pz || c.z;
  end loop;
end $$;

-- 1c) diğer tüm normal doğurucular (Bowl dahil) kapatılır; yumurta/klan görevi kayıtları korunur
update spawners set enabled = false, updated_at = now()
 where zone = 'freezone_b' and enabled and not egg and coalesce(source,'') <> 'klan_gorev'
   and sid not in (1402, 1311) and sid not in (select sid from _boss);

-- 2) El Morad / Luferson / Moradon: ~%50 (yalnız 'server' kaynaklı, boss olmayan, yumurta olmayan)
create temp table _aday on commit drop as
  select s.id, s.zone, s.sid, s.x, s.z, s.max_count from spawners s left join monsters m on m.sid = s.sid
   where s.zone in ('elmo2004','karus2004','moradon') and s.enabled and s.source = 'server' and not s.egg and coalesce(m.boss,0) <= 0;
-- nokta başına adet yarıya: tek sayılarda aşağı/yukarı yuvarlama sırayla (toplam tam ~%50; 5 -> 3,2,3,2…)
update spawners s set max_count = greatest(1, floor((a.max_count + (a.rn % 2)) / 2.0))::smallint, updated_at = now()
  from (select id, max_count, row_number() over (partition by zone order by id) rn from _aday where max_count >= 2) a where s.id = a.id;
update spawners s set enabled = false, updated_at = now()
  from (select id, row_number() over (partition by zone, sid order by x, z, id) rn from _aday where max_count = 1) r
 where s.id = r.id and r.rn % 2 = 0;

-- 3) değişen doğurucuları canlılarla eşitle (kapalı -> canlıları silinir; adet -> fazlası silinir; boss grubu tek)
do $$ declare r record; n int := 0; begin
  for r in select s.id from spawners s join _once o on o.id = s.id
            where (s.enabled, s.max_count, s.regen_sec) is distinct from (o.enabled, o.max_count, o.regen_sec) loop
    perform _sync_spawner(r.id); n := n + 1;
  end loop;
  raise notice 'esitlenen dogurucu: %', n;
end $$;

-- 4) rapor
select o.zone harita,
       count(*) filter (where o.enabled) nokta_once, count(*) filter (where s.enabled) nokta_sonra,
       sum(o.max_count) filter (where o.enabled) kapasite_once, sum(s.max_count) filter (where s.enabled) kapasite_sonra,
       (select n from _once_inst i where i.zone = o.zone) canli_once, (select count(*) from mob_instances m where m.zone = o.zone) canli_sonra
  from _once o join spawners s on s.id = o.id group by o.zone order by o.zone;

-- 5) Ronark doğrulama (beklenen: normal 0; Atross 5; Riote 5; her boss 1, regen 7200, canlı kayıt 1)
select 'normal etkin dogurucu' kontrol, count(*)::text sonuc from spawners s left join monsters m on m.sid=s.sid
  where s.zone='freezone_b' and s.enabled and s.sid not in (1402,1311) and coalesce(m.boss,0)<=0
union all select 'Atross nokta/adet/farkli konum/regen', count(*)||' / '||sum(max_count)||' / '||count(distinct (x::int,z::int))||' / '||string_agg(distinct regen_sec::text,',') from spawners where zone='freezone_b' and sid=1402 and enabled
union all select 'Riote nokta/adet/farkli konum/regen', count(*)||' / '||sum(max_count)||' / '||count(distinct (x::int,z::int))||' / '||string_agg(distinct regen_sec::text,',') from spawners where zone='freezone_b' and sid=1311 and enabled;
select m.name boss, b.sid, count(s.id) filter (where s.enabled) etkin_dogurucu, max(s.regen_sec) filter (where s.enabled) regen,
       max(s.x::int||','||s.z::int) filter (where s.enabled) konum,
       (select count(*) from mob_instances i where i.zone='freezone_b' and i.sid=b.sid) canli_kayit,
       (select count(*) from mob_instances i where i.zone='freezone_b' and i.sid=b.sid and (i.dead_until is null or i.dead_until < '2999-01-01')) aktif
  from _boss b join monsters m on m.sid=b.sid left join spawners s on s.zone='freezone_b' and s.sid=b.sid group by m.name, b.sid, b.sira order by b.sira;
-- ölüm sonrası doğma süresi kaynağı: _mob_hit / sv_mob_hit -> dead_until = now() + spawners.regen_sec
select 'olum formulu regen_sec kullaniyor' kontrol, (pg_get_functiondef('ko98._mob_hit'::regproc) like '%make_interval(secs => s.regen_sec)%')::text sonuc;
