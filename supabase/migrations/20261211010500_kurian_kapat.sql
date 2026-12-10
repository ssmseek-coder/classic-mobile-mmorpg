-- Kurian / Porutu ırkı ve sınıfı kapatıldı: yeni karakter oluşturulamaz (mevcut Kurian karakter yok)
do $$
declare d text;
begin
  select pg_get_functiondef(p.oid) into d from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'create_character';
  if position($a$    (p_class = 4 and p_race in (2, 4, 12, 13)) or
    (p_class = 13 and p_race in (6, 14))$a$ in d) = 0 then raise exception 'beklenen satir yok'; end if;
  d := replace(d, $a$    (p_class = 4 and p_race in (2, 4, 12, 13)) or
    (p_class = 13 and p_race in (6, 14))$a$, $b$    (p_class = 4 and p_race in (2, 4, 12, 13))$b$);
  execute d;
end $$;
