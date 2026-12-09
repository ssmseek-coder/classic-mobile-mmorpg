-- Moradon (ve Ardream/RL/RLB kapıları) → Ronark Land Base: warp_git'e 'ronarkbase' hedefi (Lv 50-80, 17.000 Noah, kendi ulusunun kapısı)
do $$
declare g text; yeni text; ek text;
begin
  g := pg_get_functiondef('public.warp_git'::regproc);
  ek := E'  elsif p_hedef = ''ronarkbase'' then ucret := 17000; ad := ''Ronark Land Base''; hz_zone := ''freezone_c''; smin := 50; smax := 80;\n'
     || E'    if c.nation = 2 then hx := 513 + (random() - 0.5) * 6; hz := 916 + (random() - 0.5) * 6; else hx := 516 + (random() - 0.5) * 6; hz := 105 + (random() - 0.5) * 6; end if;\n'
     || E'  else raise exception ''geçersiz hedef''; end if;';
  yeni := replace(g, E'  else raise exception ''geçersiz hedef''; end if;', ek);
  if yeni = g then raise exception 'warp_git yamasi uygulanamadi'; end if;
  execute yeni;
end $$;
