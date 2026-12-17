// iOS Safari / ana ekran uygulaması: ekran kayması, yakınlaşma ve taşma koruması.
// Çift dokunma / çimdik yakınlaştırması kapatılır; sayfa kaymışsa (visualViewport ofseti / ölçeği) kendiliğinden eski haline döner.
const meta = document.querySelector('meta[name="viewport"]');
const NORMAL = 'width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no,viewport-fit=cover';
try { if (meta) meta.setAttribute('content', NORMAL); } catch {}
for (const o of ['gesturestart', 'gesturechange', 'gestureend']) addEventListener(o, (e) => e.preventDefault(), { passive: false });
const yaziAcik = () => /INPUT|TEXTAREA|SELECT/.test(document.activeElement?.tagName || '');
let kilit = 0;
function duzelt() {
  const vv = window.visualViewport; if (!vv || yaziAcik()) return;
  const kaymis = vv.scale > 1.02 || Math.abs(vv.offsetLeft) > 1 || (Math.abs(vv.offsetTop) > 1 && vv.scale > 1.02);
  const tasma = document.documentElement.scrollWidth > innerWidth + 2 || document.documentElement.scrollLeft > 0 || document.body.scrollLeft > 0;
  if (!kaymis && !tasma) return;
  const t = Date.now(); if (t - kilit < 400) return; kilit = t;
  try { scrollTo(0, 0); document.documentElement.scrollLeft = 0; document.body.scrollLeft = 0; } catch {}
  if (vv.scale > 1.02 && meta) {   // yakınlaşmış: kısa süre ölçeği zorla 1'e çek
    meta.setAttribute('content', 'width=device-width,initial-scale=1,maximum-scale=1,minimum-scale=1,user-scalable=no,viewport-fit=cover');
    setTimeout(() => meta.setAttribute('content', NORMAL), 250);
  }
  try { dispatchEvent(new Event('resize')); } catch {}
}
window.visualViewport?.addEventListener('resize', duzelt, { passive: true });
window.visualViewport?.addEventListener('scroll', duzelt, { passive: true });
addEventListener('orientationchange', () => setTimeout(duzelt, 350));
addEventListener('pageshow', () => setTimeout(duzelt, 100));
document.addEventListener('visibilitychange', () => { if (!document.hidden) setTimeout(duzelt, 200); });
addEventListener('focusout', () => setTimeout(duzelt, 300));
setInterval(duzelt, 2500);

// Ana ekran uygulaması / tam ekran: HUD durum çubuğu ve Dynamic Island'ın altında kalsın.
// env(safe-area-inset-top) bazı durumlarda 0 dönüyor → gerçek değer ölçülür; ana ekran uygulamasında 0 ise iPhone için makul varsayılan (47 px) kullanılır.
const calisanStandalone = () => { try { return !!navigator.standalone || matchMedia('(display-mode: standalone)').matches || matchMedia('(display-mode: fullscreen)').matches; } catch { return false; } };
function ustAyar() {
  try {
    const p = document.createElement('div'); p.style.cssText = 'position:fixed;top:0;left:0;width:0;height:0;visibility:hidden;padding-top:env(safe-area-inset-top,0px)';
    document.body.append(p); const env = parseFloat(getComputedStyle(p).paddingTop) || 0; p.remove();
    const st = calisanStandalone();
    const ust = Math.round(env > 0 ? env : (st && innerHeight > innerWidth ? 55 : 0));
    document.documentElement.style.setProperty('--asgard-ust', ust + 'px');
    document.documentElement.classList.remove('ko-ust');   // (17.12) durum çubuğu 'black': iOS sayfayı zaten adanın altından başlatır
  } catch {}
}
const ustBaslat = () => { ustAyar(); setTimeout(ustAyar, 600); };
if (document.body) ustBaslat(); else addEventListener('DOMContentLoaded', ustBaslat);
addEventListener('resize', () => setTimeout(ustAyar, 120)); addEventListener('orientationchange', () => setTimeout(ustAyar, 400));

