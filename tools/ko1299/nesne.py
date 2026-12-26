#!/usr/bin/env python3
"""KO 1299 harita objeleri (.opd + Object/*.n3pmesh + *.dxt) → oyunun objects/ biçimi (meta.json, mesh.bin, inst.bin, tex.N.bin, collision.bin).
İstemci okuyucusu: web/js/objects.js. Matrisler: CN3Transform::ReCalcMatrix (S·R·T), CN3SPart::ReCalcMatrix (T(pivot)·M_şekil), D3D satır vektörü."""
import os, sys, json, struct
import numpy as np
sys.path.insert(0, os.path.dirname(__file__))
import opd
from zemin import doku_oku, DXT1, DXT3, DXT5

PARCA = 8 * 1024 * 1024


def dosya_bul(kok, yol, cache={}):
    if not cache.get(kok):
        m = {}
        for d, _, fs in os.walk(kok):
            for f in fs: m[os.path.relpath(os.path.join(d, f), kok).replace('\\', '/').lower()] = os.path.join(d, f)
        cache[kok] = m
    return cache[kok].get(yol.replace('\\', '/').lower())


def pmesh_oku(yol):
    b = open(yol, 'rb').read(); p = 0
    nl = struct.unpack_from('<i', b, p)[0]; p += 4 + nl
    ncol, tic, mxv, mxi, mnv, mni = struct.unpack_from('<6i', b, p); p += 24
    v = np.frombuffer(b, dtype='<f4', count=mxv * 8, offset=p).reshape(-1, 8); p += mxv * 32   # pos3 normal3 uv2
    idx = np.frombuffer(b, dtype='<u2', count=mxi, offset=p).copy(); p += mxi * 2
    # (k317) dosyadaki indeksler EN DÜŞÜK ayrıntıda (CN3PMeshInstance en düşükten başlar, SplitOne ile açar). Tüm bölünmeleri
    #   uygula → tam ayrıntı; yoksa çökmüş köşelere bağlı üçgenler uzun sivri çizgiler olarak görünüyordu.
    if ncol > 0 and mni <= mxi:
        col = np.frombuffer(b, dtype='<i4', count=ncol * 6, offset=p).reshape(ncol, 6); p += ncol * 24
        ch = np.frombuffer(b, dtype='<i4', count=max(tic, 0), offset=p)
        ni, nv = mni, mnv
        for lose_i, nchg, lose_v, ic, _to, _b in col:
            ni += lose_i; nv += lose_v
            if ic < 0: ic = 0
            if nchg > 0: idx[ch[ic:ic + nchg]] = nv - 1
        n = min(ni, mxi)
    else:
        n = mni if ncol > 0 else mxi
    return v[:, 0:3].copy(), v[:, 3:6].copy(), v[:, 6:8].copy(), idx[:n - n % 3].copy()


def quat_mat(x, y, z, w):
    return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y + z * w), 2 * (x * z - y * w)],
                     [2 * (x * y - z * w), 1 - 2 * (x * x + z * z), 2 * (y * z + x * w)],
                     [2 * (x * z + y * w), 2 * (y * z - x * w), 1 - 2 * (x * x + y * y)]], np.float64)


def sekil_mat(s):
    M = np.eye(4); M[:3, :3] = np.diag(s['scl'])
    if s['rot'][3] != 0: M[:3, :3] = M[:3, :3] @ quat_mat(*s['rot'])
    M[3, :3] = s['pos']; return M


def dxt1_alfa(veri):
    a = np.frombuffer(veri, dtype='<u2').reshape(-1, 4)
    c0, c1 = a[:, 0], a[:, 1]
    idx = a[:, 2].astype(np.uint32) | (a[:, 3].astype(np.uint32) << 16)
    m = c0 <= c1
    if not m.any(): return False
    ii = idx[m]
    return bool(np.any([((ii >> (2 * k)) & 3) == 3 for k in range(16)]))


