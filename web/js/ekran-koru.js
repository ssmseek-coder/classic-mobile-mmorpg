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
    document.documentElement.classList.toggle('ko-ust', ust > 0 && st);
  } catch {}
}
const ustBaslat = () => { ustAyar(); setTimeout(ustAyar, 600); };
if (document.body) ustBaslat(); else addEventListener('DOMContentLoaded', ustBaslat);
addEventListener('resize', () => setTimeout(ustAyar, 120)); addEventListener('orientationchange', () => setTimeout(ustAyar, 400));

// Kendi kendini düzelten yerleşim: ana ekran uygulamasında (dikey) can paneli güvenli alanın üstünde kalıyorsa #kohud aşağı kaydırılır.
let kohudAyar = 0;
setInterval(() => {
  try {
    if (!calisanStandalone() || innerHeight <= innerWidth || yaziAcik()) return;
    const hp = document.querySelector('.ko-hp'), kh = document.getElementById('kohud'); if (!hp || !kh || hp.hidden || !hp.getClientRects().length) return;
    const ust = parseFloat(getComputedStyle(document.documentElement).getPropertyValue('--asgard-ust')) || 55;
    const fark = ust - hp.getBoundingClientRect().top;
    if (Math.abs(fark) < 2 || kohudAyar > 8) return;
    const z = parseFloat(getComputedStyle(kh).zoom) || 1; kohudAyar++;
    const simdi = parseFloat(kh.style.top) || 0;
    kh.style.setProperty('top', (simdi + fark / z) + 'px', 'important');
  } catch {}
}, 900);

// GEÇİCİ TANI (ana ekran uygulaması): ekranın ortasının altında küçük ölçüm satırı; dokununca kapanır
if (calisanStandalone()) setTimeout(() => {
  try {
    const d = document.createElement('div');
    d.style.cssText = 'position:fixed;left:6px;right:6px;top:30%;z-index:2147483600;background:rgba(0,0,0,.8);color:#9f9;font:11px/1.35 monospace;padding:6px;border:1px solid #9f9;white-space:pre-wrap;pointer-events:auto';
    d.addEventListener('click', () => d.remove()); document.body.append(d);
    const yaz = () => {
      const kh = document.getElementById('kohud'), hp = document.querySelector('.ko-hp'), vv = window.visualViewport, cs = (e) => (e ? getComputedStyle(e) : null);
      const pr = document.createElement('div'); pr.style.cssText = 'position:fixed;top:0;visibility:hidden;padding-top:env(safe-area-inset-top,0px)'; document.body.append(pr); const env = getComputedStyle(pr).paddingTop; pr.remove();
      d.textContent = `v=${document.querySelector('script[src*="main.js"]')?.src.split('?')[1] || '?'} cls=${document.documentElement.className.replace(/\s+/g, ',')}\nenv=${env} ust=${getComputedStyle(document.documentElement).getPropertyValue('--asgard-ust')} inner=${innerWidth}x${innerHeight} vv=${vv ? Math.round(vv.width) + 'x' + Math.round(vv.height) + ' off=' + Math.round(vv.offsetTop) : '-'}\nkohud: top=${kh?.style.top || '-'} css=${cs(kh)?.top} zoom=${cs(kh)?.zoom} rect.top=${kh ? Math.round(kh.getBoundingClientRect().top) : '-'}\nhp: ${hp ? 'rect.top=' + Math.round(hp.getBoundingClientRect().top) + ' left=' + Math.round(hp.getBoundingClientRect().left) + ' h=' + Math.round(hp.getBoundingClientRect().height) + ' hidden=' + hp.hidden : 'yok'}\n(kapatmak için dokun)`;
    };
    yaz(); setInterval(yaz, 1500);
  } catch {}
}, 5000);
