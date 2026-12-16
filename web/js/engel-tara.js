// Harita engel taraması (salt okunur): yüklü bölgenin eğim ve çarpışma verisini tarar; yürünemez yerleri renkli harita olarak gösterir.
//   kırmızı = 40° üstü dik arazi, turuncu = nesne / duvar çarpışması. Dokununca o noktanın koordinatı ve nedeni yazılır.
const ESIK = 0.6430;   // collision.js MAX_INCLINE_CLIMB ile aynı
export function engelTara(state) {
  if (!state?.heightAt || !state?.world) return;
  if (document.getElementById('ko-engel-tara')) return;
  const W = state.world, ADIM = 4, N = Math.ceil(W / ADIM);
  const kap = document.createElement('div'); kap.id = 'ko-engel-tara';
  kap.style.cssText = 'position:fixed;inset:0;z-index:2147483500;background:rgba(0,0,0,.94);display:flex;flex-direction:column;align-items:center;color:#fff;font:12px Arial,sans-serif;touch-action:none';
  const ust = document.createElement('div'); ust.style.cssText = 'padding:calc(env(safe-area-inset-top,0px) + 8px) 8px 6px;display:flex;gap:8px;align-items:center;width:100%;box-sizing:border-box';
  const bilgi = document.createElement('div'); bilgi.style.cssText = 'flex:1;line-height:1.3'; bilgi.textContent = 'Taranıyor… 0%';
  const kapat = document.createElement('button'); kapat.textContent = 'Kapat'; kapat.style.cssText = 'padding:8px 14px;font:700 13px Arial;border-radius:6px;border:1px solid #888;background:#222;color:#fff';
  kapat.onclick = () => { iptal = true; kap.remove(); };
  ust.append(bilgi, kapat);
  const cv = document.createElement('canvas'); cv.width = N; cv.height = N;
  const boy = Math.min(innerWidth - 8, innerHeight - 150); cv.style.cssText = `width:${boy}px;height:${boy}px;image-rendering:pixelated;border:1px solid #555;background:#111`;
  const alt = document.createElement('div'); alt.style.cssText = 'padding:8px;color:#ccc;text-align:center'; alt.textContent = 'Dokun: koordinat ve neden. Beyaz nokta = sen. Kırmızı: dik arazi · Turuncu: nesne / duvar';
  kap.append(ust, cv, alt); document.body.append(kap);
  const g = cv.getContext('2d'); g.fillStyle = '#1b2a1b'; g.fillRect(0, 0, N, N);
  const veri = new Uint8Array(N * N);   // 0 serbest, 1 dik arazi, 2 çarpışma, 3 ikisi
  let iptal = false, satir = 0, k1 = 0, k2 = 0;
  const adim = () => {
    if (iptal) return;
    const t0 = performance.now(), col = state.col;
    while (satir < N && performance.now() - t0 < 14) {
      const x = satir * ADIM + ADIM / 2;
      for (let j = 0; j < N; j++) {
        const z = j * ADIM + ADIM / 2; let v = 0;
        const y = state.heightAt(x, z); if (y == null || Number.isNaN(y)) continue;
        const nr = state.normalAt?.(x, z);
        if (nr && Math.hypot(nr.x, nr.z) > ESIK) v |= 1;
        if (col) {
          const y0 = y + 0.5;
          if (col.segment(x - ADIM / 2, y0, z, 1, 0, 0, ADIM) >= 0 || col.segment(x, y0, z - ADIM / 2, 0, 0, 1, ADIM) >= 0) v |= 2;
        }
        veri[satir * N + j] = v;
        if (v & 1) k1++; if (v & 2) k2++;
        if (v) { g.fillStyle = v === 1 ? '#ff3030' : v === 2 ? '#ffa020' : '#ff40ff'; g.fillRect(satir, j, 1, 1); }
      }
      satir++;
    }
    bilgi.textContent = satir < N ? `Taranıyor… ${Math.round(satir / N * 100)}%` : `Bitti · harita ${W}×${W} · dik arazi ${k1} hücre · çarpışma ${k2} hücre (hücre ${ADIM}×${ADIM})`;
    if (satir < N) setTimeout(adim, 0); else benCiz();
  };
  const benCiz = () => {
    const b = state.benKonum?.();
    if (b) { g.fillStyle = '#fff'; g.fillRect(b.x / ADIM - 2, b.z / ADIM - 2, 5, 5); }
  };
  cv.addEventListener('pointerdown', (e) => {
    const r = cv.getBoundingClientRect(), i = Math.floor((e.clientX - r.left) / r.width * N), j = Math.floor((e.clientY - r.top) / r.height * N);
    if (i < 0 || j < 0 || i >= N || j >= N) return;
    const v = veri[i * N + j], x = Math.round(i * ADIM + ADIM / 2), z = Math.round(j * ADIM + ADIM / 2);
    alt.textContent = `x=${x}, z=${z} · ${v === 0 ? 'serbest' : v === 1 ? 'dik arazi' : v === 2 ? 'nesne / duvar çarpışması' : 'dik arazi + çarpışma'} · yükseklik ${state.heightAt(x, z)?.toFixed?.(1)}`;
  });
  adim();
}
