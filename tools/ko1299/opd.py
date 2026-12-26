#!/usr/bin/env python3
"""KO 1299 .opd (CN3ShapeMgr) okuyucu — OpenKO Client/N3Base: N3ShapeMgr.cpp, N3Shape.cpp, N3Transform.cpp, N3SPart."""
import struct
import numpy as np

CELL_MAIN_SIZE, CELL_MAIN_DEVIDE = 16, 4


class R:
    def __init__(s, b, p=0): s.b, s.p = b, p
    def i(s): v = struct.unpack_from('<i', s.b, s.p)[0]; s.p += 4; return v
    def u(s): v = struct.unpack_from('<I', s.b, s.p)[0]; s.p += 4; return v
    def f(s, n=1):
        v = struct.unpack_from('<%df' % n, s.b, s.p); s.p += 4 * n; return v if n > 1 else v[0]
    def s(s):
        n = s.i()
        if n < 0 or n > 4096: raise ValueError(f'dize uzunluğu {n} @ {s.p - 4}')
        v = s.b[s.p:s.p + n].split(b'\0')[0].decode('latin1'); s.p += n; return v
    def skip(s, n): s.p += n


def anim_key(r):
    n = r.i()
    if n > 0:
        t = r.i(); r.f()                     # tür, örnekleme hızı
        r.skip(n * (16 if t == 1 else 12))   # 1: dörtlü (quaternion), diğer: vektör
    return n


def transform(r):
    ad = r.s(); pos = r.f(3); rot = r.f(4); scl = r.f(3)
    for _ in range(3): anim_key(r)
    return ad, pos, rot, scl


def material(r):
    d = r.f(4); a = r.f(4); sp = r.f(4); e = r.f(4); pw = r.f()
    op, a1, a2, flags, src, dst = struct.unpack_from('<6I', r.b, r.p); r.p += 24
    return dict(diffuse=d, ambient=a, flags=flags, src=src, dst=dst)


def oku(yol):
    b = open(yol, 'rb').read(); r = R(b)
    idk = r.i(); ad = r.b[r.p + 4:r.p + 4 + struct.unpack_from('<i', b, r.p)[0]].decode('latin1'); r.skip(4 + len(ad))
    W, L = r.f(), r.f(); nf = r.i()
    carp = np.frombuffer(b, dtype='<f4', count=nf * 9, offset=r.p).reshape(-1, 3).copy(); r.skip(nf * 36)
    nz = int(np.ceil(L / CELL_MAIN_SIZE)); nx = int(np.ceil(W / CELL_MAIN_SIZE))
    for z in range(nz):
        for x in range(nx):
            if not r.i(): continue
            sc = r.i(); r.skip(sc * 2)
            for _ in range(CELL_MAIN_DEVIDE * CELL_MAIN_DEVIDE):
                n = r.i(); r.skip(n * 12)
    sekiller = []
    n = r.i()
    for k in range(n):
        tip = r.u()
        sad, pos, rot, scl = transform(r)
        r.s(); r.s()                               # çarpışma / tırmanma mesh dosya adları
        parcalar = []
        for _ in range(r.i()):
            pivot = r.f(3); mesh = r.s(); mat = material(r)
            tn = r.i(); fps = r.f(); tex = [r.s() for _ in range(tn)]
            parcalar.append(dict(pivot=pivot, mesh=mesh, mat=mat, tex=tex, fps=fps))
        belong, ev_id, ev_tip, npc, npcs = struct.unpack_from('<5i', b, r.p); r.p += 20
        if tip & 0x2:   # OBJ_SHAPE_EXTRA (CN3ShapeExtra) — ek alan yok ise aynı
            pass
        sekiller.append(dict(ad=sad, tip=tip, pos=pos, rot=rot, scl=scl, parcalar=parcalar, ev=(ev_id, ev_tip, npc)))
    return dict(ad=ad, W=W, L=L, carpisma=carp, sekiller=sekiller, son=r.p, boyut=len(b))


if __name__ == '__main__':
    import sys, collections
    d = oku(sys.argv[1])
    print(d['ad'], d['W'], d['L'], 'çarpışma üçgen', len(d['carpisma']) // 3, 'şekil', len(d['sekiller']), 'son', d['son'], '/', d['boyut'])
    c = collections.Counter(p['mesh'] for s in d['sekiller'] for p in s['parcalar'])
    print('farklı mesh', len(c), c.most_common(5))
    print(d['sekiller'][0])
