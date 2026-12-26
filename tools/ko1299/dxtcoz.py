# KO .dxt (NTF3) → PNG. Biçimler: A4R4G4B4 (0x1a), DXT1/3/5, A8R8G8B8 (0x15), X8R8G8B8 (0x16), R5G6B5 (0x17), A1R5G5B5 (0x19)
import struct, sys
from PIL import Image
def dxt1_block(b, o, alpha_ok=True):
    c0, c1 = struct.unpack_from('<HH', b, o); bits = struct.unpack_from('<I', b, o+4)[0]
    def rgb(c): return ((c>>11&31)*255//31, (c>>5&63)*255//63, (c&31)*255//31)
    p0, p1 = rgb(c0), rgb(c1)
    if c0 > c1: cols = [p0+(255,), p1+(255,), tuple((2*a+b_)//3 for a,b_ in zip(p0,p1))+(255,), tuple((a+2*b_)//3 for a,b_ in zip(p0,p1))+(255,)]
    else: cols = [p0+(255,), p1+(255,), tuple((a+b_)//2 for a,b_ in zip(p0,p1))+(255,), (0,0,0,0 if alpha_ok else 255)]
    return [cols[(bits >> (2*i)) & 3] for i in range(16)]
def decode(path):
    b = open(path, 'rb').read()
    nl = struct.unpack_from('<i', b, 0)[0]; o = 4 + max(nl, 0)
    assert b[o:o+3] == b'NTF', b[o:o+4]
    w, h, fmt = struct.unpack_from('<iiI', b, o+4); o += 4 + 12 + 4   # NTF3, w, h, fmt, mip(4)
    img = Image.new('RGBA', (w, h)); px = img.load()
    if fmt in (0x31545844, 0x33545844, 0x35545844):
        for by in range(0, h, 4):
            for bx in range(0, w, 4):
                if fmt == 0x31545844: cs = dxt1_block(b, o); o += 8
                elif fmt == 0x33545844:
                    al = struct.unpack_from('<Q', b, o)[0]; cs = dxt1_block(b, o+8, False); o += 16
                    cs = [c[:3] + ((al >> (4*i) & 15) * 17,) for i, c in enumerate(cs)]
                else:
                    a0, a1 = b[o], b[o+1]; ab = int.from_bytes(b[o+2:o+8], 'little'); cs = dxt1_block(b, o+8, False); o += 16
                    al = [a0, a1] + ([((6-i)*a0 + (i+1)*a1)//7 for i in range(6)] if a0 > a1 else [((4-i)*a0 + (i+1)*a1)//5 for i in range(4)] + [0, 255])
                    cs = [c[:3] + (al[ab >> (3*i) & 7],) for i, c in enumerate(cs)]
                for i, c in enumerate(cs):
                    x, y = bx + i % 4, by + i // 4
                    if x < w and y < h: px[x, y] = c
    else:
        bpp = {0x1a: 2, 0x15: 4, 0x16: 4, 0x17: 2, 0x19: 2}[fmt]
        for y in range(h):
            for x in range(w):
                if bpp == 4:
                    v = struct.unpack_from('<I', b, o)[0]; o += 4
                    px[x, y] = (v>>16&255, v>>8&255, v&255, 255 if fmt == 0x16 else v>>24&255)
                else:
                    v = struct.unpack_from('<H', b, o)[0]; o += 2
                    if fmt == 0x1a: px[x, y] = ((v>>8&15)*17, (v>>4&15)*17, (v&15)*17, (v>>12&15)*17)
                    elif fmt == 0x17: px[x, y] = ((v>>11&31)*255//31, (v>>5&63)*255//63, (v&31)*255//31, 255)
                    else: px[x, y] = ((v>>10&31)*255//31, (v>>5&31)*255//31, (v&31)*255//31, 255 if v & 0x8000 else 0)
    return img
if __name__ == '__main__':
    decode(sys.argv[1]).save(sys.argv[2]); print(sys.argv[2])
