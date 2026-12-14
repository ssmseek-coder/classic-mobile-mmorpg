-- 1299 dünyası (ko98): Moradon = eski Moradon haritası (14th_oldmoradon). Örs ve ulus kapısı konumları o haritanın nesnelerinden
-- (obj_co_itemup 337.89/389.95 · El Morad kapısı el_bindpoint01 338.07/318.13 · Karus kapısı ka_bindpoint01 282.03/373.98).
-- Moradon'a ışınlanma noktası da eski haritada kasabanın içine alınır (374.7/384.2).
do $$
declare d text;
begin
  d := pg_get_functiondef('ko98.ors_yukselt(bigint,integer,integer[],boolean)'::regprocedure);
  d := replace(replace(d, 'c.x - 816.14', 'c.x - 337.89'), 'c.z - 607.17', 'c.z - 389.95');
  execute d;
  d := pg_get_functiondef('ko98.warp_git(bigint,text,real,real)'::regprocedure);
  d := replace(d, 'power(p_x - 807.4, 2) + power(p_z - 526.8, 2)', 'power(p_x - 338.07, 2) + power(p_z - 318.13, 2)');
  d := replace(d, 'power(p_x - 797.7, 2) + power(p_z - 526.9, 2)', 'power(p_x - 282.03, 2) + power(p_z - 373.98, 2)');
  d := replace(d, 'hx := 816.5; hz := 525.4;', 'hx := 374.7; hz := 384.2;');
  execute d;
end $$;
