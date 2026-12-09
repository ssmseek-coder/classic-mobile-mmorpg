// Herkes için sabit tam ekran düğmesi (sağ üst köşe) + otomatik tam ekrana dönüş.
// Düğme giriş, sunucu / karakter seçimi ve oyun boyunca görünür. GM'in kendi şeridi (#ko-gm-ust) EKRANDA görünüyorsa düğme gizlenir.
// Otomatik dönüş: sekme değişince / ekran döndürülünce tam ekrandan çıkıldıysa, tarayıcı izin vermediği için ilk dokunuşta tekrar tam ekrana geçilir.
// Düğmeyle bilerek çıkılırsa zorlanmaz. Launcher OPTION → "pencere" (windowed) seçiliyse hiç zorlanmaz.
import { tamEkranDegis, tamEkranda } from './tablet.js';

const pencereMi = () => { try { return !!JSON.parse(localStorage.getItem('ko-launcher-secenek') || '{}').pencere; } catch { return false; } };

function tamEkranIste() {
  const e = document.documentElement;
  const r = e.requestFullscreen || e.webkitRequestFullscreen;
  try { if (r) return Promise.resolve(r.call(e, { navigationUI: 'hide' })).catch(() => e.classList.add('ko-css-tam-ekran')); } catch {}
  e.classList.add('ko-css-tam-ekran');   // tam ekran API'si olmayan iPhone Safari: CSS geri dönüşü
  return Promise.resolve();
}

export function tamEkranDugme() {
  if (document.getElementById('ko-tam-btn')) return;
  let elle = false, kurulu = false, donme = 0;

  const b = document.createElement('button');
  b.id = 'ko-tam-btn'; b.type = 'button'; b.title = 'Fullscreen'; b.setAttribute('aria-label', 'Fullscreen');
  b.innerHTML = '<svg viewBox="0 0 24 24"><path d="M4 9V4h5M20 9V4h-5M4 15v5h5M20 15v5h-5"/></svg>';
  const durum = () => {
    if (!b.isConnected && document.body) document.body.append(b);   // oyun başka bir öğeyi silerse geri ekle
    b.classList.toggle('acik', tamEkranda());
    const gm = document.getElementById('ko-gm-ust');
    b.style.display = gm && gm.getClientRects().length ? 'none' : '';   // GM şeridi gerçekten görünüyorsa çift düğme olmasın
  };
  b.addEventListener('pointerdown', (e) => e.stopPropagation());
  b.addEventListener('click', (e) => { e.stopPropagation(); if (tamEkranda()) elle = true; else elle = false; tamEkranDegis(); setTimeout(durum, 150); });

  // ilk dokunuşta tam ekrana dön (tarayıcılar tam ekranı yalnız kullanıcı dokunuşuyla açar)
  const donusKur = () => {
    if (kurulu || elle || pencereMi() || tamEkranda()) return;
    kurulu = true;
    const ac = () => {
      for (const ev of ['pointerup', 'touchend', 'mouseup']) removeEventListener(ev, ac, true);
      kurulu = false;
      if (!elle && !pencereMi() && !tamEkranda()) tamEkranIste();
      setTimeout(durum, 200);
    };
    for (const ev of ['pointerup', 'touchend', 'mouseup']) addEventListener(ev, ac, { capture: true, passive: true });
  };

  const fsDegisti = () => {
    durum();
    if (tamEkranda()) { elle = false; return; }
    // çıkış sekme gizliyken ya da ekran döndürüldükten hemen sonra olduysa zorla; bilerek yapılan çıkış (swipe / düğme) zorlanmaz
    if (document.visibilityState === 'hidden' || Date.now() - donme < 2000) donusKur();
  };
  for (const ev of ['fullscreenchange', 'webkitfullscreenchange']) document.addEventListener(ev, fsDegisti);
  document.addEventListener('visibilitychange', () => { durum(); if (document.visibilityState === 'visible') donusKur(); });
  addEventListener('pageshow', () => donusKur());
  addEventListener('focus', () => { if (!tamEkranda()) donusKur(); });
  addEventListener('orientationchange', () => { donme = Date.now(); setTimeout(() => { if (!tamEkranda()) donusKur(); }, 400); });
  setInterval(durum, 1500);
  durum();
  (document.body ? Promise.resolve() : new Promise((r) => addEventListener('DOMContentLoaded', r, { once: true }))).then(() => { document.body.append(b); durum(); });
}