// Kendi kendini düzelten yerleşim: ana ekran uygulamasında (dikey) can paneli güvenli alanın üstünde kalıyorsa #kohud aşağı kaydırılır.
let kohudAyar = 0;
setInterval(() => {
  try {
    return;   // (17.12) kapalı: elle kaydırma ile durum çubuğu ayarı çakışıyordu
    const hp = document.querySelector('.ko-hp'), kh = document.getElementById('kohud'); if (!hp || !kh || hp.hidden || !hp.getClientRects().length) return;
    const ust = parseFloat(getComputedStyle(document.documentElement).getPropertyValue('--asgard-ust')) || 55;
    // iOS ana ekran uygulamasında ölçülen konum ile ekranda çizilen konum ~ güvenli alan kadar ayrışıyor (HUD adanın altında kalıyordu):
    // ek kaydırma varsayılan = güvenli alan; ?hudust=N ile elle ayarlanır (0 = ek yok), seçim hatırlanır
    let ek = 0;
    try { const q = new URLSearchParams(location.search).get('hudust'); if (q != null && q !== '') localStorage.setItem('ko-hudust', q); const k = localStorage.getItem('ko-hudust'); if (k != null && k !== '' && isFinite(Number(k))) ek = Number(k); } catch {}
    const fark = ust + ek - hp.getBoundingClientRect().top;
    if (Math.abs(fark) < 2 || kohudAyar > 8) return;
    const z = parseFloat(getComputedStyle(kh).zoom) || 1; kohudAyar++;
    const simdi = parseFloat(kh.style.top) || 0;
    kh.style.setProperty('top', (simdi + fark / z) + 'px', 'important');
  } catch {}
}, 900);

// ?hudtani=1: HUD kutularını renkli çerçeveyle gösterir (HP paneli lime, #kohud macenta, buton şeridi sarı) — konum teşhisi için
try {
  if (new URLSearchParams(location.search).get('hudtani') === '1') {
    const st = document.createElement('style');
    st.textContent = '#kohud{outline:3px solid #f0f !important;outline-offset:-3px}.ko-hp{outline:3px solid #0f0 !important;opacity:1 !important;visibility:visible !important;z-index:99999 !important}#ust-dugmeler{outline:3px solid #ff0 !important}';
    document.head.append(st);
  }
} catch {}

// Ana ekran uygulamasında adres çubuğu olmadığı için teşhis kısayolu: sol üst köşeye (60×60) 2 sn içinde 5 kez dokun → HUD çerçeveleri açılır / kapanır
try {
  let tk = [];
  addEventListener('pointerdown', (e) => {
    if (e.clientX > 60 || e.clientY > 60) return;
    const n = performance.now(); tk = tk.filter((x) => n - x < 2000); tk.push(n);
    if (tk.length >= 5) {
      tk = [];
      let st = document.getElementById('hud-tani-css');
      if (st) st.remove();
      else { st = document.createElement('style'); st.id = 'hud-tani-css'; st.textContent = '#kohud{outline:3px solid #f0f !important;outline-offset:-3px}.ko-hp{outline:3px solid #0f0 !important}#ust-dugmeler{outline:3px solid #ff0 !important}'; document.head.append(st); }
      try {
        const hp = document.querySelector('.ko-hp'); let d = document.getElementById('hud-tani-kutu');
        if (!d) { d = document.createElement('div'); d.id = 'hud-tani-kutu'; d.style.cssText = 'position:fixed;left:6px;right:6px;top:55%;z-index:2147483600;background:rgba(0,0,0,.85);color:#9f9;font:11px/1.3 monospace;padding:6px;white-space:pre-wrap;pointer-events:auto'; d.addEventListener('click', () => d.remove()); document.body.append(d); }
        const r = hp?.getBoundingClientRect(), c = hp ? getComputedStyle(hp) : null, kh = document.getElementById('kohud');
        const zinc = []; for (let e = hp; e && zinc.length < 6; e = e.parentElement) { const q = getComputedStyle(e); zinc.push(`${e.id || e.className.toString().slice(0, 14) || e.tagName} pos=${q.position} z=${q.zIndex} op=${q.opacity} vis=${q.visibility} ov=${q.overflow} tr=${q.transform === 'none' ? '-' : 'T'} top=${q.top}`); }
        const nokta = document.elementsFromPoint(100, (r?.top || 80) + 20).slice(0, 4).map((e) => e.id || e.className.toString().slice(0, 18) || e.tagName).join(' > ');
        d.textContent = `HP rect=${r ? [r.left, r.top, r.width, r.height].map(Math.round) : 'yok'} disp=${c?.display} op=${c?.opacity} vis=${c?.visibility} z=${c?.zIndex}\nkohud top=${kh && Math.round(kh.getBoundingClientRect().top)} h=${kh && Math.round(kh.getBoundingClientRect().height)}\nHP noktasinda: ${nokta}\n${zinc.join('\n')}\n(kapatmak icin dokun)`;
      } catch {}
    }
  }, { capture: true, passive: true });
} catch {}
