// Kar yağışı: bütün haritalara yağar. kiraz-yaprak.js gibi dünya 24 m'lik hücrelere bölünür; her hücrenin kar taneleri hücre koordinatından türeyen
// sabit değerlerle ve ortak saatle hesaplanır (karakter yürüse de kar onunla gelmez, olduğu yerde yağar). Yalnız oyuncunun çevresindeki 5×5 hücre çizilir.
// Taneler yumuşak yuvarlak sprite (Points), yavaş düşer, rüzgârla yana sallanır. Seçenekler → Efektler → Kar yağışı (fx.kar) kapatır.
import * as THREE from '../vendor/three.module.min.js';

const C = 24, CEVRE = 2, N = 46, YUK = 18;
const RUZGAR = [0.5, 0.25];

function rnd(cx, cz, i, k) {
  let h = Math.imul(cx | 0, 374761393) ^ Math.imul(cz | 0, 668265263) ^ Math.imul(i + 1, 2147483647) ^ Math.imul(k + 7, 1274126177);
  h = Math.imul(h ^ (h >>> 13), 1103515245); h ^= h >>> 16;
  return (h >>> 0) / 4294967296;
}

export function karKur({ scene, player, zemin = null, acik = () => true }) {
  const cv = document.createElement('canvas'); cv.width = cv.height = 32;
  const g = cv.getContext('2d'), gr = g.createRadialGradient(16, 16, 0, 16, 16, 16);
  gr.addColorStop(0, 'rgba(255,255,255,1)'); gr.addColorStop(0.45, 'rgba(255,255,255,.85)'); gr.addColorStop(1, 'rgba(255,255,255,0)');
  g.fillStyle = gr; g.fillRect(0, 0, 32, 32);
  const tex = new THREE.CanvasTexture(cv);
  const KAP = (2 * CEVRE + 1) ** 2 * N;
  const geo = new THREE.BufferGeometry(), poz = new Float32Array(KAP * 3);
  geo.setAttribute('position', new THREE.BufferAttribute(poz, 3).setUsage(THREE.DynamicDrawUsage));
  const mat = new THREE.PointsMaterial({ map: tex, size: 0.34, sizeAttenuation: true, transparent: true, depthWrite: false, opacity: 0.95, color: 0xffffff, fog: true });
  const pts = new THREE.Points(geo, mat); pts.frustumCulled = false; pts.renderOrder = 6; scene.add(pts);
  const hucre = new Map();
  const hucreAl = (cx, cz) => {
    const k = cx + ',' + cz; let h = hucre.get(k); if (h) return h;
    h = [];
    for (let i = 0; i < N; i++) {
      const R = (j) => rnd(cx, cz, i, j);
      const x = (cx + R(0)) * C, z = (cz + R(1)) * C, v = 0.9 + R(2) * 0.9, T = YUK / v;
      let y0 = null; try { y0 = zemin ? zemin(x, z) : null; } catch {}
      h.push({ x, z, y0: Number.isFinite(y0) ? y0 : null, v, T, faz: R(3) * T, sw: 0.3 + R(4) * 0.7, sf: 0.5 + R(5) * 1.2, ph: R(6) * 6.28 });
    }
    if (hucre.size > 400) hucre.clear();
    hucre.set(k, h); return h;
  };
  const adim = () => {
    (window.__koKareRaf || requestAnimationFrame)(adim);
    const ac = acik(); pts.visible = ac; if (!ac) return;
    const t = performance.now() / 1000, pp = player.position, pcx = Math.floor(pp.x / C), pcz = Math.floor(pp.z / C);
    let n = 0;
    for (let dx = -CEVRE; dx <= CEVRE; dx++) for (let dz = -CEVRE; dz <= CEVRE; dz++) for (const p of hucreAl(pcx + dx, pcz + dz)) {
      const yt = (t + p.faz) % p.T, sal = Math.sin(t * p.sf + p.ph) * p.sw;
      poz[n * 3] = p.x + RUZGAR[0] * yt + sal;
      poz[n * 3 + 1] = (p.y0 ?? pp.y) + YUK - 1 - p.v * yt;
      poz[n * 3 + 2] = p.z + RUZGAR[1] * yt + Math.cos(t * p.sf * 0.8 + p.ph) * p.sw * 0.6;
      n++;
    }
    geo.setDrawRange(0, n); geo.attributes.position.needsUpdate = true;
  };
  requestAnimationFrame(adim);
}
