-- 10. seviyeye gelen karakterin yetenekleri kendiliğinden açılır (meslek değişimi: skill_open ile aynı eşleme), ana dünya ve 1299 dünyası.
-- Usta (60) değişimi eskisi gibi NPC ile kalır. Şu an 10+ seviyede olup açmamış karakterler de bir kez güncellenir.
do $$
declare s text; ids bigint[]; i bigint;
begin
  foreach s in array array['public', 'ko98'] loop
    execute format($f$
      create or replace function %1$I._meslek_otomatik() returns trigger language plpgsql security definer set search_path to %1$I as $b$
      declare yeni int;
      begin
        if new.level >= 10 and new.class in (1, 2, 3, 4, 13) then
          yeni := case new.class when 1 then 5 when 2 then 7 when 3 then 9 when 4 then 11 when 13 then 14 end;
          update characters set class = yeni where id = new.id;
          perform _recalc(new.id);
        end if;
        return null;
      end $b$;
      revoke all on function %1$I._meslek_otomatik() from public, anon, authenticated;
      drop trigger if exists trg_meslek_otomatik on %1$I.characters;
      create trigger trg_meslek_otomatik after insert or update of level, class on %1$I.characters
        for each row when (new.level >= 10 and new.class in (1, 2, 3, 4, 13)) execute function %1$I._meslek_otomatik();
    $f$, s);
    execute format('with u as (update %1$I.characters set class = case class when 1 then 5 when 2 then 7 when 3 then 9 when 4 then 11 when 13 then 14 end
      where level >= 10 and class in (1, 2, 3, 4, 13) returning id) select coalesce(array_agg(id), ''{}'') from u', s) into ids;
    foreach i in array ids loop execute format('select %1$I._recalc($1)', s) using i; end loop;
  end loop;
end $$;
