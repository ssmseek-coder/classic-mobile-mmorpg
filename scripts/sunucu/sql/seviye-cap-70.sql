-- ASGARD — en yüksek seviye 70 (k205). Tecrübe, görev, parti payı ve dinlenme fonksiyonları site_config.max_level değerine bakar.
update ko98.site_config set value = '70', updated_at = now() where key = 'max_level';
insert into ko98.site_config(key, value) select 'max_level', '70' where not exists (select 1 from ko98.site_config where key = 'max_level');
select 'seviye sınırı: ' || (select value from ko98.site_config where key = 'max_level') || ' · 70 üstü karakter: ' || (select count(*) from ko98.characters where level > 70);
