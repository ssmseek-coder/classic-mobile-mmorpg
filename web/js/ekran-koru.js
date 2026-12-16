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
