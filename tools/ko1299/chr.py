#!/usr/bin/env python3
"""KO 1299 oyuncu ırkları (UPC_DefaultLooks + Chr/upc_*.n3joint/n3anim + Item/upc_*_<parça>.n3cpart) → web/assets/chr/meta.json + <ırk>.bin
(okuyucu character.js loadCharacterMeta / loadRig — NPC biçimiyle aynı). Klip adları GameDef.h e_Ani sırası."""
import os, sys, json, time
sys.path.insert(0, os.path.dirname(__file__))
import npc as N
from openko_blender.formats import n3joint, n3anim
import numpy as np

AD = {0: 'breath', 1: 'walk', 2: 'run', 3: 'walk_back', 4: 'struck', 7: 'guard', 8: 'dead', 11: 'sit', 12: 'sit_breath', 13: 'stand', 14: 'attack',
      16: 'cast', 17: 'cast2'}
for taban, w in ((32, 'sword'), (38, 'dagger'), (44, 'dual'), (50, '2h'), (56, 'blunt'), (62, 'blunt2h'), (68, 'axe'), (74, 'spear'), (80, 'pole'), (86, 'naked'), (98, 'shield')):
    AD[taban] = 'b_' + w; AD[taban + 1] = 'atk_' + w; AD[taban + 4] = 'atkb_' + w
AD.update({92: 'b_bow', 93: 'b_xbow', 96: 'atk_bow', 26: 'atk_bow', 28: 'atk_xbow'})
IRK = {'ka_at': ('upc_ka_at', 'upc_ka_at'), 'ka_tu': ('upc_ka_tu', 'upc_ka_tu'), 'ka_wt': ('upc_ka_wt', 'upc_ka_wt'), 'ka_pu': ('upc_el_rf', 'upc_ka_pu'),
       'el_ba': ('upc_el_ba', 'upc_el_ba'), 'el_rm': ('upc_el_rm', 'upc_el_rm'), 'el_rf': ('upc_el_rf', 'upc_el_rf')}
PARCA = ['upper', 'lower', 'hands', 'feet'] + [f'face0{i}' for i in range(4)] + [f'hair0{i}' for i in range(4)]


def irk(data, iskelet, onek):
    satir = [0, '', f'chr\\{iskelet}.n3joint', f'chr\\{iskelet}.n3anim'] + [f'item\\{onek}_{p}.n3cpart' for p in PARCA]
    r, hata = N.model(satir, data)
    if not r: return None, hata
    pid, m, b = r
    # parça adları: oyunun beklediği yer adları (upper, face00, hair00 …)
    var = [p for p in PARCA if N.dosya_bul(data, f'item\\{onek}_{p}.n3cpart')]
    for part, ad in zip(m['parts'], var): part['part'] = ad
    # klipler: tüm e_Ani sırası (aN) + adlandırılmışlar
    an = n3anim.load(N.dosya_bul(data, f'chr\\{iskelet}.n3anim')).animations
    clips = {}
    for i, a in enumerate(an):
        if a.frm_end <= a.frm_start and i not in (4, 7): continue
        c = dict(s=a.frm_start, e=max(a.frm_end, a.frm_start), fps=a.frm_per_sec or 30, loop=i in (0, 1, 2, 3, 12) or AD.get(i, '').startswith('b_'),
                 strike=a.frm_strike_0, blend=a.time_blend)
        clips['a' + str(i)] = c
        if i in AD and AD[i] not in clips: clips[AD[i]] = c
    m['clips'] = clips
    return (m, b), None


if __name__ == '__main__':
    data, cikis = sys.argv[1], sys.argv[2]
    races = {}
    for ad, (isk, onek) in IRK.items():
        r, h = irk(data, isk, onek)
        if not r: print(ad, 'HATA', h); continue
        m, b = r
        open(os.path.join(cikis, ad + '.bin'), 'wb').write(b); races[ad] = m
        print(ad, len(m['joints']), [p['part'] for p in m['parts']], len(m['clips']))
    json.dump(dict(version=int(time.time()), races=races), open(os.path.join(cikis, 'meta.json'), 'w'), separators=(',', ':'))
