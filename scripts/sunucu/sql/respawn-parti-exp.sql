-- (k212) 1) Tüm mob yuvalarının yeniden doğma süresi %50 kısalır (en az 8 sn). Bir kez uygulanır: tekrar çalıştırılırsa yine yarıya inmez.
--        2) Parti tecrübesi: mesafe sınırı 50 m → 100 m, oyuncunun "çevrimiçi" sayılma süresi 2 dk → 10 dk
--           (yerinde duran / buff atan oyuncunun konumu veritabanına yazılmadığı için tecrübe dışında kalıyordu).
set search_path to ko98;

create table if not exists ko98.bakim_isaret (anahtar text primary key, tarih timestamptz not null default now());

do $$
declare n int;
begin
  if exists (select 1 from ko98.bakim_isaret where anahtar = 'respawn_yari_k212') then
    raise notice 'respawn zaten yarıya indirilmiş, atlandı';
  else
    update ko98.spawners set regen_sec = greatest(8, round(regen_sec * 0.5)) where regen_sec > 8;
    get diagnostics n = row_count;
    insert into ko98.bakim_isaret (anahtar) values ('respawn_yari_k212');
    update ko98.mob_instances set dead_until = least(dead_until, now() + interval '20 seconds') where dead_until > now() + interval '20 seconds';
    raise notice 'respawn yarıya indi: % yuva', n;
  end if;
end $$;

-- parti fonksiyonları: mevcut tanım okunur, yalnız sınırlar değiştirilir (başka bir yer elle değişmişse korunur)
do $$
declare f record; d text; y text;
begin
  for f in select p.oid from pg_proc p join pg_namespace s on s.oid = p.pronamespace
           where s.nspname = 'ko98' and p.proname in ('_parti_exp', '_parti_yakin', '_parti_cevrim') loop
    d := pg_get_functiondef(f.oid);
    y := replace(replace(d, ') <= 50', ') <= 100'), ') > 50)', ') > 100)');
    y := replace(y, 'interval ''2 minutes''', 'interval ''10 minutes''');
    if y <> d then execute y; raise notice 'güncellendi: %', f.oid::regprocedure; end if;
  end loop;
end $$;

select 'yuva: ' || count(*) || ', ortalama respawn: ' || round(avg(regen_sec)) || ' sn' from ko98.spawners;
