-- (k300) Son komutların canlıda uygulanıp uygulanmadığını gösterir (yalnız okur, hiçbir şey değiştirmez)
set search_path to ko98;
select 'Job Change eşya: ' || (select count(*) from items where num = 810097000)
  || ' | mağaza: ' || (select count(*) from pus_esya where item_num = 810097000 and fiyat = 999)
  || ' | sinif_degistir: ' || (select count(*) from pg_proc where pronamespace = 'ko98'::regnamespace and proname = 'sinif_degistir');
select 'Parti NP: ' || coalesce((select string_agg(proname || case when position('_parti_np' in pg_get_functiondef(oid)) > 0 then ' tamam' else ' EKSİK' end, ', ' order by proname)
  from pg_proc where pronamespace = 'ko98'::regnamespace and proname in ('_pvp_oldurme', 'bot_pvp_attack', 'bot_pvp_skill')), 'yok')
  || ' | bot_parti_np: ' || (select count(*) from pg_proc where pronamespace = 'ko98'::regnamespace and proname = 'bot_parti_np');
select 'BDW 30 puan: ' || case when position('>= 30' in pg_get_functiondef('ko98._bdw_olum(int)'::regprocedure)) > 0 then 'tamam' else 'EKSİK' end;
select 'BDW bot vuruşu: ' || string_agg(proname || case when position('in_dungeon04' in pg_get_functiondef(oid)) > 0 then ' tamam' else ' EKSİK' end, ', ')
  from pg_proc where pronamespace = 'ko98'::regnamespace and proname in ('bot_pvp_skill', 'bot_pvp_attack');
select 'Royal 1 klan: ' || count(*) filter (where royal = 1) || ' / ' || count(*) || ' | tetik: ' || (select count(*) from pg_trigger where tgname = 'trg_klan_royal1') from klanlar;
select 'Görev ışınlanma / CR: ' || (select count(*) from pg_proc where pronamespace = 'ko98'::regnamespace and proname = 'gorev_isinla')
  || ' | mob %50: ' || case when to_regclass('ko98.monsters_yedek_k284') is not null then 'tamam' else 'EKSİK' end;
