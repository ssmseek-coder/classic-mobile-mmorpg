-- Kalkan / yay model duruşları: GM, oyun içi ayar panelinde (?kalkanayar=1) bulduğu 90° dönüşleri model başına kaydeder; tüm oyuncularda uygulanır.
create table if not exists public.esya_durus (
  model text not null,
  tur text not null check (tur in ('kalkan', 'yay')),
  x smallint not null default 0,
  y smallint not null default 0,
  z smallint not null default 0,
  guncelleyen uuid default auth.uid(),
  guncelleme timestamptz not null default now(),
  primary key (model, tur)
);
alter table public.esya_durus enable row level security;
drop policy if exists esya_durus_oku on public.esya_durus;
create policy esya_durus_oku on public.esya_durus for select to anon, authenticated using (true);

create or replace function public.gm_esya_durus_kaydet(p_model text, p_tur text, p_x int, p_y int, p_z int)
returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  if not public.web_gm_mi() then return jsonb_build_object('ok', false, 'reason', 'Yalnız GM.'); end if;
  if p_tur not in ('kalkan', 'yay') or p_model is null or length(p_model) > 60 then return jsonb_build_object('ok', false, 'reason', 'Geçersiz.'); end if;
  insert into public.esya_durus (model, tur, x, y, z, guncelleyen, guncelleme)
    values (p_model, p_tur, (p_x & 3)::smallint, (p_y & 3)::smallint, (p_z & 3)::smallint, auth.uid(), now())
  on conflict (model, tur) do update set x = excluded.x, y = excluded.y, z = excluded.z, guncelleyen = excluded.guncelleyen, guncelleme = now();
  return jsonb_build_object('ok', true);
end $$;

create or replace function public.gm_esya_durus_sil(p_model text, p_tur text)
returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  if not public.web_gm_mi() then return jsonb_build_object('ok', false, 'reason', 'Yalnız GM.'); end if;
  delete from public.esya_durus where model = p_model and tur = p_tur;
  return jsonb_build_object('ok', true);
end $$;

revoke all on function public.gm_esya_durus_kaydet(text, text, int, int, int) from public, anon;
revoke all on function public.gm_esya_durus_sil(text, text) from public, anon;
grant execute on function public.gm_esya_durus_kaydet(text, text, int, int, int) to authenticated;
grant execute on function public.gm_esya_durus_sil(text, text) to authenticated;
