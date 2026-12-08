-- ASGARD KO/PUS Premium shared vendor, repair and death benefits.
-- Requires 20261208090000_account_premium.sql to be applied first.

do $$
declare d text;
begin
  select pg_get_functiondef('public.shop_sell(bigint,integer,integer,integer)'::regprocedure) into d;
  d := replace(d,
    'birim := case when coalesce(it.sell_price, 0) = 1 then coalesce(it.buy_price, 0) else floor(coalesce(it.buy_price, 0) / 6.0) end;',
    'birim := case when coalesce(it.sell_price, 0) = 1 then coalesce(it.buy_price, 0) else floor(coalesce(it.buy_price, 0) / 6.0) end;' || chr(10) ||
    '  if _premium_modu(c.owner) is not null then birim := floor(birim * 1.5); end if;');
  if d not like '%if _premium_modu(c.owner) is not null then birim := floor(birim * 1.5); end if;%' then
    raise exception 'Premium NPC sale price injection anchor missing in shop_sell';
  end if;
  execute d;
end $$;

do $$
declare d text;
begin
  select pg_get_functiondef('public.npc_repair(bigint,integer,boolean)'::regprocedure) into d;
  d := replace(d,
    'where v.char_id = c.id and v.slot between 0 and 13 and it.countable = 0 and it.duration > 1 and v.durability is not null and v.durability < it.duration;',
    'where v.char_id = c.id and v.slot between 0 and 13 and it.countable = 0 and it.duration > 1 and v.durability is not null and v.durability < it.duration;' || chr(10) ||
    '  if _premium_modu(c.owner) is not null and tutar > 0 then tutar := greatest(1, ceil(tutar * 0.5)::bigint); end if;');
  if d not like '%tutar := greatest(1, ceil(tutar * 0.5)::bigint)%' then
    raise exception 'Premium bulk repair discount injection anchor missing in npc_repair';
  end if;
  execute d;
end $$;

do $$
declare d text;
begin
  select pg_get_functiondef('public.npc_repair_slot(bigint,integer,integer)'::regprocedure) into d;
  d := replace(d,
    'tutar := ceil((it.duration - v.durability) * greatest(it.buy_price, 1)::numeric / greatest(it.duration, 1) / 10);',
    'tutar := ceil((it.duration - v.durability) * greatest(it.buy_price, 1)::numeric / greatest(it.duration, 1) / 10);' || chr(10) ||
    '  if _premium_modu(c.owner) is not null and tutar > 0 then tutar := greatest(1, ceil(tutar * 0.5)::bigint); end if;');
  if d not like '%tutar := greatest(1, ceil(tutar * 0.5)::bigint)%' then
    raise exception 'Premium single-slot repair discount injection anchor missing in npc_repair_slot';
  end if;
  execute d;
end $$;

do $$
declare d text;
begin
  select pg_get_functiondef('public._karakter_seviye_kural()'::regprocedure) into d;
  d := replace(d,
    'kayip := coalesce(need, 0) / (CASE WHEN tur = ''muhafiz'' OR (NEW.nation = 1 AND NEW.zone = ''elmo2004'') OR (NEW.nation = 2 AND NEW.zone = ''karus2004'') THEN 100 ELSE 20 END);',
    'kayip := coalesce(need, 0) / (CASE WHEN tur = ''muhafiz'' OR (NEW.nation = 1 AND NEW.zone = ''elmo2004'') OR (NEW.nation = 2 AND NEW.zone = ''karus2004'') THEN 100 ELSE 20 END);' || chr(10) ||
    '    if _premium_modu(NEW.owner) = ''exp'' then' || chr(10) ||
    '      kayip := least(kayip, greatest(1, ceil(coalesce(need, 0) * 0.01)::bigint));' || chr(10) ||
    '    elsif _premium_modu(NEW.owner) in (''disc'', ''war'') then' || chr(10) ||
    '      kayip := least(kayip, greatest(1, ceil(coalesce(need, 0) * 0.025)::bigint));' || chr(10) ||
    '    end if;');
  if d not like '%_premium_modu(NEW.owner) = ''exp''%' or d not like '%0.025%' then
    raise exception 'Premium death EXP-loss injection anchor missing in _karakter_seviye_kural';
  end if;
  execute d;
end $$;
