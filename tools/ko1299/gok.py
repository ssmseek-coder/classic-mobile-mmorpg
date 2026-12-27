#!/usr/bin/env python3
"""KO 1299 n3sky (CN3SkyMng::Load) → <harita>/sky/sky.json + güneş dokuları (png). Okuyucu: web/js/sky.js loadSky/buildSky."""
import os, sys, struct, json
from PIL import Image
TUR = ['sky', 'fog', 'stars', 'moon', 'sun', 'glow', 'flare', 'cloud1', 'cloud2', 'cloudtex', 'light0', 'light1', 'light2']
GOK = {'karus2004': 'Karus', 'karus_intro': 'Karus', 'karus_start': 'Karus', 'elmo2004': 'Elmorad', 'elmorad_intro': 'Elmorad', 'elmorad_start': 'Elmorad'}


def oku(yol):
    b = open(yol, 'rb').read(); p = 0
    def s():
        nonlocal p
        n = struct.unpack_from('<i', b, p)[0]; p += 4
        t = b[p:p + max(n, 0)].decode('latin-1'); p += max(n, 0); return t
    tex = [s() for _ in range(3)] + [s() for _ in range(6)] + [s()]
    n = struct.unpack_from('<i', b, p)[0]; p += 4; ev = []
    for _ in range(n):
        ad = s(); t, w, p1, p2, dur = struct.unpack_from('<iIIIf', b, p); p += 20
        if 0 <= t < len(TUR):
            ev.append(dict(name=ad, type=TUR[t], time=w, color=p1 & 0xffffff, alpha=p1 >> 24, param=p2, dur=round(dur, 2)))
    assert p == len(b), (p, len(b))
    return tex, ev


def donustur(misc, harita, cikis):
    ad = GOK.get(harita, 'BattleZone')
    yol = next(os.path.join(misc, 'Sky', f) for f in os.listdir(os.path.join(misc, 'Sky')) if f.lower() == ad.lower() + '.n3sky')
    tex, ev = oku(yol)
    os.makedirs(cikis, exist_ok=True); adlar = []
    for t in tex:
        k = os.path.basename(t.replace('\\', '/')).lower(); st = os.path.splitext(k)[0]
        kaynak = os.path.join(misc, 'Sky', next((f for f in os.listdir(os.path.join(misc, 'Sky')) if f.lower() == k), k))
        if st in ('sundisk', 'sunglow', 'sunflare', 'phases') and os.path.exists(kaynak):
            Image.open(kaynak).convert('RGBA').save(os.path.join(cikis, st + '.png')); adlar.append(st + '.png')
        else:
            adlar.append(st + '.png' if st else None)
    json.dump(dict(source=os.path.basename(yol), textures=adlar, events=ev), open(os.path.join(cikis, 'sky.json'), 'w'), separators=(',', ':'))
    return len(ev)


if __name__ == '__main__':
    misc = sys.argv[1]; kok = sys.argv[2]
    for h in sorted(os.listdir(kok)):
        if os.path.exists(os.path.join(kok, h, 'terrain.bin')):
            print(h, donustur(misc, h, os.path.join(kok, h, 'sky')))
