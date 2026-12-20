-- ASGARD — KO 1299 parşömen / iksir (saved magic) kuralları
--   * Eşyadan gelen güçlendirmeler (Scroll of Armor/Attack/HP Up, Speed-Up Potion, stat parşömenleri…; buffs.<tip>.esya dolu):
--       harita değişince, ölünce ve yeniden girişte KALIR; oyundan çıkıkken süreleri İŞLEMEZ (KO USER_SAVED_MAGIC: kalan süre saklanır)
--   * Yetenek / NPC güçlendirme ve zayıflatmaları (esya boş: Swift, Sprint, priest buffları, Enchanter, debufflar):
--       harita değişince, ölünce ve yeniden girişte SİLİNİR (KO InitType4 + RecastSavedMagic)
-- Eklenen: 2 yardımcı fonksiyon, 1 RPC (buff_giris), 1 tetikleyici. Mevcut fonksiyon / tablo / satır değişmez.

create or replace function ko98._ko_esya_disi_buff_sil(p_char bigint)
returns void language plpgsql security definer set search_path to 'ko98' as $$
begin
  update characters
     set buffs = coalesce((select jsonb_object_agg(e.key, e.value) from jsonb_each(coalesce(buffs, '{}'::jsonb)) e where e.value->>'esya' is not null), '{}'::jsonb)
   where id = p_char
     and exists (select 1 from jsonb_each(coalesce(buffs, '{}'::jsonb)) e where e.value->>'esya' is null);
  if found then perform _recalc(p_char); end if;
end $$;
revoke all on function ko98._ko_esya_disi_buff_sil(bigint) from public, anon, authenticated;

create or replace function ko98._ko_buff_bolge_trg()
returns trigger language plpgsql security definer set search_path to 'ko98' as $$
begin
  -- KO: ZoneChange / OnDeath → InitType4 (tüm güçlendirmeler), sonra RecastSavedMagic (yalnız parşömen / iksir geri gelir)
  if new.zone is distinct from old.zone or (new.dead and not coalesce(old.dead, false)) then
    perform _ko_esya_disi_buff_sil(new.id);
  end if;
  return null;
end $$;
revoke all on function ko98._ko_buff_bolge_trg() from public, anon, authenticated;

drop trigger if exists trg_ko_buff_bolge on ko98.characters;
create trigger trg_ko_buff_bolge after update of zone, dead on ko98.characters
for each row when (new.buffs is not null and new.buffs <> '{}'::jsonb)
execute function ko98._ko_buff_bolge_trg();

-- oyuna giriş (sayfa yenileme / harita geçişi DEĞİL): çıkıkken geçen süre parşömen sürelerine eklenir, yetenek güçlendirmeleri silinir
create or replace function ko98.buff_giris(p_char bigint)
returns jsonb language plpgsql security definer set search_path to 'ko98' as $$
declare c characters; son numeric; bosluk numeric := 0; now_s numeric := extract(epoch from clock_timestamp());
begin
  c := _own(p_char);
  son := extract(epoch from c.son_giris);   -- oyundayken dakikada bir güncellenir (session_ping2) → son görülme
  if son is not null and now_s - son >= 30 then bosluk := now_s - son; end if;
  if bosluk > 0 and c.buffs is not null and c.buffs <> '{}'::jsonb then
    update characters set buffs = (
      select jsonb_object_agg(e.key, case when e.value->>'esya' is not null and coalesce((e.value->>'until')::numeric, 0) > son
        then jsonb_set(e.value, '{until}', to_jsonb((e.value->>'until')::numeric + bosluk)) else e.value end)
      from jsonb_each(c.buffs) e)
    where id = c.id;
  end if;
  perform _ko_esya_disi_buff_sil(c.id);
  update characters set son_giris = now() where id = c.id;
  perform _recalc(c.id);
  return jsonb_build_object('ok', true, 'ertelenen_sn', round(bosluk));
end $$;
revoke all on function ko98.buff_giris(bigint) from public, anon;
grant execute on function ko98.buff_giris(bigint) to authenticated, service_role;
