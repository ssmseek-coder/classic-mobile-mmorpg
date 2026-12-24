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

let elle = false;   // tam ekrandan düğmeyle bilerek çıkıldı → otomatik dönüş zorlamaz
// Düğmelerin ortak tıklaması (sağ üst düğme + oyun içi ARES / PREMIUM yanındaki FULLSCREEN düğmesi)
export function tamEkranTik() { elle = tamEkranda(); return tamEkranDegis(); }

export function tamEkranDugme() {
  if (document.getElementById('ko-tam-btn')) return;
  let donme = 0;
  // (k293) harita değişince sayfa yeniden yüklenir: tam ekrandaysa bayrak bırakılır, yeni sayfa açılır açılmaz tam ekran düzeni geri gelir
  //   (CSS tam ekran hemen; gerçek tam ekran API'si tarayıcı izni gerektirdiği için ilk dokunuşta)
  const kaydet = () => { try { if (tamEkranda() && !elle) sessionStorage.setItem('ko-tam-don', '1'); else sessionStorage.removeItem('ko-tam-don'); } catch {} };
  addEventListener('pagehide', kaydet); addEventListener('beforeunload', kaydet);
  try { if (sessionStorage.getItem('ko-tam-don') === '1' && !pencereMi()) document.documentElement.classList.add('ko-css-tam-ekran'); } catch {}

  const b = document.createElement('button');
  b.id = 'ko-tam-btn'; b.type = 'button'; b.title = 'Fullscreen'; b.setAttribute('aria-label', 'Fullscreen');
  b.innerHTML = '<svg viewBox="0 0 24 24"><path d="M4 9V4h5M20 9V4h-5M4 15v5h5M20 15v5h-5"/></svg>';
  // stil CSS dosyasına bağlı kalmasın (eski client.css önbellekteyse bile düğme görünsün)
  b.style.cssText = 'all:unset;box-sizing:border-box;position:fixed;top:max(10px,env(safe-area-inset-top));right:max(10px,env(safe-area-inset-right));z-index:2147483000;width:40px;height:40px;display:grid;place-items:center;border-radius:6px;background:rgba(10,8,6,.62);border:1px solid rgba(226,184,90,.55);color:#e8d9ae;cursor:pointer;opacity:.85;-webkit-tap-highlight-color:transparent;';
  const svg = b.firstElementChild; svg.style.cssText = 'width:20px;height:20px;fill:none;stroke:currentColor;stroke-width:2;stroke-linecap:round;stroke-linejoin:round;';
  const durum = () => {
    if (!b.isConnected && document.body) document.body.append(b);   // oyun başka bir öğeyi silerse geri ekle
    b.classList.toggle('acik', tamEkranda());
    const gm = document.getElementById('ko-gm-ust');
    b.style.display = gm && gm.getClientRects().length ? 'none' : 'grid';   // GM şeridi gerçekten görünüyorsa çift düğme olmasın
  };
  b.addEventListener('pointerdown', (e) => e.stopPropagation());
  b.addEventListener('click', (e) => { e.stopPropagation(); tamEkranTik(); setTimeout(durum, 150); });

  // ilk dokunuşta tam ekrana dön (tarayıcılar tam ekranı yalnız kullanıcı dokunuşuyla açar).
  // Dinleyici açılışta BİR KEZ ve herkesten önce (window, capture) kurulur: oyunun kendi dokunuş işleyicileri olayı durdursa da çalışır.
  const dokunus = () => {
    const api = !!(document.documentElement.requestFullscreen || document.documentElement.webkitRequestFullscreen);
    const gercek = !!(document.fullscreenElement || document.webkitFullscreenElement);
    if (elle || pencereMi() || (api ? gercek : tamEkranda()) || document.visibilityState !== 'visible') return;   // (k293) CSS geri dönüşü açık olsa da API varsa gerçek tam ekrana geç
    tamEkranIste();
    setTimeout(durum, 200);
  };
  for (const ev of ['touchend', 'pointerup', 'mouseup', 'click']) addEventListener(ev, dokunus, { capture: true, passive: true });
  const donusKur = () => {};   // eski çağrılar: dinleyici zaten kalıcı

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
  setInterval(() => { durum(); if (document.visibilityState === 'visible' && !tamEkranda()) donusKur(); }, 1500);   // oyuna girişte / başka nedenle çıkıldıysa ilk dokunuşta geri
  durum();
  (document.body ? Promise.resolve() : new Promise((r) => addEventListener('DOMContentLoaded', r, { once: true }))).then(() => { document.body.append(b); durum(); });
}
