-- ASGARD — Rahip (priest) parti yetenekleri, KO 1299 MAGIC tablosuna göre
--   1) MORAL_PARTY (4) güçlendirmeler (Grace, Brave, Strong, Hardness, Mightness, Undying, Heapness, Massiveness…):
--      seçili PARTİ ÜYESİNE uygulanır (önceden her zaman yalnız kendine gidiyordu)
--   2) Restore yetenekleri (Light restore … Superior restore: sTimeDamage, 2 sn'de bir iyileştirme):
--      kendine ve seçili dost / parti üyesine çalışır (önceden "Hedef seçmelisin" hatası / yanlış dala düşüyordu)
-- Yöntem: canlıdaki ko98._skill_use_ic metni okunur, yalnız 3 satır değiştirilir; satırlardan biri bulunamazsa HİÇBİR ŞEY değişmez.
do $patch$
declare d text; eski text; yeni text;
begin
  d := pg_get_functiondef('ko98._skill_use_ic(bigint,integer,bigint,real,real,real,real)'::regprocedure);

  -- (1) MORAL_PARTY tek hedef güçlendirme: dost hedefli dala parti üyesi koşuluyla eklenir
  eski := 'elsif mg.type1 = 4 and coalesce(mg.moral, 0) = 2 and p_mob is not null and p_mob <> c.id then';
  yeni := 'elsif mg.type1 = 4 and (coalesce(mg.moral, 0) = 2 or (coalesce(mg.moral, 0) = 4 and _parti_ayni(c.id, p_mob))) and p_mob is not null and p_mob <> c.id then';
  if strpos(d, eski) = 0 then raise exception 'BULUNAMADI (1): %', eski; end if;
  d := replace(d, eski, yeni);

  -- (2) tek hedef iyileştirme dalı: anlık (Healing) + süreli (Restore), kendine ya da seçili dosta
  eski := 'elsif coalesce(t3.firstdamage, 0) > 0 and coalesce(mg.moral, 0) = 2 and p_mob is not null and p_mob <> c.id then';
  yeni := 'elsif (coalesce(t3.firstdamage, 0) > 0 or (coalesce(t3.timedamage, 0) > 0 and coalesce(t3.duration, 0) > 0)) and coalesce(mg.moral, 0) = 2 and coalesce(t3.radius, 0) = 0 and (p_mob is null or p_mob = c.id or exists (select 1 from characters hh where hh.id = p_mob)) then';
  if strpos(d, eski) = 0 then raise exception 'BULUNAMADI (2): %', eski; end if;
  d := replace(d, eski, yeni);

  eski := 'select * into hc from characters where id = p_mob;
        rt := _dost_hedef_ret(c, hc, p_x, p_z, p_mx, p_mz, mg.range);
        if rt is not null then return jsonb_build_object(''ok'', false, ''reason'', rt); end if;
        perform 1 from characters where id in (c.id, hc.id) order by id for update;   -- (5.11) kilit sırası sabit (karşılıklı Minor kilitlenmesi yok)
        update characters set hp = least(max_hp, hp + t3.firstdamage) where id = hc.id returning * into hc;
        sonuc := sonuc || jsonb_build_array(jsonb_build_object(''heal'', t3.firstdamage, ''hedef_char'', hc.id, ''hedef_hp'', hc.hp, ''hedef_max_hp'', hc.max_hp));';
  yeni := 'select * into hc from characters where id = case when p_mob is null or p_mob = c.id then c.id else p_mob end;
        if hc.id <> c.id then
          rt := _dost_hedef_ret(c, hc, p_x, p_z, p_mx, p_mz, mg.range);
          if rt is not null then return jsonb_build_object(''ok'', false, ''reason'', rt); end if;
        end if;
        perform 1 from characters where id in (c.id, hc.id) order by id for update;   -- (5.11) kilit sırası sabit (karşılıklı Minor kilitlenmesi yok)
        update characters set hp = least(max_hp, hp + greatest(0, coalesce(t3.firstdamage, 0))) where id = hc.id returning * into hc;
        -- KO Restore: sTimeDamage toplamı süre boyunca 2 sn''de bir (grup iyileştirmesiyle aynı tık tablosu)
        if coalesce(t3.timedamage, 0) > 0 and coalesce(t3.duration, 0) > 0 then
          insert into character_heal_ticks (char_id, source_char_id, skill_id, tick_amount, ticks_remaining, interval_seconds, next_tick_at, expires_at)
          values (hc.id, c.id, p_skill,
            greatest(1, ceil(t3.timedamage::numeric / greatest(1, ceil(t3.duration::numeric / 2)))::int),
            greatest(1, ceil(t3.duration::numeric / 2))::int, 2, now() + interval ''2 seconds'', now() + make_interval(secs => t3.duration))
          on conflict (char_id, source_char_id, skill_id) do update set tick_amount = excluded.tick_amount, ticks_remaining = excluded.ticks_remaining,
            interval_seconds = excluded.interval_seconds, next_tick_at = excluded.next_tick_at, expires_at = excluded.expires_at, created_at = now();
        end if;
        if hc.id = c.id then
          sonuc := sonuc || jsonb_build_array(jsonb_build_object(''heal'', greatest(0, hc.hp - c.hp)));
          c.hp := hc.hp;
        else
          sonuc := sonuc || jsonb_build_array(jsonb_build_object(''heal'', greatest(0, coalesce(t3.firstdamage, 0)), ''hedef_char'', hc.id, ''hedef_hp'', hc.hp, ''hedef_max_hp'', hc.max_hp));
        end if;';
  if strpos(d, eski) = 0 then raise exception 'BULUNAMADI (3): iyileştirme gövdesi'; end if;
  d := replace(d, eski, yeni);

  execute d;
end
$patch$;
