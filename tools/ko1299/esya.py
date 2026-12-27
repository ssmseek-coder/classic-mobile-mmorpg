#!/usr/bin/env python3
"""KO 1299 eşya modelleri → oyunun esya biçimi (esya.json + p_<ad>.bin silah/kalkan, z_<ad>.bin zırh parçası; okuyucu character.js createPlug/createGearPart).
Silah: Item/*.n3cplug (CN3CPlugBase: eklem, konum, dönme matrisi, ölçek → m = S·R, konum·S) + n3pmesh + dxt.
Zırh: Item/A_BBBB_CC_D.n3cpart (CN3CPart, oyuncu iskeletine derili; bağ konumu vOrigin)."""
import os, sys, re, json, struct, time
import numpy as np
sys.path.insert(0, '/home/claude/openko-gh/OpenKO-blender')
sys.path.insert(0, os.path.dirname(__file__))
from openko_blender.formats import n3cpart
from zemin import doku_oku, DXT1, DXT3, DXT5
from nesne import dosya_bul, dxt1_alfa, pmesh_oku

AD = re.compile(r'^\d+_\d{4}_\d{2}_\d$')


class Yazici:
    def __init__(s): s.b = bytearray()
    def ekle(s, a, hiza=4):
        while len(s.b) % hiza: s.b.append(0)
        o = len(s.b); s.b.extend(a); return o


def doku(w, data, ad):
    ty = dosya_bul(data, ad) if ad else None
    if not ty: return None, False
    inf, v, _ = doku_oku(open(ty, 'rb').read(), 0)
    fmt = {DXT1: 'dxt1', DXT3: 'dxt3', DXT5: 'dxt5'}.get(inf['fmt'])
    if not fmt: return None, False
    return dict(fmt=fmt, split=False, w=inf['w'], h=inf['h'], rt=True, levels=[[w.ekle(v, 16), len(v), inf['w'], inf['h']]]), (fmt != 'dxt1' or dxt1_alfa(v))


def ad_oku(b, p):
    n = struct.unpack_from('<i', b, p)[0]; p += 4
    return b[p:p + max(n, 0)].decode('latin-1'), p + max(n, 0)


def plug(yol, data):
    b = open(yol, 'rb').read(); p = 0
    _, p = ad_oku(b, p)
    typ, joint = struct.unpack_from('<ii', b, p); p += 8
    pos = struct.unpack_from('<3f', b, p); p += 12
    rot = np.array(struct.unpack_from('<16f', b, p), dtype=np.float64).reshape(4, 4); p += 64
    sc = struct.unpack_from('<3f', b, p); p += 12
    p += 92   # malzeme
    mesh, p = ad_oku(b, p); tex, p = ad_oku(b, p)
    my = dosya_bul(data, mesh) if mesh else None
    if not my: return None
    v, n, uv, idx = pmesh_oku(my)
    if not len(idx): return None
    M = np.diag([sc[0], sc[1], sc[2], 1.0]) @ rot
    M[3, :3] = [pos[0] * sc[0], pos[1] * sc[1], pos[2] * sc[2]]; M[3, 3] = 1
    w = Yazici(); t, alfa = doku(w, data, tex)
    part = dict(vc=len(v), ic=len(idx), alpha=bool(alfa))
    if t: part['tex'] = t
    part['pos'] = w.ekle(v.astype('<f4').tobytes()); part['nrm'] = w.ekle(n.astype('<f4').tobytes())
    part['uv'] = w.ekle(uv.astype('<f4').tobytes()); part['idx'] = w.ekle(idx.astype('<u2').tobytes())
    return dict(type=typ, joint=joint, m=[round(float(x), 6) for x in M.reshape(-1)], parts=[part]), bytes(w.b)


def deri(yol, data):
    cp = n3cpart.load(yol)
    sk = next((s for s in cp.skins if s and s.face_count > 0), None)
    if not sk: return None
    pairs, pos, nrm, uv, si, sw, idx = {}, [], [], [], [], [], []
    for f in range(sk.face_count * 3):
        vi = sk.face_indices[f] & 0xFFFF; ui = (sk.uv_indices[f] & 0xFFFF) if sk.uv_count else -1
        k = (vi, ui)
        if k not in pairs:
            pairs[k] = len(pos); sv = sk.skin_vertices[vi]
            pos.append(tuple(sv.origin)); nrm.append(tuple(sk.vertices[vi][1])); uv.append((sk.uvs[ui][0], 1.0 - sk.uvs[ui][1]) if ui >= 0 else (0.0, 0.0))   # (k326) OpenKO-blender read_uv V'yi Blender için çeviriyor (1 - v); KO / D3D dokusu üstten başlar → geri çevrilir
            ji = [max(x, 0) for x in sv.joint_indices[:4]]; ww = list(sv.weights[:4])
            while len(ji) < 4: ji.append(0); ww.append(0.0)
            s = sum(ww) or 1.0; si.append(ji); sw.append([x / s for x in ww])
        idx.append(pairs[k])
    if len(pos) > 65535: return None
    w = Yazici(); t, alfa = doku(w, data, cp.tex_filename)
    part = dict(vc=len(pos), ic=len(idx), alpha=bool(alfa))
    if t: part['tex'] = t
    part['pos'] = w.ekle(np.array(pos, '<f4').tobytes()); part['nrm'] = w.ekle(np.array(nrm, '<f4').tobytes())
    part['uv'] = w.ekle(np.array(uv, '<f4').tobytes()); part['si'] = w.ekle(np.array(si, 'u1').tobytes())
    part['sw'] = w.ekle(np.array(sw, '<f4').tobytes()); part['idx'] = w.ekle(np.array(idx, '<u2').tobytes())
    return part, bytes(w.b)


def tumu(data, cikis):
    os.makedirs(cikis, exist_ok=True)
    idir = os.path.join(data, 'Item'); plugs, parts, sorun = {}, {}, {}
    for f in sorted(os.listdir(idir)):
        ad, uz = os.path.splitext(f); uz = uz.lower()
        if uz not in ('.n3cplug', '.n3cpart') or not AD.match(ad): continue
        try:
            r = plug(os.path.join(idir, f), data) if uz == '.n3cplug' else deri(os.path.join(idir, f), data)
        except Exception as ex:
            r = None; sorun[f] = f'{type(ex).__name__}: {ex}'
        if not r: sorun.setdefault(f, 'boş'); continue
        info, b = r
        open(os.path.join(cikis, ('p_' if uz == '.n3cplug' else 'z_') + ad + '.bin'), 'wb').write(b)
        (plugs if uz == '.n3cplug' else parts)[ad] = info
    json.dump(dict(version=1, stamp=int(time.time()), plugs=plugs, parts=parts), open(os.path.join(cikis, 'esya.json'), 'w'), separators=(',', ':'))
    return len(plugs), len(parts), sorun


if __name__ == '__main__':
    a, b, s = tumu(*sys.argv[1:3]); print('silah', a, 'zırh', b, 'sorun', len(s)); print(list(s.items())[:10])
