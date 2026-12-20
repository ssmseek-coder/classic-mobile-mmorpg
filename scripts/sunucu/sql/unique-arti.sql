-- ASGARD — Unique (+0) eşyalar örste +1'e çıkmıyordu.
--  1) _ors_hedef: unique +0'ın (+1) satırı KO tablosunda ardışık değil (ör. Hell Breaker 149101103 → (+1) 149101221).
--     Bulunamazsa aynı kök (org_num) + tür + eşya tipi + AYNI etki imzası (element / stat / direnç) olan (+1) aranır.
--  2) ors_yukselt: Elemental / Blessed Elemental Scroll, zaten element taşıyan eşyayı (unique vb.) normal yükseltir (+1);
--     elementsiz eşyayı eskisi gibi zehirli sürüme çevirir. Önceden "Bu eşyada zaten element hasarı var" deyip reddediyordu.
-- Satırlar bulunamazsa hiçbir şey değişmez.
do $patch$
declare d text; e text; y text;
begin
  d := pg_get_functiondef('ko98._ors_hedef(integer,boolean)'::regprocedure);
  e := E'   order by num limit 1;\n  return y;';
  y := E'   order by num limit 1;\n'
    || E'  -- (20.12) unique +0 → (+1): ardışık değilse aynı kök + aynı etki imzası\n'
    || E'  if y.num is null and not p_reb and a = 0 then\n'
    || E'    select x.* into y from items x\n'
    || E'     where coalesce(x.org_num, 0) = coalesce(it.org_num, 0) and coalesce(it.org_num, 0) > 0 and x.kind = it.kind and coalesce(x.item_type, 0) = coalesce(it.item_type, 0)\n'
    || E'       and _arti(x.name) = 1 and not coalesce(x.silindi, false) and coalesce(x.damage, 0) >= coalesce(it.damage, 0) and coalesce(x.ac, 0) >= coalesce(it.ac, 0)\n'
    || E'       and (coalesce(x.fire_damage,0) > 0) = (coalesce(it.fire_damage,0) > 0) and (coalesce(x.ice_damage,0) > 0) = (coalesce(it.ice_damage,0) > 0)\n'
    || E'       and (coalesce(x.lightning_damage,0) > 0) = (coalesce(it.lightning_damage,0) > 0) and (coalesce(x.poison_damage,0) > 0) = (coalesce(it.poison_damage,0) > 0)\n'
    || E'       and (coalesce(x.hp_drain,0) > 0) = (coalesce(it.hp_drain,0) > 0) and (coalesce(x.mp_drain,0) + coalesce(x.mp_damage,0) > 0) = (coalesce(it.mp_drain,0) + coalesce(it.mp_damage,0) > 0)\n'
    || E'       and (coalesce(x.str_b,0) > 0) = (coalesce(it.str_b,0) > 0) and (coalesce(x.sta_b,0) > 0) = (coalesce(it.sta_b,0) > 0) and (coalesce(x.dex_b,0) > 0) = (coalesce(it.dex_b,0) > 0)\n'
    || E'       and (coalesce(x.intel_b,0) > 0) = (coalesce(it.intel_b,0) > 0) and (coalesce(x.cha_b,0) > 0) = (coalesce(it.cha_b,0) > 0)\n'
    || E'       and (coalesce(x.max_hp_b,0) > 0) = (coalesce(it.max_hp_b,0) > 0) and (coalesce(x.max_mp_b,0) > 0) = (coalesce(it.max_mp_b,0) > 0)\n'
    || E'       and (coalesce(x.fire_r,0)+coalesce(x.cold_r,0)+coalesce(x.lightning_r,0)+coalesce(x.magic_r,0)+coalesce(x.poison_r,0)+coalesce(x.curse_r,0) > 0)\n'
    || E'         = (coalesce(it.fire_r,0)+coalesce(it.cold_r,0)+coalesce(it.lightning_r,0)+coalesce(it.magic_r,0)+coalesce(it.poison_r,0)+coalesce(it.curse_r,0) > 0)\n'
    || E'     order by x.num limit 1;\n'
    || E'  end if;\n  return y;';
  if strpos(d, e) = 0 then raise exception 'BULUNAMADI: _ors_hedef'; end if;
  execute replace(d, e, y);

  d := pg_get_functiondef('ko98.ors_yukselt(bigint,integer,integer[],boolean)'::regprocedure);
  e := E'        return jsonb_build_object(''ok'', false, ''reason'', ''Bu eşyada zaten element hasarı var.''); end if;\n      select * into y from items where num = it.num + 40 and coalesce(fire_damage, 0) + coalesce(ice_damage, 0) + coalesce(lightning_damage, 0) + coalesce(poison_damage, 0) > 0;';
  y := E'        y := _ors_hedef(it.num, false);   -- (20.12) KO: element taşıyan (unique vb.) eşya Elemental Scroll ile bir üst artıya\n'
    || E'      else\n      select * into y from items where num = it.num + 40 and coalesce(fire_damage, 0) + coalesce(ice_damage, 0) + coalesce(lightning_damage, 0) + coalesce(poison_damage, 0) > 0;\n      end if;';
  if strpos(d, e) = 0 then raise exception 'BULUNAMADI: ors_yukselt elemental dali'; end if;
  execute replace(d, e, y);
end
$patch$;
select 'Hell Breaker +0 -> ' || coalesce((select (ko98._ors_hedef(149101103, false)).name || ' (' || (ko98._ors_hedef(149101103, false)).num || ')'), 'YOK');
select 'Enion Bow +0 -> ' || coalesce((select (ko98._ors_hedef(169101104, false)).name || ' (' || (ko98._ors_hedef(169101104, false)).num || ')'), 'YOK');
