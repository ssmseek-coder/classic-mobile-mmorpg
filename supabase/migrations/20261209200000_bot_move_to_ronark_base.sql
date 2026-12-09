-- Ronark Land girişi kapatıldı, Ronark Land Base açıldı; 50 bot Base'e taşındı (kapıdan doğup vadiye yürür, aynı kurallar).
-- Base kapıları: Karus (516,105), El Morad (513,916); vadi merkezi ≈ (514,510) — varsayım, güncellenebilir.
update public.kapi_warp set kilit = 'kapali' where hedef_zone = 'freezone_b';
update public.kapi_warp set kilit = null where hedef_zone = 'freezone_c';
alter table public.bot_registry drop constraint if exists bot_registry_zone_check;
alter table public.bot_registry add constraint bot_registry_zone_check check (zone in ('moradon', 'freezone_b', 'freezone_c'));
do $$ declare f text; g text;
begin
  f := pg_get_functiondef('public.bot_tick'::regproc);
  g := replace(f, E'zone = ''freezone_b''', E'zone in (''freezone_b'', ''freezone_c'')');
  if g = f then raise exception 'tick zone'; end if; execute g;
  f := pg_get_functiondef('public.bot_pvp_attack'::regproc);
  g := replace(f, E'zone = ''freezone_b''', E'zone in (''freezone_b'', ''freezone_c'')');
  if g = f then raise exception 'attack zone'; end if; execute g;
end $$;
update public.bot_registry set
  zone = 'freezone_c',
  spawn_x = (case nation when 1 then 516 else 513 end) + (hashtext(id) % 15),
  spawn_z = (case nation when 1 then 105 else 916 end) + (hashtext(id || 'z') % 15),
  origin_x = 514, origin_z = 510, radius = 60, dead_until = null, hp = max_hp,
  state = state - 'wx' - 'wz' - 'pause' - 'atk' - 'announced' || jsonb_build_object('x', (case nation when 1 then 516 else 513 end) + (hashtext(id) % 15), 'z', (case nation when 1 then 105 else 916 end) + (hashtext(id || 'z') % 15))
where zone = 'freezone_b';
