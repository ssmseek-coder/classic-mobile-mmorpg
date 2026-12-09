-- Voucher of Automatic Loot (15 gün) / Automatic Mining + Automatic Looting: çift tık / sağ tık ile "kırılınca" karaktere süre yazılır.
-- Otomatik toplama istemcide (loot.js) çalışır; otomatik madencilik süresi saklanır (istemci tarafı sonra).
create table if not exists public.oto_voucher (
  char_id bigint primary key references public.characters(id) on delete cascade,
  loot_until timestamptz, maden_until timestamptz, updated_at timestamptz not null default now());
alter table public.oto_voucher enable row level security;
drop policy if exists oto_voucher_sahip on public.oto_voucher;
create policy oto_voucher_sahip on public.oto_voucher for select to authenticated using (exists (select 1 from public.characters c where c.id = char_id and c.owner = auth.uid()));

update public.items set name = 'Voucher of Automatic Mining + Automatic Looting ( 30 Days )' where num = 511000000 and name like '%Looting (';

create or replace function public.oto_voucher_kir(p_char bigint, p_slot int) returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare c characters; v inventory; gun int; lu timestamptz; mu timestamptz; r oto_voucher;
begin
  c := _own(p_char);
  select * into v from inventory where char_id = c.id and slot = p_slot for update;
  if v.char_id is null or v.item_num not in (511000000, 750680000) then return jsonb_build_object('ok', false, 'reason', 'Eşya yok.'); end if;
  gun := case v.item_num when 511000000 then 30 else 15 end;
  select * into r from oto_voucher where char_id = c.id;
  lu := greatest(now(), coalesce(r.loot_until, now())) + make_interval(days => gun);
  mu := case when v.item_num = 511000000 then greatest(now(), coalesce(r.maden_until, now())) + make_interval(days => gun) else r.maden_until end;
  insert into oto_voucher(char_id, loot_until, maden_until) values (c.id, lu, mu)
    on conflict (char_id) do update set loot_until = excluded.loot_until, maden_until = excluded.maden_until, updated_at = now();
  if v.count > 1 then update inventory set count = count - 1 where char_id = c.id and slot = p_slot; else delete from inventory where char_id = c.id and slot = p_slot; end if;
  return jsonb_build_object('ok', true, 'gun', gun, 'loot_until', lu, 'maden_until', mu, 'maden', v.item_num = 511000000);
end $$;
revoke all on function public.oto_voucher_kir(bigint, int) from public, anon;
grant execute on function public.oto_voucher_kir(bigint, int) to authenticated;
