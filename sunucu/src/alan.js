// Alan filtresi (AOI): harita ızgaraya bölünür; oyuncu yalnız kendi ve komşu hücrelerdeki oyuncuları görür.
// Yük N² yerine N × (yakındakiler) büyür.
export const HUCRE = 64;

export class Izgara {
  constructor() { this.h = new Map(); this.yer = new Map(); }
  anahtar(x, z) { return Math.floor(x / HUCRE) + ',' + Math.floor(z / HUCRE); }
  koy(id, x, z) {
    const k = this.anahtar(x, z), eski = this.yer.get(id);
    if (eski === k) return false;
    if (eski) this.h.get(eski)?.delete(id);
    let s = this.h.get(k); if (!s) this.h.set(k, (s = new Set())); s.add(id);
    this.yer.set(id, k); return true;
  }
  sil(id) { const k = this.yer.get(id); if (k) { this.h.get(k)?.delete(id); this.yer.delete(id); } }
  // hücre anahtarının 3×3 komşu anahtarları
  komsu(k) { const [cx, cz] = k.split(',').map(Number), out = []; for (let i = -1; i <= 1; i++) for (let j = -1; j <= 1; j++) out.push((cx + i) + ',' + (cz + j)); return out; }
  // (x,z) çevresindeki 3×3 hücredeki kimlikler
  yakin(x, z) {
    const cx = Math.floor(x / HUCRE), cz = Math.floor(z / HUCRE), out = [];
    for (let i = -1; i <= 1; i++) for (let j = -1; j <= 1; j++) { const s = this.h.get((cx + i) + ',' + (cz + j)); if (s) for (const id of s) out.push(id); }
    return out;
  }
}
