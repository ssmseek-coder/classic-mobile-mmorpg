-- Klan NP bağış geçmişi: kim, ne zaman, kaç NP verdi / kaç CP oldu. Her klan_bagis çağrısı bir satır yazar.
create table if not exists klan_bagis_log (
  id bigserial primary key,
  klan_id integer not null,
  char_id bigint not null,
  char_ad text not null,
  np integer not null,
  cp integer not null,
  ts timestamptz not null default now()
);
create index if not exists klan_bagis_log_klan_ts on klan_bagis_log (klan_id, ts desc);
alter table klan_bagis_log enable row level security;
-- doğrudan okuma/yazma yok; geçmiş yalnız klan_bagis_gecmis RPC'siyle (klan üyesi kendi klanını görür)

do $$
declare d text; n text;
begin
  d := pg_get_functiondef('public.klan_bagis(bigint,integer)'::regprocedure);
  n := replace(d, 'update klanlar set puan = puan + np, fon = fon + cp where id = c.klan_id returning * into k;',
    'update klanlar set puan = puan + np, fon = fon + cp where id = c.klan_id returning * into k;' || E'\n  ' || 'insert into klan_bagis_log (klan_id, char_id, char_ad, np, cp) values (k.id, c.id, c.name, np, cp);');
  if n = d then raise exception 'klan_bagis: eşleşme yok'; end if;
  execute n;
end $$;

create or replace function klan_bagis_gecmis(p_char bigint, p_adet integer default 50)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare c characters; liste jsonb; ozet jsonb;
begin
  c := _own(p_char);
  if c.klan_id is null then return jsonb_build_object('ok', false, 'mesaj', 'Bir klana üye değilsin.'); end if;
  select coalesce(jsonb_agg(jsonb_build_object('ad', l.char_ad, 'np', l.np, 'cp', l.cp, 'ts', l.ts) order by l.ts desc), '[]'::jsonb) into liste
    from (select * from klan_bagis_log where klan_id = c.klan_id order by ts desc limit least(greatest(coalesce(p_adet, 50), 1), 200)) l;
  select coalesce(jsonb_agg(jsonb_build_object('ad', t.char_ad, 'np', t.np, 'cp', t.cp, 'adet', t.adet) order by t.np desc), '[]'::jsonb) into ozet
    from (select char_ad, sum(np)::bigint np, sum(cp)::bigint cp, count(*) adet from klan_bagis_log where klan_id = c.klan_id group by char_ad) t;
  return jsonb_build_object('ok', true, 'liste', liste, 'ozet', ozet);
end $$;
revoke all on function klan_bagis_gecmis(bigint, integer) from public, anon;
grant execute on function klan_bagis_gecmis(bigint, integer) to authenticated;
