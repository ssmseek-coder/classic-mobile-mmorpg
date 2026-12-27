#!/usr/bin/env python3
"""KO 1299 NPC / canavar modelleri (NPC_Looks.tbl + Chr/*.n3joint, *.n3anim + Item/*.n3cpart, *.n3cskins, *.dxt) → oyunun NPC biçimi
(modeller.json + npc_<pid>.bin; okuyucu web/js/character.js loadRig). Biçim okuyucuları: OpenKO-blender (n3joint, n3anim, n3cpart)."""
import os, sys, csv, json, struct, time
import numpy as np
sys.path.insert(0, '/home/claude/openko-gh/OpenKO-blender')
sys.path.insert(0, os.path.dirname(__file__))
from openko_blender.formats import n3joint, n3anim, n3cpart
from zemin import doku_oku, DXT1, DXT3, DXT5
from nesne import dosya_bul, dxt1_alfa

# GameDef.h ANI_NPC_*: oyunun beklediği klip adları
KLIP = {0: 'breath', 1: 'walk', 2: 'run', 4: 'attack', 5: 'attack1', 6: 'struck', 9: 'guard', 10: 'dead', 12: 'talk', 16: 'spell'}


TAKMA = {
    # canavarlar
    1626: 1636, 2200: 3000, 2500: 2400, 4600: 1310, 4610: 1310, 4620: 1310, 4700: 4400, 4710: 5100, 5210: 5100,
    5500: 3900, 5501: 1701, 5502: 3800, 5503: 4400, 5504: 3000, 5505: 3500, 5506: 2600, 5507: 1102, 5508: 4800,
    # NPC'ler
    31100: 12200, 31200: 2040, 31300: 12100, 31400: 22200, 31600: 11610, 30400: 12000, 30500: 11100, 30600: 11000,
    30700: 22100, 30800: 2060, 30900: 13302, 19005: 13303, 28003: 2060, 28004: 11610, 28005: 21610, 28006: 11610,
    26001: 13104, 26002: 13104, 26003: 13108, 26004: 23201, 26005: 23202, 26007: 23201,
    32009: 25002, 32036: 25100, 32060: 11610, 32061: 11610, 32062: 11610, 32064: 11610,
    32065: 21610, 32066: 21610, 32067: 21610, 32068: 21610,
    5834: 5301, 5835: 5401, 5846: 30030, 5849: 1101, 5854: 25002, 5855: 25002,
    14005: 30030, 14439: 2040, 14440: 25002, 24440: 25002, 20004: 25002, 20005: 25002, 25240: 22100,
    30310: 5301, 30311: 5301, 30211: 5401,
}


def eklemler(kok):
    out = []
    def gez(j, parent):
        i = len(out); out.append((j, parent))
        for c in j.children: gez(c, i)
    gez(kok, -1); return out


