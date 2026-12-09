-- Bot silahları (kullanıcı kararı): Savaşçı Raptor / Iron Impact, Rogue iki elde Shard, Mage Elixir Staff, Priest Steel Lion Priest Mace + Dread Shield
update public.bot_registry b set state = state - 'announced', gear = (
  (select coalesce(jsonb_agg(e), '[]'::jsonb) from jsonb_array_elements(b.gear) e where (e->>0)::int not in (6, 8)) ||
  case
    when cls in (1,5,6) and (right(id, 2)::int % 2 = 1) then '[[6,15621000,0,12070,156210000,0,0]]'::jsonb
    when cls in (1,5,6) then '[[6,14621000,0,12130,146210000,0,0]]'::jsonb
    when cls in (2,7,8) then '[[6,11121000,0,0,111210000,0,0],[8,11121000,0,0,111210000,0,0]]'::jsonb
    when cls in (3,9,10) then '[[6,18111000,0,0,181110000,0,0]]'::jsonb
    else '[[6,111335100,0,0,1113351000,0,0],[8,17910200,0,0,179102000,0,0]]'::jsonb end)
where zone = 'freezone_b';
