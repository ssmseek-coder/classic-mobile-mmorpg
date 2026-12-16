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
  const buyuk = () => {
    const col = state.col; if (!col) return;
    const f = col.f; let say = 0, enB = 0; const liste = [];
    g.strokeStyle = '#40d0ff'; g.lineWidth = 1;
    for (let t = 0; t < f.length; t += 9) {
      const xs = [f[t], f[t + 3], f[t + 6]], zs = [f[t + 2], f[t + 5], f[t + 8]];
      const bx = Math.max(...xs) - Math.min(...xs), bz = Math.max(...zs) - Math.min(...zs), b = Math.max(bx, bz);
      if (b > 150) { say++; if (b > enB) enB = b; if (liste.length < 6) liste.push(`(${Math.round(Math.min(...xs))},${Math.round(Math.min(...zs))})+${Math.round(bx)}x${Math.round(bz)}`);
        g.beginPath(); g.moveTo(xs[0] / ADIM, zs[0] / ADIM); g.lineTo(xs[1] / ADIM, zs[1] / ADIM); g.lineTo(xs[2] / ADIM, zs[2] / ADIM); g.closePath(); g.stroke(); }
    }
    bilgi.textContent += ` · büyük üçgen (>150m, mavi çizgi): ${say}, en büyük ${Math.round(enB)}m ${liste.join(' ')}`;
  };
  let mobYuk = false;
  const mobCiz = async () => {
    if (mobYuk || !state.sb) return; mobYuk = true;
    const { data } = await state.sb.from('mob_instances').select('x,z,sid').eq('zone', state.zoneId || '').limit(5000);
    if (!data?.length) { bilgi.textContent += ' · mob verisi yok'; return; }
    let kotu = 0; const ornek = [];
    for (const m of data) {
      const i = Math.floor(m.x / ADIM), j = Math.floor(m.z / ADIM), v = veri[i * N + j] || 0;
      g.fillStyle = v ? '#ffffff' : '#39ff14'; g.fillRect(i - 1, j - 1, 3, 3);
      if (v) { kotu++; if (ornek.length < 5) ornek.push(`${Math.round(m.x)},${Math.round(m.z)}`); }
    }
    bilgi.textContent += ` · mob ${data.length}: yamaç/engel üstünde ${kotu} (beyaz), serbest yeşil. Örnek: ${ornek.join(' ')}`;
  };
  const benCiz = () => {
    try { buyuk(); } catch {}
    mobCiz().catch(() => {});
    const b = state.benKonum?.();
    if (b) { g.fillStyle = '#fff'; g.fillRect(b.x / ADIM - 2, b.z / ADIM - 2, 5, 5); }
  };
  cv.addEventListener('pointerdown', (e) => {
    const r = cv.getBoundingClientRect(), i = Math.floor((e.clientX - r.left) / r.width * N), j = Math.floor((e.clientY - r.top) / r.height * N);
    if (i < 0 || j < 0 || i >= N || j >= N) return;
    const v = veri[i * N + j], x = Math.round(i * ADIM + ADIM / 2), z = Math.round(j * ADIM + ADIM / 2);
    let det = '';
    const col = state.col;
    if (col) {
      const y0 = (state.heightAt(x, z) || 0) + 0.5, vur = [];
      const f = col.f;
      for (let t = 0; t < f.length / 9 && vur.length < 3; t++) {
        const o = t * 9;
        const xs = [f[o], f[o + 3], f[o + 6]], ys = [f[o + 1], f[o + 4], f[o + 7]], zs = [f[o + 2], f[o + 5], f[o + 8]];
        if (Math.max(...xs) < x - ADIM || Math.min(...xs) > x + ADIM || Math.max(...zs) < z - ADIM || Math.min(...zs) > z + ADIM) continue;
        const e1 = [xs[1] - xs[0], ys[1] - ys[0], zs[1] - zs[0]], e2 = [xs[2] - xs[0], ys[2] - ys[0], zs[2] - zs[0]];
        const nx = e1[1] * e2[2] - e1[2] * e2[1], ny = e1[2] * e2[0] - e1[0] * e2[2], nz = e1[0] * e2[1] - e1[1] * e2[0], l = Math.hypot(nx, ny, nz) || 1;
        if (Math.abs(ny / l) > 0.9) continue;
        vur.push(`#${t} boyut x${Math.round(Math.max(...xs) - Math.min(...xs))} z${Math.round(Math.max(...zs) - Math.min(...zs))} y ${Math.min(...ys).toFixed(0)}..${Math.max(...ys).toFixed(0)}`);
      }
      if (vur.length) det = '\n' + vur.join('\n');
    }
    alt.style.whiteSpace = 'pre-wrap';
    alt.textContent = `x=${x}, z=${z} · ${v === 0 ? 'serbest' : v === 1 ? 'dik arazi' : v === 2 ? 'nesne / duvar çarpışması' : 'dik arazi + çarpışma'} · yükseklik ${state.heightAt(x, z)?.toFixed?.(1)}${det}`;
  });
  adim();
}