def donustur(opd_yol, data_kok, cikis):
    d = opd.oku(opd_yol)
    os.makedirs(cikis, exist_ok=True)
    meshes, mesh_ix = [], {}
    textures, tex_ix = [], {}
    meshbuf, texbuf = bytearray(), bytearray()
    groups = {}
    eksik = set(); parca_say = 0

    def mesh_al(ad):
        if ad in mesh_ix: return mesh_ix[ad]
        y = dosya_bul(data_kok, ad)
        if not y: eksik.add(ad); mesh_ix[ad] = None; return None
        pos, nor, uv, idx = pmesh_oku(y)
        if len(pos) == 0 or len(idx) == 0: mesh_ix[ad] = None; return None
        mn, mx = pos.min(0), pos.max(0); c = (mn + mx) / 2; h = np.maximum((mx - mn) / 2, 1e-4)
        q = np.clip(np.round((pos - c) / h * 32767), -32767, 32767).astype('<i2')
        nn = nor / np.maximum(np.linalg.norm(nor, axis=1, keepdims=True), 1e-9)
        n8 = np.clip(np.round(nn * 127), -127, 127).astype('i1')
        def hiza(k):
            while len(meshbuf) % k: meshbuf.append(0)
        hiza(4); p = len(meshbuf); meshbuf.extend(q.tobytes())
        hiza(4); nr = len(meshbuf); meshbuf.extend(n8.tobytes())
        hiza(4); u = len(meshbuf); meshbuf.extend(uv.astype('<f4').tobytes())
        hiza(4); i0 = len(meshbuf); meshbuf.extend(idx.astype('<u2').tobytes())
        meshes.append(dict(n=len(pos), p=p, nr=nr, u=u, i=[i0, len(idx)]))
        N = np.eye(4); N[:3, :3] = np.diag(h); N[3, :3] = c
        mesh_ix[ad] = (len(meshes) - 1, N); return mesh_ix[ad]

    def tex_al(ad):
        if ad in tex_ix: return tex_ix[ad]
        y = dosya_bul(data_kok, ad)
        if not y: eksik.add(ad); tex_ix[ad] = -1; return -1
        inf, v, _ = doku_oku(open(y, 'rb').read(), 0)
        fmt = {DXT1: 'dxt1', DXT3: 'dxt3', DXT5: 'dxt5'}.get(inf['fmt'])
        if fmt is None:   # sıkıştırılmamış doku: şimdilik atla (ileride RGBA→DXT)
            eksik.add(ad + f" (biçim {inf['fmt']})"); tex_ix[ad] = -1; return -1
        alfa = fmt != 'dxt1' or dxt1_alfa(v)
        off = len(texbuf); texbuf.extend(v)
        textures.append(dict(name=os.path.basename(ad.replace('\\', '/')).lower(), fmt=fmt, w=inf['w'], h=inf['h'], alpha=alfa, mips=True, top=[off, len(v)]))
        tex_ix[ad] = len(textures) - 1; return tex_ix[ad]

    for s in d['sekiller']:
        Ms = sekil_mat(s)
        for pr in s['parcalar']:
            m = mesh_al(pr['mesh']) if pr['mesh'] else None
            if m is None: continue
            mi, N = m
            ti = tex_al(pr['tex'][0]) if pr['tex'] else -1
            mat = pr['mat']
            P = np.eye(4); P[3, :3] = pr['pivot']
            inst = (N @ P @ Ms).astype('<f4')
            key = (mi, ti, mat['flags'], mat['src'], mat['dst'], tuple(round(x, 3) for x in mat['diffuse'][:3]))
            groups.setdefault(key, []).append(inst.reshape(-1))
            parca_say += 1
    instbuf = bytearray(); glist = []
    for (mi, ti, fl, src, dst, dif), lst in groups.items():
        off = len(instbuf); instbuf.extend(np.stack(lst).astype('<f4').tobytes())
        glist.append(dict(mesh=mi, tex=ti, flags=fl, src=src, dst=dst, diffuse=list(dif), inst=[off, len(lst)]))
    open(os.path.join(cikis, 'mesh.bin'), 'wb').write(meshbuf)
    open(os.path.join(cikis, 'inst.bin'), 'wb').write(instbuf)
    parts = [texbuf[i:i + PARCA] for i in range(0, len(texbuf), PARCA)] or [b'']
    for i, pt in enumerate(parts): open(os.path.join(cikis, f'tex.{i}.bin'), 'wb').write(pt)
    open(os.path.join(cikis, 'collision.bin'), 'wb').write(d['carpisma'].astype('<f4').tobytes())
    meta = dict(textures=textures, texParts=[len(p) for p in parts], meshes=meshes, groups=glist, parts=parca_say, shapes=len(d['sekiller']),
                collision=dict(fmt='f32', tris=len(d['carpisma']) // 3), kaynak='ko1299-donusum')
    json.dump(meta, open(os.path.join(cikis, 'meta.json'), 'w'), separators=(',', ':'))
    return dict(sekil=len(d['sekiller']), parca=parca_say, mesh=len(meshes), doku=len(textures), grup=len(glist), eksik=sorted(eksik)[:30], eksik_say=len(eksik),
                mb=round((len(meshbuf) + len(texbuf) + len(instbuf)) / 1e6, 1))


if __name__ == '__main__':
    print(json.dumps(donustur(*sys.argv[1:4]), ensure_ascii=False, indent=1))