def model(row, data):
    pid = int(row[0]); jf, af = row[2], row[3]; parcalar = [x for x in row[4:17] if x and x.strip()]
    jy, ay = dosya_bul(data, jf), dosya_bul(data, af)
    if not jy: return None, f'iskelet yok {jf}'
    buf = bytearray()
    def ekle(a, hiza=4):
        while len(buf) % hiza: buf.append(0)
        o = len(buf); buf.extend(a); return o
    J = eklemler(n3joint.load(jy)); joints = []
    for j, parent in J:
        e = dict(name=j.name, parent=parent, pos=list(j.pos), rot=list(j.rot), scale=list(j.scale))
        for ad, k, comp in (('kPos', j.key_pos, 3), ('kRot', j.key_rot, 4), ('kScale', j.key_scale, 3), ('kOrient', j.key_orient, 4)):
            if k.count > 0:
                d = np.array([tuple(x) for x in k.data[:k.count]], dtype='<f4').reshape(-1)
                e[ad] = dict(rate=k.sampling_rate, n=k.count, off=ekle(d.tobytes()))
        joints.append(e)
    clips = {}
    if ay:
        for i, a in enumerate(n3anim.load(ay).animations):
            if i in KLIP and a.frm_end > a.frm_start:
                clips[KLIP[i]] = dict(s=a.frm_start, e=a.frm_end, fps=a.frm_per_sec or 30, loop=KLIP[i] in ('breath', 'walk', 'run'),
                                      strike=a.frm_strike_0, blend=a.time_blend)
    if 'breath' not in clips:   # (k320) istemci her modelde 'breath' bekler (kule gibi animasyonsuz modeller)
        ilk = next(iter(clips.values()), None)
        clips['breath'] = dict(ilk, loop=True) if ilk else dict(s=0, e=1, fps=30, loop=True, strike=0, blend=0.2)
    parts = []; nj = len(joints)
    for pf in parcalar:
        py = dosya_bul(data, pf)
        if not py: continue
        try: cp = n3cpart.load(py)
        except Exception as ex: continue
        sk = next((s for s in cp.skins if s and s.face_count > 0), None)
        if not sk: continue
        # KO derisi: köşe başına konum/normal, yüz köşesi başına uv → (köşe, uv) çiftlerine aç
        pairs, pos, nrm, uv, si, sw, idx = {}, [], [], [], [], [], []
        for f in range(sk.face_count * 3):
            vi = sk.face_indices[f] & 0xFFFF; ui = (sk.uv_indices[f] & 0xFFFF) if sk.uv_count else -1
            k = (vi, ui)
            if k not in pairs:
                pairs[k] = len(pos)
                p, n = sk.vertices[vi]; pos.append(tuple(sk.skin_vertices[vi].origin)); nrm.append(tuple(n))   # CN3Chr::Tick: bağ konumu vOrigin
                uv.append((sk.uvs[ui][0], 1.0 - sk.uvs[ui][1]) if ui >= 0 else (0.0, 0.0))   # (k326) OpenKO-blender read_uv V'yi Blender için çeviriyor (1 - v); KO / D3D dokusu üstten başlar → geri çevrilir
                sv = sk.skin_vertices[vi]; ji = [min(max(x, 0), nj - 1) for x in sv.joint_indices[:4]]; w = list(sv.weights[:4])
                while len(ji) < 4: ji.append(0); w.append(0.0)
                s = sum(w) or 1.0; si.append(ji); sw.append([x / s for x in w])
            idx.append(pairs[k])
        if len(pos) > 65535: continue
        part = dict(part=os.path.basename(pf.replace('\\', '/')).lower(), alpha=False, diffuse=[1, 1, 1, 1], vc=len(pos), ic=len(idx))
        ty = dosya_bul(data, cp.tex_filename) if cp.tex_filename else None
        if ty:
            inf, v, _ = doku_oku(open(ty, 'rb').read(), 0)
            fmt = {DXT1: 'dxt1', DXT3: 'dxt3', DXT5: 'dxt5'}.get(inf['fmt'])
            if fmt:
                part['tex'] = dict(fmt=fmt, split=False, w=inf['w'], h=inf['h'], rt=True, levels=[[ekle(v, 16), len(v), inf['w'], inf['h']]])
                part['alpha'] = fmt != 'dxt1' or dxt1_alfa(v)
        part['pos'] = ekle(np.array(pos, '<f4').tobytes()); part['nrm'] = ekle(np.array(nrm, '<f4').tobytes())
        part['uv'] = ekle(np.array(uv, '<f4').tobytes()); part['si'] = ekle(np.array(si, 'u1').tobytes())
        part['sw'] = ekle(np.array(sw, '<f4').tobytes()); part['idx'] = ekle(np.array(idx, '<u2').tobytes())
        parts.append(part)
    if not parts: return None, 'parça yok'
    return (pid, dict(joints=joints, clips=clips, parts=parts), bytes(buf)), None


def tumu(csv_yol, data, cikis):
    os.makedirs(cikis, exist_ok=True)
    rows = list(csv.reader(open(csv_yol, encoding='utf-8')))[1:]
    models, sorun = {}, {}
    for row in rows:
        try:
            r, hata = model(row, data)
        except Exception as ex:
            r, hata = None, f'{type(ex).__name__}: {ex}'
        if not r: sorun[row[0]] = hata; continue
        pid, m, b = r
        open(os.path.join(cikis, f'npc_{pid}.bin'), 'wb').write(b); models[f'npc_{pid}'] = m
    # 1299 verisinde olmayan (sonraki sürüm) canlı NPC/canavar modelleri → en yakın 1299 görünümü (aynı .bin paylaşılır)
    for yeni, eski in TAKMA.items():
        k, e = f'npc_{yeni}', f'npc_{eski}'
        if k not in models and e in models: models[k] = dict(models[e], bin=e)
    json.dump(dict(version=1, stamp=int(time.time()), models=models), open(os.path.join(cikis, 'modeller.json'), 'w'), separators=(',', ':'))
    return len(models), sorun


if __name__ == '__main__':
    n, s = tumu(*sys.argv[1:4]); print('model', n, 'sorun', len(s)); print(list(s.items())[:15])
