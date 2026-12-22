-- (k218) 60. seviyede otomatik usta (master): görev / malzeme gerekmez.
--   Karakter 60'a ulaştığında (ya da meslek değiştirdiğinde zaten 60+ ise) sınıfı ustalık karşılığına geçer, usta yetenekleri açılır.
--   Şu an 60+ olup usta olmayan karakterler de hemen usta olur. Tekrar çalıştırmak zararsız.
set search_path to ko98;

create or replace function ko98._usta_otomatik() returns trigger language plpgsql security definer set search_path to 'ko98' as $$
begin
  if new.level >= 60 and new.class in (5, 7, 9, 11, 14) then
    update characters set class = new.class + 1 where id = new.id and class = new.class;
    perform _recalc(new.id);
    begin
      insert into gm_bildirim (char_id, tur, veri) values (new.id, 'yenile',
        jsonb_build_object('mesaj', 'Tebrikler! 60. seviyeye ulaştın, usta oldun; usta yeteneklerin açıldı.', 'class', new.class + 1));
    exception when others then null;   -- bildirim tablosu yoksa usta olma yine geçerli
    end;
  end if;
  return null;
end $$;
revoke all on function ko98._usta_otomatik() from public, anon, authenticated;

drop trigger if exists trg_usta_otomatik on ko98.characters;
create trigger trg_usta_otomatik after update of level, class on ko98.characters for each row
  when (new.level >= 60 and new.class in (5, 7, 9, 11, 14)) execute function ko98._usta_otomatik();

-- mevcut 60+ karakterler (henüz meslek değiştirmemiş olanlar önce meslek alır, tetikleyici ustalığa geçirir)
update ko98.characters set class = case class when 1 then 5 when 2 then 7 when 3 then 9 when 4 then 11 when 13 then 14 end
  where level >= 60 and class in (1, 2, 3, 4, 13);
update ko98.characters set class = class where level >= 60 and class in (5, 7, 9, 11, 14);

select 'usta (60+): ' || count(*) filter (where class in (6, 8, 10, 12, 15)) || ', usta olmayan 60+: ' || count(*) filter (where class not in (6, 8, 10, 12, 15))
  from ko98.characters where level >= 60;
