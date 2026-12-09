-- Ardream girişleri kapalı: kale kapıları (kapi_warp.kilit) + Moradon kapısı (warp_git). GM muaf.
update public.kapi_warp set kilit = 'kapali' where hedef_zone = 'freezone_a';
do $$
declare g text; yeni text;
begin
  g := pg_get_functiondef('public.warp_git'::regproc);
  yeni := replace(g, E'  if p_hedef = ''moradon'' then ucret := 3000;',
    E'  if p_hedef = ''ardream'' and not gm then return jsonb_build_object(''ok'', false, ''mesaj'', ''Ardream is currently closed.''); end if;\n  if p_hedef = ''moradon'' then ucret := 3000;');
  if yeni = g then raise exception 'warp_git yamasi uygulanamadi'; end if;
  execute yeni;
end $$;
