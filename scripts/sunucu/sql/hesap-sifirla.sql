-- ASGARD — TÜM HESAPLARIN SİLİNMESİ (beta öncesi sıfırlama; kullanıcı onayı 21.12, GM dahil).
--   Silinen: auth.users (tüm hesaplar) + karakterler ve oyuncuya bağlı her şey (envanter, depo, KC, posta, pazar, klan, parti, kral, GB/KC siparişleri, GM yetkileri…).
--   Kalan: eşya / canavar / NPC / harita / doğurucu tabloları, duyurular, botlar, ayarlar.
select 'ÖNCE  hesap: ' || (select count(*) from auth.users) || ' · karakter: ' || (select count(*) from ko98.characters);
do $$
declare t text; kalan text[]; tur int := 0; n bigint;
  liste text[] := array['gb_alim','gb_ilan','kc_siparis','beta_kc_verilen','gms','gm_izin','gms_kayit','gm_hesap','gm_bildirim',
    'account_premium','account_premium_settings','alim_items','ardream_skor','arkadaslar','char_basarim','char_quests','character_heal_ticks','character_hotkeys',
    'depo','depo_noah','destek_talep','dunya_obje_log','esya_iz','esya_transit','game_sessions','geri_alim','gunluk_sira','hesap_ceza','hile_log','inventory',
    'kc_kod_kullanim','kira_kayit','klan_bagis_log','klanlar','kral','kral_aday','kral_nobetci','kral_oy','kral_senator','kral_sucla_oy','ladder_ay_np','logos_kullanim',
    'loot_boxes','mail','merchant_items','merchant_stalls','mg_ceza','mg_esik_kayit','mg_gelir','mg_olay','np_alim','osiris_gunluk','oto_voucher','parti_uye','parti_arayan','parti',
    'pazar_fiyat','pets','pm_mesaj','savas_ganimet_alinan','skill_preset','sovalye_maas','stat_preset','tower_vurus','usta_gorev','takas','characters'];
begin
  if to_regclass('ko98.muhafizlar') is not null then execute 'update ko98.muhafizlar set hedef_char = null where hedef_char is not null'; end if;
  kalan := array(select x from unnest(liste) x where to_regclass('ko98.' || x) is not null);
  while array_length(kalan, 1) > 0 and tur < 8 loop
    tur := tur + 1;
    foreach t in array kalan loop
      begin
        execute format('delete from ko98.%I', t); get diagnostics n = row_count;
        if n > 0 then raise notice '% : % satır', t, n; end if;
        kalan := array_remove(kalan, t);
      exception when foreign_key_violation then null;   -- başka tablo hâlâ buna bağlı: sonraki turda
      end;
    end loop;
  end loop;
  if array_length(kalan, 1) > 0 then raise exception 'silinemeyen tablolar: %', kalan; end if;
  delete from auth.users; get diagnostics n = row_count; raise notice 'auth.users : % hesap', n;
end $$;
select 'SONRA hesap: ' || (select count(*) from auth.users) || ' · karakter: ' || (select count(*) from ko98.characters);
