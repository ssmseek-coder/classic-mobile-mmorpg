#!/usr/bin/env python3
"""KO 1299 harita zemini (.gtd + .tct + DTex/*.gtt) → oyunun biçimi (terrain.bin, tiles.bin, colormap.jpg, meta.json).
Okuma kuralları OpenKO Client/N3Base: N3Terrain.cpp (Load, LoadTileInfo, LoadColorMap), N3Texture.cpp (Load, SkipFileHandle)."""
import struct, sys, os, json
import numpy as np
from PIL import Image

DXT1, DXT3, DXT5, A1R5G5B5, A4R4G4B4 = 827611204, 861165636, 894720068, 25, 26
PATCH_TILE_SIZE, PATCH_PIXEL_SIZE, COLORMAPTEX_SIZE, TILE_SIZE = 8, 32, 128, 4


def doku_oku(b, p):
    """CN3Texture::Load: ad + __DXT_HEADER + mip zinciri (+ DXT ise yarım boy 16 bit yedek). → (bilgi, seviye0 ham veri, sonraki konum)"""
    nl = struct.unpack_from('<i', b, p)[0]; p += 4 + max(nl, 0)
    sid, w, h, fmt, mip = struct.unpack_from('<4siiii', b, p); p += 20
    dxt = fmt in (DXT1, DXT3, DXT5)
    if dxt:
        bpp = (lambda ww, hh: ww * hh // 2) if fmt == DXT1 else (lambda ww, hh: ww * hh)
        l0 = bpp(w, h); sz = 0
        if mip:
            ww, hh = w, h
            while ww >= 4 and hh >= 4: sz += bpp(ww, hh); ww //= 2; hh //= 2
            ww, hh = w // 2, h // 2
            while ww >= 4 and hh >= 4: sz += ww * hh * 2; ww //= 2; hh //= 2
        else:
            sz = bpp(w, h) + w * h * 2 + (256 * 256 * 2 if w >= 1024 else 0)
    else:
        px = 2 if fmt in (A1R5G5B5, A4R4G4B4) else 3 if fmt == 20 else 4
        l0 = w * h * px; sz = 0
        if mip:
            ww, hh = w, h
            while ww >= 4 and hh >= 4: sz += ww * hh * px; ww //= 2; hh //= 2
        else:
            sz = l0
    veri = b[p:p + l0]
    return dict(w=w, h=h, fmt=fmt, mip=mip), veri, p + sz


def a1r5g5b5(veri, w, h):
    v = np.frombuffer(veri, dtype='<u2').reshape(h, w).astype(np.uint32)
    r = ((v >> 10) & 31) * 255 // 31; g = ((v >> 5) & 31) * 255 // 31; bl = (v & 31) * 255 // 31
    return np.stack([r, g, bl], -1).astype(np.uint8)


def gtd_oku(yol):
    b = open(yol, 'rb').read(); o = 0
    idk, nl = struct.unpack_from('<ii', b, o); o += 8; ad = b[o:o + nl].decode('latin1'); o += nl
    N = struct.unpack_from('<i', b, o)[0]; o += 4
    md = np.frombuffer(b, dtype='<u4', count=N * N * 2, offset=o).reshape(-1, 2); o += N * N * 8
    P = (N - 1) // PATCH_TILE_SIZE; o += P * P * 8      # yama orta yükseklik + yarıçap
    o += N * N                                         # çimen özniteliği
    o += 260                                           # çimen dosya adı
    nt, ns = struct.unpack_from('<Ii', b, o); o += 8
    kaynak = [b[o + i * 260:o + (i + 1) * 260].split(b'\0')[0].decode('latin1') for i in range(ns)]; o += 260 * ns
    ciftler = [struct.unpack_from('<hh', b, o + i * 4) for i in range(nt)]; o += 4 * nt
    return dict(ad=ad, N=N, P=P, yukseklik=md[:, 0].copy().view(np.float32), bit=md[:, 1].copy(), kaynak=kaynak, ciftler=ciftler, son=o, ham=b)


def donustur(zones_dir, dtex_dir, harita, cikis, renk_kalite=88):
    g = gtd_oku(os.path.join(zones_dir, harita + '.gtd'))
    N, P = g['N'], g['P']
    os.makedirs(cikis, exist_ok=True)
    # 1) terrain.bin: Float32 yükseklik[N*N] + Uint32 bit[N*N] (dizin x*N+z — N3Terrain ile aynı)
    with open(os.path.join(cikis, 'terrain.bin'), 'wb') as f:
        f.write(g['yukseklik'].astype('<f4').tobytes()); f.write(g['bit'].astype('<u4').tobytes())
    # 2) tiles.bin: karo dokuları (DXT, seviye 0; mip'ler istemcide üretilir)
    gtt_cache, katman, bilgi0 = {}, [], None
    for si, ti in g['ciftler']:
        ad = os.path.basename(g['kaynak'][si].replace('\\', '/'))
        yol = next((os.path.join(dtex_dir, x) for x in os.listdir(dtex_dir) if x.lower() == ad.lower()), None)
        if yol is None: raise SystemExit(f'eksik karo dosyası: {ad}')
        if yol not in gtt_cache:
            b = open(yol, 'rb').read(); p, lst = 0, []
            while p < len(b):
                inf, v, p = doku_oku(b, p); lst.append((inf, v))
            gtt_cache[yol] = lst
        inf, v = gtt_cache[yol][ti]
        if bilgi0 is None: bilgi0 = inf
        if (inf['w'], inf['h'], inf['fmt']) != (bilgi0['w'], bilgi0['h'], bilgi0['fmt']): raise SystemExit(f'karo biçimi farklı: {ad}#{ti} {inf}')
        katman.append(v)
    if bilgi0 is None:   # zindanlar: karo dokusu yok, yalnız renk haritası → 1 katmanlı boş DXT1 (tileCount 0: hiç karo çizilmez)
        bilgi0 = dict(w=4, h=4, fmt=DXT1); katman = [bytes(8)]
    fmt = {DXT1: 'dxt1', DXT3: 'dxt3', DXT5: 'dxt5'}[bilgi0['fmt']]
    with open(os.path.join(cikis, 'tiles.bin'), 'wb') as f: f.write(b''.join(katman))
    L = len(katman) if g['ciftler'] else 0
    # 3) colormap: .tct — [x][z] sırasıyla COLORMAPTEX_SIZE'lık dokular → tek görüntü (sütun = x, satır = z)
    nc = (P * PATCH_PIXEL_SIZE) // COLORMAPTEX_SIZE
    b = open(os.path.join(zones_dir, harita + '.tct'), 'rb').read(); p = 0
    S = COLORMAPTEX_SIZE; img = np.zeros((nc * S, nc * S, 3), np.uint8)
    for x in range(nc):
        for z in range(nc):
            inf, v, p = doku_oku(b, p)
            if inf['fmt'] != A1R5G5B5: raise SystemExit(f"renk haritası biçimi: {inf}")
            t = a1r5g5b5(v, inf['w'], inf['h'])     # t[satır=v][sütun=u]
            img[z * S:(z + 1) * S, x * S:(x + 1) * S] = t[::-1]   # doku satırları z'ye göre ters
    Image.fromarray(img).save(os.path.join(cikis, 'colormap.jpg'), quality=renk_kalite)
    meta = dict(name=harita, size=N, tileSize=TILE_SIZE, worldSize=(N - 1) * TILE_SIZE, tileCount=L, images='jpg', colormapPx=nc * S,
                tileTex=dict(fmt=fmt, layers=len(katman), split=False, runtimeMips=True, levels=[[0, len(katman) * len(katman[0]), bilgi0['w'], bilgi0['h']]]),
                kaynak='ko1299-donusum')
    json.dump(meta, open(os.path.join(cikis, 'meta.json'), 'w'), separators=(',', ':'))
    return meta


if __name__ == '__main__':
    zd, dd, h, out = sys.argv[1:5]
    print(json.dumps(donustur(zd, dd, h, out)))


def su_donustur(zones_dir, data_dir, harita, cikis):
    """GTD sonu: ışık haritası sayısı (1299'da 0) + CN3River + CN3Pond → water.bin (köşe başına 11 dword, water.js) + meta.water."""
    import dxtcoz
    g = gtd_oku(os.path.join(zones_dir, harita + '.gtd')); b = g['ham']; o = g['son']
    nlm = struct.unpack_from('<i', b, o)[0]; o += 4
    for _ in range(nlm):   # ışık haritaları (1299 dosyalarında yok): sx, sz + doku
        o += 4; _, _, o = doku_oku(b, o)
    ponds, buf = [], bytearray()
    def ad_oku(o):
        n = struct.unpack_from('<i', b, o)[0]; o += 4
        return (b[o:o + n].split(b'\0')[0].decode('latin1') if n > 0 else ''), o + max(n, 0)
    nr = struct.unpack_from('<i', b, o)[0]; o += 4
    for _ in range(nr):
        vc = struct.unpack_from('<i', b, o)[0]; o += 4
        v = b[o:o + vc * 44]; o += vc * 44
        ic = struct.unpack_from('<i', b, o)[0]; o += 4
        tex, o = ad_oku(o)
        ponds.append(dict(off=len(buf), vc=vc, width=4, tex=tex)); buf.extend(v)
    if o + 4 <= len(b):
        npnd = struct.unpack_from('<i', b, o)[0]; o += 4
        for _ in range(max(npnd, 0)):
            vc = struct.unpack_from('<i', b, o)[0]; o += 4
            if vc <= 0: continue
            w = struct.unpack_from('<i', b, o)[0]; o += 4
            if w <= 1 or vc % w or o + 4 > len(b): break
            n = struct.unpack_from('<i', b, o)[0]
            if not (0 < n < 64): break
            tex, o = ad_oku(o)
            v = b[o:o + vc * 44]; o += vc * 44
            o += 4   # indeks sayısı
            ponds.append(dict(off=len(buf), vc=vc, width=w, tex=tex)); buf.extend(v)
    if not ponds: return None
    open(os.path.join(cikis, 'water.bin'), 'wb').write(buf)
    riv = os.path.join(data_dir, 'Misc', 'river')
    bul = lambda ad: next((os.path.join(riv, x) for x in os.listdir(riv) if x.lower() == ad.lower()), None)
    for p in ponds:   # dalga dokusu → PNG
        y = bul(p['tex']) if p['tex'] else None
        if y:
            png = os.path.splitext(os.path.basename(p['tex']))[0].lower() + '.png'
            if not os.path.exists(os.path.join(cikis, png)): dxtcoz.decode(y).save(os.path.join(cikis, png))
            p['tex'] = png
        else: p['tex'] = None
    kar = [dxtcoz.decode(bul(f'caust{i:02d}.dxt')).convert('RGBA') for i in range(32) if bul(f'caust{i:02d}.dxt')]
    caust = None
    if kar:
        w, h = kar[0].size; s = Image.new('RGBA', (w, h * len(kar)))
        for i, k in enumerate(kar): s.paste(k.resize((w, h)), (0, i * h))
        s.save(os.path.join(cikis, 'caustics.png')); caust = dict(frames=len(kar))
    return dict(ponds=ponds, caust=caust)
