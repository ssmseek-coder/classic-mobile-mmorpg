// KO görünümlü pencere: orijinal arayüz parçalarıyla çerçeve (assets/ui/gm/), altın başlık plakası, KO kapat düğmesi.
// Açılınca ekranın ortasına gelir; başlıktan tutulup ekranda istenen yere sürüklenir.
export function koWindow(el, { center = true } = {}) {
  el.classList.add('ko-gui');
  const place = () => {
    const r = el.getBoundingClientRect();
    el.style.left = Math.max(0, Math.round((innerWidth - r.width) / 2)) + 'px';
    el.style.top = Math.max(0, Math.round((innerHeight - r.height) / 2)) + 'px';
  };
  if (center) { el.style.visibility = 'hidden'; requestAnimationFrame(() => { place(); el.style.visibility = ''; }); }
  const bar = el.querySelector('.ay-baslik');
  if (!bar || bar.dataset.surukle) return el;
  bar.dataset.surukle = '1';
  bar.title = 'Sürükleyerek taşı';
  let d = null;
  bar.addEventListener('pointerdown', (e) => {
    if (e.button !== 0 || e.target.closest('button')) return;
    const r = el.getBoundingClientRect();
    d = { dx: e.clientX - r.left, dy: e.clientY - r.top, w: r.width, h: r.height };
    bar.setPointerCapture(e.pointerId); el.classList.add('suruklen'); e.preventDefault();
  });
  bar.addEventListener('pointermove', (e) => {
    if (!d) return;
    const x = Math.min(Math.max(-d.w + 80, e.clientX - d.dx), innerWidth - 80);
    const y = Math.min(Math.max(0, e.clientY - d.dy), innerHeight - 40);
    el.style.left = x + 'px'; el.style.top = y + 'px';
  });
  const end = () => { d = null; el.classList.remove('suruklen'); };
  bar.addEventListener('pointerup', end); bar.addEventListener('pointercancel', end);
  return el;
}
/** pencereyi öne getir (birden çok KO penceresi açıkken) */
let z = 20;
export function toFront(el) { el.style.zIndex = String(++z); }

/** Mobil ekranda KO penceresini güvenli alana sığdırır; ekran döndüğünde açık pencereleri yeniden yerleştirir. */
const mobilFitPencereler = new Set();
let mobilFitDinleyici = false;
export function mobilPencereSigdir(el, bosluk = 12) {
  if (!el) return;
  el._mobilFitBosluk = bosluk;
  mobilFitPencereler.add(el);
  if (!mobilFitDinleyici) {
    mobilFitDinleyici = true;
    const yenile = () => { for (const p of mobilFitPencereler) { if (!p.isConnected) { mobilFitPencereler.delete(p); continue; } mobilPencereSigdir(p, p._mobilFitBosluk); } };
    addEventListener('resize', yenile, { passive: true });
    window.visualViewport?.addEventListener('resize', yenile, { passive: true });
  }
  const uygula = () => {
    if (!el.isConnected || el.hidden) return;
    if (innerWidth > 900) {
      el.style.transform = '';
      el.style.transformOrigin = '';
      return;
    }
    const parent = el.parentElement;
    const zoom = (parseFloat(getComputedStyle(parent).zoom) || 1) * (parseFloat(getComputedStyle(document.documentElement).getPropertyValue('--ui')) || 1);
    const w = el.offsetWidth, h = el.offsetHeight;
    if (!w || !h) return;
    const vw = innerWidth / zoom, vh = innerHeight / zoom;
    const scale = Math.min(1, (vw - bosluk * 2 / zoom) / w, (vh - bosluk * 2 / zoom) / h);
    const s = Math.max(.25, scale);
    el.style.transformOrigin = 'top left';
    el.style.transform = `scale(${s})`;
    el.style.left = Math.max(bosluk / zoom, (vw - w * s) / 2) + 'px';
    el.style.top = Math.max(bosluk / zoom, (vh - h * s) / 2) + 'px';
  };
  requestAnimationFrame(uygula);
}
