-- Moradon botları: çember yerine rastgele hedefe yürü + 3–12 sn bekle (bot_tick içinde). Eski 10 sn'lik Edge Function zamanlayıcısı kaldırıldı.
update public.bot_registry set state = state - 'meta_at' - 'announced' - 'tick_at' - 'meta_due' - 'first_meta', radius = 22 where zone = 'moradon';
do $$ declare f text := pg_get_functiondef('public.bot_tick'::regproc); g text;
begin
  g := replace(f, E'where enabled and zone = ''freezone_b'' and role in (''farm'', ''pk'') order by id for update skip locked',
    E'where enabled and ((zone = ''freezone_b'' and role in (''farm'', ''pk'')) or (zone = ''moradon'' and role in (''town'', ''patrol''))) order by id for update skip locked');
  if g = f then raise exception 'where degismedi'; end if; f := g;
  g := replace(f, E'    if b.role = ''farm'' then', E'    if b.role in (''town'', ''patrol'') then null;\n    elsif b.role = ''farm'' then');
  if g = f then raise exception 'role degismedi'; end if; f := g;
  g := replace(f, E'      if d < 1.5 then\n        a := random() * 2 * pi(); r := sqrt(random()) * b.radius;\n        st := st || jsonb_build_object(''wx'', b.origin_x + cos(a) * r, ''wz'', b.origin_z + sin(a) * r);',
    E'      if now_e < coalesce((st->>''pause'')::double precision, 0) then null;\n      elsif d < 1.5 then\n        a := random() * 2 * pi(); r := sqrt(random()) * b.radius;\n        st := st || jsonb_build_object(''wx'', b.origin_x + cos(a) * r, ''wz'', b.origin_z + sin(a) * r, ''pause'', now_e + 3 + random() * 9);');
  if g = f then raise exception 'wander degismedi'; end if;
  execute g;
end $$;
select cron.unschedule('asgard-bot-tick');

-- ölü botlar da konum yayınlamaya devam eder (PvP bölgesinde "bağlantı koptu" olmasın)
do $$ declare f text := pg_get_functiondef('public.bot_tick'::regproc); g text;
begin
  g := replace(f, E'if clock_timestamp() < b.dead_until then continue; end if;',
    E'if clock_timestamp() < b.dead_until then perform realtime.send(jsonb_build_object(''id'', b.id, ''s'', (now_e * 1000)::bigint, ''x'', round(bx::numeric, 2), ''y'', b.origin_y, ''z'', round(bz::numeric, 2), ''yaw'', coalesce((st->>''yaw'')::numeric, 0)), ''pos'', topic, false); continue; end if;');
  if g = f then raise exception 'dead degismedi'; end if;
  execute g;
end $$;
