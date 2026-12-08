-- Align NPC sale bonus with KO/PUS Premium rules: DISC and WAR only.
do $$
declare d text;
begin
  select pg_get_functiondef('public.shop_sell(bigint,integer,integer,integer)'::regprocedure) into d;
  if d not like '%if _premium_modu(c.owner) is not null then tutar := floor(tutar * 1.5); end if;%' then
    raise exception 'Expected Premium sale-price rule not found in shop_sell';
  end if;
  d := replace(
    d,
    'if _premium_modu(c.owner) is not null then tutar := floor(tutar * 1.5); end if;',
    'if _premium_modu(c.owner) in (''disc'', ''war'') then tutar := floor(tutar * 1.5); end if;'
  );
  if d not like '%_premium_modu(c.owner) in (''disc'', ''war'')%' then
    raise exception 'DISC/WAR sale-price rule injection failed';
  end if;
  execute d;
end $$;
