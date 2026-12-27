// (7.11) GM tablet modu (GM paneli → Ayarlar → Tablet modu): dokunmatik ekranda oyunu klavye / fare olmadan yönetmek için.
//  - Sağ kenarda yüzen düğme şeridi: GM paneli · Sohbet / komut (ekran klavyesi açılır) · H menüsü · Esc · Arayüzü gizle
//  - Oyun ekranı: dokun = tıkla, tek parmak sürükle = kamera, basılı tut = sağ tık, iki parmak = yakınlaş / döndür; sol altta joystick, sağ altta Z / R
//  - <html class="ko-tablet">: büyük dokunma hedefleri, sayfa yakınlaştırma / kaydırma kapalı (client.css)
const ANAHTAR = 'ko-gm-tablet';
export const tabletAcik = () => { try { return localStorage.getItem(ANAHTAR) === '1'; } catch { return false; } };
// Telefon ve tabletlerde otomatik dokunmatik arayüz tespiti (GM ayarından bağımsız).
export const dokunmatik = () => {
  // iPadOS Safari bazı sürümlerde pointer: coarse bildirmiyor; gerçek dokunmatik
  // yeteneğini esas al, böylece otomatik mobil HUD masaüstü medya sorgusuna takılmaz.
  try { return navigator.maxTouchPoints > 0 || 'ontouchstart' in window; }
  catch { return false; }
};
let serit = null, jest = null, kumanda = null, hover = null, joyApi = null, mykoModul = null;

// ── Mobil kontrol konumları (Z/R ve skill bar) ──
// Konumlar ekran yönüne göre ayrı saklanır (dikeyde kaydedilen piksel konumu yatayda ekranın ortasına
// düşüyordu) ve yalnız oyuncu sürüklediğinde kaydedilir. Kayıt yoksa varsayılan yer, sohbet / mesaj
// kutularına, görev çubuğuna ve diğer kontrole çarpmayan en alttaki boş yer olarak hesaplanır.
function ekranYonu() { return innerWidth > innerHeight ? 'yatay' : 'dikey'; }
function konumOku(anahtar) {
  try {
    const p = JSON.parse(localStorage.getItem(anahtar + '-' + ekranYonu()) || 'null');
    return p && Number.isFinite(p.x) && Number.isFinite(p.y) ? p : null;
  } catch { return null; }
}
function konumYaz(anahtar, p) {
  try { localStorage.setItem(anahtar + '-' + ekranYonu(), JSON.stringify({ x: Math.round(p.x), y: Math.round(p.y) })); } catch {}
}
const MOBIL_ENGEL = '.ko-chat, .ko-info, .ko-task, .ko-hp, .ko-mini, #ko-atak, #ko-mobile-skills, #ko-k12-kume, .ko-cmd1299, .ko-sb1299';
function mobilEngeller(haric) {
  const out = [];
  for (const n of document.querySelectorAll(MOBIL_ENGEL)) {
    if (n === haric || haric.contains(n) || n.contains(haric) || n.closest('[hidden]')) continue;
    const cs = getComputedStyle(n);
    if (cs.display === 'none' || cs.visibility === 'hidden') continue;
    const r = n.getBoundingClientRect();
    if (r.width >= 4 && r.height >= 4) out.push(r);
  }
  return out;
}
// tercih 'sag': sağ kenardan sola doğru (Z/R) · 'orta': alt ortadan iki yana doğru (skill bar).
// Önce en alttaki satır denenir; yatayda kayarak sığıyorsa yukarı çıkılmaz.
function bosYerBul(el, w, h, a, tercih) {
  const E = mobilEngeller(el), m = 8, gen = a.right - a.left;
  const xler = [];
  if (tercih === 'sag') {
    for (let d = 0; d <= gen * 0.45; d += 10) xler.push(a.right - w - m - d);
  } else {
    const orta = a.left + (gen - w) / 2;
    xler.push(orta);
    for (let d = 10; d <= gen / 2; d += 10) xler.push(orta + d, orta - d);
  }
  const sigar = (x) => x >= a.left + 4 && x + w <= a.right - 4;
  const bos = (x, y) => sigar(x) && !E.some((r) => x < r.right && r.left < x + w && y < r.bottom && r.top < y + h);
  if (tercih === 'sag') {
    // Z/R başparmak altında kalsın: önce sağ kenarda yukarı (ekranın üst %25'ine kadar), sonra sola.
    const tavan = a.top + Math.max(28, (a.bottom - a.top) * 0.25);
    for (const x of xler) for (let y = a.bottom - h - m; y >= tavan; y -= 6) if (bos(x, y)) return { x, y };
  } else {
    // skill bar altta kalsın: her satırda önce yana kay, sığmazsa bir satır yukarı çık.
    for (let y = a.bottom - h - m; y >= a.top + 28; y -= 6) for (const x of xler) if (bos(x, y)) return { x, y };
  }
  return { x: Math.max(a.left + 4, xler[0]), y: a.bottom - h - m };
}
// left/top ver; ölçeklenmiş (transform) öğede görünen sol-üst köşe istenen yere gelsin diye farkı düzelt.
function mobilYerlestir(el, x, y, onemli = false) {
  const set = (k, v) => (onemli ? el.style.setProperty(k, v, 'important') : el.style.setProperty(k, v));
  set('left', x + 'px'); set('top', y + 'px'); set('right', 'auto'); set('bottom', 'auto');
  const r = el.getBoundingClientRect(), dx = x - r.left, dy = y - r.top;
  if (Math.abs(dx) > 0.5 || Math.abs(dy) > 0.5) { set('left', (x + dx) + 'px'); set('top', (y + dy) + 'px'); }
}


// Tam ekran API'si olmayan iOS Safari için görünür alanı kullanan CSS geri dönüşü.
export const tamEkranda = () => !!(document.fullscreenElement || document.webkitFullscreenElement || document.documentElement.classList.contains('ko-css-tam-ekran'));
// iPhone Safari web sayfasını gerçek tam ekran yapamaz (Fullscreen API yok): tek yol Ana Ekrana Ekle → uygulama olarak aç.
function anaEkranIpucu() {
  try {
    if (matchMedia('(display-mode: standalone)').matches || navigator.standalone) return;
    if (document.getElementById('ko-ana-ekran-ipucu')) return;
    const d = document.createElement('div'); d.id = 'ko-ana-ekran-ipucu';
    d.style.cssText = 'position:fixed;left:50%;top:max(12px,env(safe-area-inset-top));transform:translateX(-50%);z-index:2147483600;max-width:min(92vw,420px);padding:10px 14px;border:1px solid #c9a24a;border-radius:8px;background:rgba(10,9,7,.94);color:#f6e7bd;font:13px/1.45 Arial,sans-serif;text-align:center;box-shadow:0 4px 18px #000';
    d.textContent = 'iPhone Safari tam ekrana geçemez. Tam ekran için: Paylaş (kare ve ok) → Ana Ekrana Ekle → oyunu oradaki ASGARD simgesinden aç. (Dokunarak kapat)';
    d.addEventListener('click', () => d.remove()); document.body.append(d);
    setTimeout(() => d.remove(), 12000);
  } catch {}
}
export function tamEkranDegis() {
  const d = document, e = d.documentElement;
  try {
    if (tamEkranda()) {
      const exit = d.exitFullscreen || d.webkitExitFullscreen;
      if (exit) return Promise.resolve(exit.call(d)).catch(() => e.classList.remove('ko-css-tam-ekran'));
      e.classList.remove('ko-css-tam-ekran');
      return Promise.resolve();
    }
    const request = e.requestFullscreen || e.webkitRequestFullscreen;
    // (k333) Android: tam ekrana geçince yön yataya kilitlenir (iOS desteklemez; orada dikey uyarı örtüsü oyun.html #ko-yatay-zorla)
    if (request) return Promise.resolve(request.call(e, { navigationUI: 'hide' })).then(() => { try { if (document.documentElement.classList.contains('ko-mobil-cihaz')) screen.orientation?.lock?.('landscape')?.catch?.(() => {}); } catch {} }).catch(() => e.classList.add('ko-css-tam-ekran'));
    e.classList.add('ko-css-tam-ekran');
    anaEkranIpucu();
    return Promise.resolve();
  } catch {
    e.classList.add('ko-css-tam-ekran');
    return Promise.resolve();
  }
}

// Start'a basılınca tüm oyuncular için otomatik tam ekran (dokunuş / tıklama anında çağrılmalı: await'ten önce).
// Launcher OPTION → "pencere" (windowed) seçiliyse dokunmaz; zaten tam ekransa bir şey yapmaz.
export function otoTamEkran() {
  try {
    if (JSON.parse(localStorage.getItem('ko-launcher-secenek') || '{}').pencere) return;
  } catch {}
  if (tamEkranda()) return;
  tamEkranDegis();
}

// Dokunmatik kontroller tüm oyuncularda; GM düğme şeridi yalnız GM karakterinde görünür.
export function tabletUygula({ state, acik = tabletAcik(), gm = !!state?.ghost } = {}) {
  try { localStorage.setItem(ANAHTAR, acik ? '1' : '0'); } catch {}
  document.documentElement.classList.toggle('ko-tablet', acik);
  document.documentElement.classList.toggle('ko-dokunmatik', dokunmatik());
  // PWA hem yatay hem dikey kullanımı destekler; tablet modunda yön zorlaması gösterme.
  document.getElementById('ko-landscape-uyari')?.remove();
  const vp = document.querySelector('meta[name=viewport]');
  if (vp) vp.content = acik ? 'width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no,viewport-fit=cover' : 'width=device-width,initial-scale=1';
  // GM tablet şeridi ve büyük arayüz yalnız tablet modu açıkken görünür.
  if (acik && state) {
    state.camDist = Math.max(5, Math.min(24, Number(state.camDist) || 16));
    if (gm) seritKur(state); else { serit?.remove(); serit = null; }
  } else { serit?.remove(); serit = null; }
  // Dokunmatik oyun kontrolleri tablet modundan bağımsızdır: telefon/tablette joystick,
  // kamera jestleri, Z/R ve skill bar her zaman çalışır; tablet modu yalnız GM şeridini etkiler.
  if (state && dokunmatik()) {
    // (k324) KO 1299 HUD: telefonda yalnız joystick (kumandaKur) + kamera jestleri; beceri tekerleği (mobilBeceriKur) ve Myko HUD kurulmaz —
    //   beceriler 1299 kısayol çubuğundan, saldırı çift dokunuş / komut şeridindeki Attack düğmesi ile
    // (k327) telefon / tablet: dikey 1299 kısayol çubuğu yerine sağ altta yuvarlak beceri kümesi (8 yuva + sayfa, 2 iksir yuvası,
    //   büyük kılıç = R saldırı, boğa başı = en yakın canavarı seç, kask = en yakın oyuncuyu seç)
    jestKur(state); hoverKur(); kumandaKur(state); mobilUstSeritTemizle(); mobilBeceriKur(state); kume12Kur(state);
    import('./myko.js').then((m) => { mykoModul = m; m.mykoKaldir(); }).catch(() => {});
  } else {
    jest?.(); jest = null; hover?.(); hover = null; kume12Kaldir();
    mykoModul?.mykoKaldir();
    kumanda?.(); kumanda = null; mobilBeceriTemizle();
    if (state) state.joy = null;
  }
  dispatchEvent(new CustomEvent('ko-tablet', { detail: acik }));
}

function seritKur(state) {
  if (serit?.isConnected) return;
  serit = document.createElement('div'); serit.id = 'ko-tablet-serit';
  serit.innerHTML = [['gm', 'GM', 'GM paneli'], ['sohbet', '💬', 'Sohbet / GM komutu'], ['tam', '⛶', 'Tam ekran'], ['ui', '👁', 'Arayüzü gizle / göster']]
    .map(([k, t, ip]) => `<button data-k="${k}" title="${ip}">${t}</button>`).join('');
  serit.addEventListener('pointerdown', (e) => e.stopPropagation());
  serit.addEventListener('click', (e) => {
    const k = e.target.closest('[data-k]')?.dataset.k; if (!k) return;
    if (k === 'gm') return state?.gmWin?.toggle?.();
    if (k === 'sohbet') { const i = document.getElementById('sohbet-giris'); if (i) { i.closest('[hidden]')?.removeAttribute('hidden'); i.focus(); } return; }
    if (k === 'tam') return tamEkranDegis();
    if (k === 'ui') document.documentElement.classList.toggle('ko-tablet-ui-gizli');
  });
  document.body.append(serit);
}

// oyun tuvali dokunma jestleri (tablet modu):
//  - dokunuş = sol tık (yürü / NPC / mob / oyuncu seç), çift dokunuş = çift tık (moba saldır, NPC)
//  - tek parmakla basılı sürükleme = kamera yatay + dikey döner (karakter yürümez)
//  - kıpırdamadan basılı tutma (0,55 sn) = sağ tık (NPC / oyuncu menüsü, GM: kule / NPC düzenleme, sağ tık yeteneği)
//  - iki parmak: kıstır / aç = yakınlaş / uzaklaş, birlikte kaydır = döndür / eğ
function jestKur(state) {
  if (jest) return;
  const cv = document.getElementById('sahne'); if (!cv) return;
  const P = new Map(); let onceki = null, uzun = null, mod = null, sonTik = null, sonDokunus = 0;
  let J = null;   // joystick parmağı; kamera parmağından bağımsız tutulur
  const ozet = () => { const [a, b] = [...P.values()]; return { d: Math.hypot(a.x - b.x, a.y - b.y), x: (a.x + b.x) / 2, y: (a.y + b.y) / 2 }; };
  const uzunIptal = () => { clearTimeout(uzun); uzun = null; };
  const yakala = (e) => { try { cv.setPointerCapture(e.pointerId); } catch {} };
  const tikla = (button, x, y, pointerId = -1) => state.mobileInput?.click(x, y, button, pointerId);
  const indir = (e) => {
    if (e.pointerType !== 'touch') return;
    // Alan büyüsü çemberi açıkken: ekranın sol tarafındaki yeni dokunuş joystick olur (karakter yürümeye devam eder);
    // diğer dokunuşlar alanı parmakla seçmek için combat.js/alanSec'e bırakılır (burada durdurulmaz).
    // Sol tarafa sürüklemeden dokunulursa (kaldir) alan oraya bırakılır.
    if (document.body.classList.contains('alan-secim')) {
      if (!J && joyApi && e.clientX < innerWidth * 0.4) {
        e.stopImmediatePropagation(); e.preventDefault(); sonDokunus = performance.now();
        J = { id: e.pointerId, x0: e.clientX, y0: e.clientY, x: e.clientX, y: e.clientY, oyna: false };
        yakala(e); joyApi.bas(e.clientX, e.clientY);
      }
      return;
    }
    e.stopImmediatePropagation(); e.preventDefault(); sonDokunus = performance.now();
    // Sol başparmak joystick'i kullanırken sağ parmak bağımsız kamera kontrolü yapar.
    // Joystick parmağını kamera jestine dönüştürme; aksi halde hareket kesilir.
    if (J && e.pointerId !== J.id) {
      yakala(e);
      P.set(e.pointerId, { x: e.clientX, y: e.clientY, x0: e.clientX, y0: e.clientY, lx: e.clientX, ly: e.clientY }); state.kamHiz = 0;   // (k339) yeni dokunuş süzülmeyi hemen durdurur
      if (P.size >= 2) { uzunIptal(); mod = 'iki'; onceki = ozet(); }
      else {
        mod = null; uzunIptal();
        const id = e.pointerId, x = e.clientX, y = e.clientY;
        uzun = setTimeout(() => { uzun = null; if (P.size === 1 && P.has(id) && !mod) { mod = 'sag'; tikla(2, x, y, id); } }, 550);
      }
      return;
    }
    // Joystick ikinci parmakla da başlatılabilir: önce sağ tarafta kamera dokunuşu
    // başlamış olsa bile sol başparmak hareket kontrolünü devralabilsin.
    if (!J && joyApi && e.clientX < innerWidth * 0.4) {
      J = { id: e.pointerId, x0: e.clientX, y0: e.clientY, x: e.clientX, y: e.clientY, oyna: false };
      yakala(e); joyApi.bas(e.clientX, e.clientY); return;
    }
    yakala(e);
    P.set(e.pointerId, { x: e.clientX, y: e.clientY, x0: e.clientX, y0: e.clientY, lx: e.clientX, ly: e.clientY }); state.kamHiz = 0;   // (k339) yeni dokunuş süzülmeyi hemen durdurur
    if (P.size === 1) {
      mod = null; uzunIptal();
      const id = e.pointerId, x = e.clientX, y = e.clientY;
      uzun = setTimeout(() => { uzun = null; if (P.size === 1 && P.has(id) && !mod) { mod = 'sag'; tikla(2, x, y, id); navigator.vibrate?.(15); } }, 550);
    } else { uzunIptal(); mod = 'iki'; onceki = ozet(); }
  };
  const oynat = (e) => {
    if (J && e.pointerId === J.id) {
      e.stopImmediatePropagation(); e.preventDefault(); J.x = e.clientX; J.y = e.clientY;
      if (!J.oyna && Math.hypot(e.clientX - J.x0, e.clientY - J.y0) > 8) J.oyna = true;
      if (J.oyna) joyApi?.it(e.clientX, e.clientY);
      return;
    }
    const p = P.get(e.pointerId); if (!p) return;
    e.stopImmediatePropagation(); e.preventDefault();
    p.x = e.clientX; p.y = e.clientY;
    if (P.size >= 2 && onceki) {
      const s = ozet();
      if (onceki.d > 10 && s.d > 10) { state.camDist = Math.max(5, Math.min(24, state.camDist * (onceki.d / s.d))); try { localStorage.setItem('asgard-camera-distance', String(state.camDist)); } catch {} }
      state.camYaw += (s.x - onceki.x) * 0.006;
      state.camPitch = Math.max(0.05, Math.min(1.4, state.camPitch + (s.y - onceki.y) * 0.004));
      onceki = s; return;
    }
    if (!mod && Math.hypot(p.x - p.x0, p.y - p.y0) > 10) { mod = 'kamera'; uzunIptal(); }
    if (mod === 'kamera') {
      // (k339) parmak hızı (rad/sn, yumuşatılmış): bırakınca kısa süzülme için
      { const t = performance.now(), d = Math.max(4, t - (p.tm || t - 16)) / 1000, v = (p.x - p.lx) * 0.0065 / d; p.vYaw = p.vYaw == null ? v : p.vYaw * 0.6 + v * 0.4; p.tm = t; }
      state.camYaw += (p.x - p.lx) * 0.0065;
      state.camPitch = Math.max(0.05, Math.min(1.4, state.camPitch + (p.y - p.ly) * 0.0045));
    }
    p.lx = p.x; p.ly = p.y;
  };
  const kaldir = (e) => {
    if (J && e.pointerId === J.id) {
      e.stopImmediatePropagation(); const j = J; J = null; joyApi?.birak();
      if (!j.oyna && e.type === 'pointerup') {
        if (document.body.classList.contains('alan-secim') && state.alanSecim?.dokun) state.alanSecim.dokun(j.x0, j.y0);
        else tikla(0, j.x0, j.y0, e.pointerId);
      }
      return;
    }
    const p = P.get(e.pointerId); if (!p) return;
    e.stopImmediatePropagation(); P.delete(e.pointerId);
    // (k339) kamera kaydırması bırakıldı: parmak son 70 ms içinde hareket ediyorduysa kısa, kontrollü süzülme (main.js: ~0,25 sn'de söner)
    if (mod === 'kamera' && P.size === 0 && e.type === 'pointerup' && performance.now() - (p.tm || 0) < 70 && Math.abs(p.vYaw || 0) > 0.8) state.kamHiz = Math.max(-4, Math.min(4, p.vYaw));
    if (P.size === 1) { onceki = null; const q = [...P.values()][0]; q.lx = q.x; q.ly = q.y; mod = null; return; }
    if (P.size) return;
    uzunIptal(); onceki = null;
    if (mod === null && e.type === 'pointerup') {
      const t = performance.now(), cift = sonTik && t - sonTik.t < 380 && Math.hypot(p.x0 - sonTik.x, p.y0 - sonTik.y) < 32;
      tikla(0, p.x0, p.y0, e.pointerId);
      if (cift) { cv.dispatchEvent(new MouseEvent('dblclick', { bubbles: true, cancelable: true, clientX: p.x0, clientY: p.y0, button: 0, detail: 2 })); sonTik = null; }
      else sonTik = { t, x: p.x0, y: p.y0 };
    }
    mod = null;
  };
  const dbl = (e) => { if (e.isTrusted && performance.now() - sonDokunus < 800) e.stopImmediatePropagation(); };
  const disKaldir = (e) => { if (J?.id === e.pointerId || P.has(e.pointerId)) kaldir(e); };
  const temizle = () => { uzunIptal(); J = null; P.clear(); onceki = null; mod = null; joyApi?.birak(true); };
  const gorunurluk = () => { if (document.hidden) temizle(); };
  const ac = [['pointerdown', indir], ['pointermove', oynat], ['pointerup', kaldir], ['pointercancel', kaldir], ['lostpointercapture', kaldir], ['dblclick', dbl]];
  for (const [t, f] of ac) cv.addEventListener(t, f, true);
  addEventListener('pointerup', disKaldir); addEventListener('pointercancel', disKaldir);
  addEventListener('blur', temizle); addEventListener('pagehide', temizle); document.addEventListener('visibilitychange', gorunurluk);
  jest = () => { temizle(); for (const [t, f] of ac) cv.removeEventListener(t, f, true); removeEventListener('pointerup', disKaldir); removeEventListener('pointercancel', disKaldir); removeEventListener('blur', temizle); removeEventListener('pagehide', temizle); document.removeEventListener('visibilitychange', gorunurluk); };
}
// (7.11) sol altta joystick (kameraya göre yön: yukarı = kameradan ileri; main.js state.joy), sağ altta Z (en yakın hedef) ve R (vuruş)
function kumandaKur(state) {
  if (kumanda) return;
  const joy = document.createElement('div'); joy.id = 'ko-joy'; joy.innerHTML = '<i></i>';
  const tuslar = document.createElement('div'); tuslar.id = 'ko-atak';
  const POS_KEY = 'asgard-mobile-combat-position-v2', LOCK_KEY = 'asgard-mobile-combat-lock-v1';
  tuslar.innerHTML = '<div class="ko-atak-ust"><span class="ko-atak-tut" title="Z/R kontrollerini taşımak için sürükle">Z / R</span><button data-lock="1" aria-label="Z/R kilidini aç/kilitle" title="Z/R konum kilidi">🔒</button></div><button data-k="KeyZ" title="Hedef seç (Z)" aria-label="Hedef seç">Z</button><button data-k="KeyR" class="r" title="Saldır (R)" aria-label="Saldır">R</button>';
  const top = joy.firstChild; let mx = 0, my = 0;
  let moveState = null, locked = true;
  try { locked = localStorage.getItem(LOCK_KEY) !== '0'; } catch {}
  const lockBtn = tuslar.querySelector('[data-lock]');
  const handle = tuslar.querySelector('.ko-atak-tut');
  const lockYaz = () => { lockBtn.textContent = locked ? '🔒' : '🔓'; lockBtn.title = locked ? 'Z/R kilitli · taşımak için kilidi aç' : 'Z/R kilidi açık · tutamaktan sürükle'; tuslar.classList.toggle('suruklenebilir', !locked); };
  const ekran = () => { const vv = window.visualViewport; const left = Math.max(0, vv?.offsetLeft || 0), top = Math.max(0, vv?.offsetTop || 0); return { left, top, right: left + (vv?.width || innerWidth), bottom: top + (vv?.height || innerHeight) }; };
  // Bu ekran yönü için oyuncunun kaydettiği yer; yoksa sohbet / mesaj kutularına çarpmayan sağ alt boşluk.
  // Varsayılan yer kaydedilmez: ekran dönünce ya da HUD yerleşince yeniden hesaplanır.
  const konumla = (useSaved = true) => {
    if (moveState) return;
    const a = ekran(), r = tuslar.getBoundingClientRect(), w = r.width || 104, h = r.height || 214;
    const p = (useSaved && konumOku(POS_KEY)) || bosYerBul(tuslar, w, h, a, 'sag');
    const x = Math.max(a.left + 4, Math.min(a.right - w - 4, p.x));
    const y = Math.max(a.top + 28, Math.min(a.bottom - h - 4, p.y));
    mobilYerlestir(tuslar, x, y, true);
  };
  lockBtn.addEventListener('click', (e) => { e.stopPropagation(); locked = !locked; try { localStorage.setItem(LOCK_KEY, locked ? '1' : '0'); } catch {} lockYaz(); });
  const dragDown = (e) => {
    if (locked) return;
    e.preventDefault(); e.stopPropagation();
    const r = tuslar.getBoundingClientRect();
    moveState = { id: e.pointerId, x: e.clientX, y: e.clientY, left: r.left, top: r.top };
    try { handle.setPointerCapture(e.pointerId); } catch {}
  };
  const dragMove = (e) => {
    if (!moveState || moveState.id !== e.pointerId) return;
    e.preventDefault(); e.stopPropagation();
    const a = ekran(), r = tuslar.getBoundingClientRect();
    const x = Math.max(a.left + 4, Math.min(a.right - r.width - 4, moveState.left + e.clientX - moveState.x));
    const y = Math.max(a.top + 28, Math.min(a.bottom - r.height - 4, moveState.top + e.clientY - moveState.y));
    mobilYerlestir(tuslar, x, y, true);
  };
  const dragEnd = (e) => {
    if (!moveState || moveState.id !== e.pointerId) return;
    moveState = null; const r = tuslar.getBoundingClientRect();
    konumYaz(POS_KEY, { x: r.left, y: r.top });   // yalnız bu ekran yönü için
  };
  handle.addEventListener('pointerdown', dragDown); handle.addEventListener('pointermove', dragMove);
  handle.addEventListener('pointerup', dragEnd); handle.addEventListener('pointercancel', dragEnd); handle.addEventListener('lostpointercapture', dragEnd);
  lockYaz();
  const R = () => (joy.offsetWidth || 150) * 0.38;
  // iOS Safari bazen pointercancel/lostpointercapture göndermez; 2 sn hareketsiz kalırsa joystick kendi kendine bırakılır
  let _joyGuvenT = null;
  const joyGuvenReset = () => { clearTimeout(_joyGuvenT); _joyGuvenT = setTimeout(() => { if (state.joy && !state.joy.kilit) { state.joy = null; top.style.transform = ''; joy.classList.remove('aktif'); } }, 2000); };
  // ileri kilidi: çubuk tam ileri itilip bırakılırsa karakter yürümeye devam eder; 🔒 düğmesine dokununca / çubuğa tekrar basınca iptal
  let kilitAday = false, kilitli = false;
  const chip = document.createElement('div'); chip.id = 'ko-kilit'; chip.textContent = '\u{1F512} ' + 'STOP'; chip.hidden = true; document.body.appendChild(chip);
  const kilitKapat = () => { kilitli = false; kilitAday = false; chip.hidden = true; joy.classList.remove('kilit'); if (state.joy && state.joy.kilit) state.joy = null; top.style.transform = ''; joy.classList.remove('aktif'); };
  chip.addEventListener('pointerdown', (e) => { e.stopPropagation(); e.preventDefault(); kilitKapat(); navigator.vibrate?.(10); });
  setInterval(() => { if (kilitli && (state.otur || state.frozen || state.dead || state.hp === 0)) kilitKapat(); }, 400);
  const birak = (zorla) => {
    clearTimeout(_joyGuvenT); _joyGuvenT = null;
    if (zorla === true) return kilitKapat();
    if (kilitAday && !kilitli) {
      kilitli = true; state.joy = { x: 0, y: 1, kilit: true }; navigator.vibrate?.(25);
      const r = joy.getBoundingClientRect(); chip.style.left = (r.left + r.width / 2) + 'px'; chip.style.top = Math.max(60, r.top - 54) + 'px'; chip.hidden = false;
      top.style.transform = `translate(0px, ${-R()}px)`; joy.classList.add('kilit'); return;
    }
    if (kilitli) return;
    state.joy = null; top.style.transform = ''; joy.classList.remove('aktif');
  };
  joyApi = {
    bas(x, y) { if (kilitli) kilitKapat(); kilitAday = false; state.joyBasT = performance.now(); mx = x; my = y; joy.style.left = x + 'px'; joy.style.top = y + 'px'; top.style.transform = ''; joy.classList.add('aktif'); },
    it(x, y) {
      const dx = x - mx, dy = y - my, r = R(), L = Math.hypot(dx, dy), k = L > r ? r / L : 1;
      top.style.transform = `translate(${dx * k}px, ${dy * k}px)`;
      state.joy = L < r * 0.18 ? null : { x: dx * k / r, y: -dy * k / r };
      kilitAday = !!state.joy && state.joy.y > .9 && Math.abs(state.joy.x) < .4 && L > r * 1.05;   // yeterince ileri itildi
      joyGuvenReset();   // iOS: parmak hareketi varken sayacı yenile; hareket dursa 2 sn sonra otomatik bırak
    },
    birak,
  };
  const tus = e => {
    const btn = e.target.closest('[data-k]'); if (!btn) return;
    e.stopPropagation(); e.preventDefault();
    btn.classList.add('basili'); setTimeout(() => btn.classList.remove('basili'), 140);
    if (btn.dataset.k === 'KeyZ') state.combat?.selectNearestTarget?.();
    if (btn.dataset.k === 'KeyR') state.combat?.attack?.();
    navigator.vibrate?.(8);
  };
  tuslar.addEventListener('pointerdown', tus);
  tuslar.addEventListener('click', e => e.stopPropagation());
  const sigdir = () => konumla(true);
  document.body.append(joy, tuslar);
  requestAnimationFrame(() => konumla(true));
  addEventListener('resize', sigdir, { passive: true });
  addEventListener('orientationchange', sigdir, { passive: true });
  window.visualViewport?.addEventListener('resize', sigdir, { passive: true });
  window.visualViewport?.addEventListener('scroll', sigdir, { passive: true });
  kumanda = () => {
    birak(); removeEventListener('resize', sigdir); removeEventListener('orientationchange', sigdir);
    window.visualViewport?.removeEventListener('resize', sigdir); window.visualViewport?.removeEventListener('scroll', sigdir);
    handle.removeEventListener('pointerdown', dragDown); handle.removeEventListener('pointermove', dragMove);
    handle.removeEventListener('pointerup', dragEnd); handle.removeEventListener('pointercancel', dragEnd); handle.removeEventListener('lostpointercapture', dragEnd);
    joyApi = null; joy.remove(); tuslar.remove();
  };
}
// Mobil beceri yuvaları: mevcut .slot düğümlerini taşır; kisayol.js tıklama, atama ve bekleme davranışları korunur.
let mobilBeceriNobet = 0, mobilBeceri = null, mobilBeceriRestore = [], mobilBeceriPageListener = null, mobilBeceriTimer = null, mobilBeceriDragCleanup = null, mobilBeceriViewportCleanup = null, mobilUstObserver = null;
const MOBIL_BAR_POS = 'asgard-mobile-skillbar-position-v2', MOBIL_BAR_LOCK = 'asgard-mobile-skillbar-lock-v1';
function gorunenEkranAlani() {
  const vv = window.visualViewport;
  const left = Math.max(0, vv?.offsetLeft || 0), top = Math.max(0, vv?.offsetTop || 0);
  const width = Math.max(1, vv?.width || innerWidth), height = Math.max(1, vv?.height || innerHeight);
  return { left, top, right: left + width, bottom: top + height };
}
function mobilUstSeritTemizle() {
  let attempts = 0, pending = false;
  const temizle = () => {
    pending = false; attempts++;
    const aday = [...document.querySelectorAll('body *')].filter((el) => {
      if (el.children.length > 4 || el.closest('#ko-mobile-skills, #kohud, #hud')) return false;
      const t = (el.textContent || '').trim(); if (!/komobilpvp\.com|Knight Online mobil|USKO arayüzü/i.test(t)) return false;
      const r = el.getBoundingClientRect(); return r.top < 110 && r.height > 12 && r.height < 120 && r.width > innerWidth * .45;
    }).sort((a,b) => a.getBoundingClientRect().height - b.getBoundingClientRect().height);
    const el = aday[0];
    if (el) {
      el.style.setProperty('display', 'none', 'important'); el.setAttribute('data-asgard-brand-hidden', '1');
      mobilUstObserver?.disconnect(); mobilUstObserver = null; return;
    }
    if (attempts >= 40) { mobilUstObserver?.disconnect(); mobilUstObserver = null; }
  };
  const planla = () => { if (!pending) { pending = true; requestAnimationFrame(temizle); } };
  planla();
  if (!mobilUstObserver) { mobilUstObserver = new MutationObserver(planla); mobilUstObserver.observe(document.body, { childList:true, subtree:true, characterData:true }); }
}
function mobilBeceriTemizle() {
  clearTimeout(mobilBeceriTimer); mobilBeceriTimer = null; clearInterval(mobilBeceriNobet); mobilBeceriNobet = 0;
  mobilBeceriDragCleanup?.(); mobilBeceriDragCleanup = null; mobilBeceriViewportCleanup?.(); mobilBeceriViewportCleanup = null;
  if (mobilBeceriPageListener) removeEventListener('ko-kisayol-sayfa', mobilBeceriPageListener);
  mobilBeceriPageListener = null;
  // Yuvaları dock'a taşımadan önceki ebeveyn ve kardeş sırasına geri koy.
  for (const item of [...mobilBeceriRestore].reverse()) {
    const { slot, parent, next } = item;
    if (parent?.isConnected) parent.insertBefore(slot, next?.parentNode === parent ? next : null);
  }
  mobilBeceriRestore = [];
  mobilBeceri?.remove(); mobilBeceri = null;
  document.querySelectorAll('.ko-hotkey').forEach((el) => el.classList.remove('ko-mobile-hotkey-hidden'));
}
function mobilBeceriKur(state) {
  if (mobilBeceri?.isConnected) return;
  // KUI/orijinal HUD aynı kısayol yuvalarını birden fazla kapsayıcıda tutabilir.
  // Her numaradan tek gerçek düğüm seçilir; ilk düğüm kisayol.js'in kullandığı global seçiciyle aynı kalır.
  const bulunan = [...document.querySelectorAll('.slot[data-i]')];
  const tekil = new Map();
  for (const slot of bulunan) {
    const i = Number(slot.dataset.i);
    if (i >= 1 && i <= 10 && !tekil.has(i)) tekil.set(i, slot);
  }
  const slots = Array.from({ length: 10 }, (_, i) => tekil.get(i + 1));
  if (slots.some((slot) => !slot)) {
    clearTimeout(mobilBeceriTimer);
    mobilBeceriTimer = setTimeout(() => mobilBeceriKur(state), 250);
    return;
  }
  mobilBeceriTimer = null;
  mobilBeceriRestore = slots.map((slot) => ({ slot, parent: slot.parentNode, next: slot.nextSibling }));
  const dock = document.createElement('div'); dock.id = 'ko-mobile-skills';
  const pages = document.createElement('div'); pages.className = 'ko-mobile-pages';
  pages.innerHTML = '<button data-page="-1" aria-label="Önceki sayfa">‹</button><b>F1</b><button data-page="1" aria-label="Sonraki sayfa">›</button><span class="ko-mobile-drag-grip" title="Skill barı taşımak için sürükle">⠿</span><button data-lock="1" aria-label="Skill bar kilidini aç/kilitle" title="Skill bar kilidi">🔒</button>';
  const layout = document.createElement('div'); layout.className = 'ko-mobile-layout';
  const side = document.createElement('div'); side.className = 'ko-mobile-side';
  const grid = document.createElement('div'); grid.className = 'ko-mobile-skillgrid';
  // KO ekranındaki iki küçük 0 yuvası solda; 1–8 numaralı ana yuvalar 4x2 dizilir.
  // Referanstaki iki küçük sol yuva 9 ve 10; ana beceri alanı kesintisiz 1–8 sırasıdır.
  // Etiket gerçek kısayol tuşudur: 9. yuva "9", 10. yuva "0" (ikisine de "0" yazılıyordu).
  const diz = () => {
    // Dock dışındaki yuvanın geri dönüş yeri, şu anki ebeveynidir (KO kısayol çubuğu yuvayı geri almış olabilir).
    mobilBeceriRestore = slots.map((slot) => (dock.contains(slot) && mobilBeceriRestore.find((r) => r.slot === slot)) || { slot, parent: slot.parentNode, next: slot.nextSibling });
    [slots[8], slots[9]].forEach((slot) => { slot.classList.add('ko-mobile-orb'); const key = slot.querySelector('.tus'); if (key) key.textContent = String(Number(slot.dataset.i) % 10); side.append(slot); });
    slots.slice(0, 8).forEach((slot) => { slot.classList.remove('ko-mobile-orb'); const key = slot.querySelector('.tus'); if (key) key.textContent = String(Number(slot.dataset.i) % 10); grid.append(slot); });
    document.querySelectorAll('.ko-hotkey').forEach((el) => el.classList.add('ko-mobile-hotkey-hidden'));
  };
  diz();
  // Nöbetçi: KO arayüzü dock'tan sonra yüklenirse (az NPC'li haritalarda, ör. Luferson Castle) kendi kısayol
  // çubuğunu kurarken yuvaları geri alır ve görünür olur; mobil bar boş kalırdı. Yuvaları geri al, çubuğu gizle.
  clearInterval(mobilBeceriNobet);
  mobilBeceriNobet = setInterval(() => {
    if (!dock.isConnected) { clearInterval(mobilBeceriNobet); mobilBeceriNobet = 0; return; }
    const kacak = slots.some((slot) => !dock.contains(slot));
    const acikCubuk = [...document.querySelectorAll('.ko-hotkey')].some((el) => !el.classList.contains('ko-mobile-hotkey-hidden'));
    if (kacak || acikCubuk) diz();
  }, 400);
  layout.append(side, grid);
  dock.append(pages, layout); document.body.append(dock); mobilBeceri = dock;
   // Oyuncunun bu ekran yönü için sürükleyip bıraktığı yer (yoksa null → çarpmayan varsayılan yer hesaplanır).
   let stableYon = ekranYonu(), stablePos = konumOku(MOBIL_BAR_POS);
   let locked = true; try { locked = localStorage.getItem(MOBIL_BAR_LOCK) !== '0'; } catch {}
   const lockBtn = pages.querySelector('[data-lock]');
   const kilitYaz = () => { lockBtn.textContent = locked ? '🔒' : '🔓'; lockBtn.title = locked ? 'Skill bar kilitli · taşımak için aç' : 'Skill bar kilidi açık · taşımak için sürükle'; dock.classList.toggle('suruklenebilir', !locked); };
   if (stablePos) mobilYerlestir(dock, Math.max(4, Math.min(innerWidth - 80, stablePos.x)), Math.max(4, Math.min(innerHeight - 80, stablePos.y)));
   kilitYaz();
   lockBtn.addEventListener('click', (e) => { e.stopPropagation(); locked = !locked; try { localStorage.setItem(MOBIL_BAR_LOCK, locked ? '1' : '0'); } catch {} kilitYaz(); });
   let moveState = null;
   const dragDown = (e) => {
     if (locked || e.target.closest('button')) return;
     e.preventDefault(); e.stopPropagation(); const r = dock.getBoundingClientRect();
     moveState = { id:e.pointerId, x:e.clientX, y:e.clientY, left:r.left, top:r.top };
     try { pages.setPointerCapture(e.pointerId); } catch {}
   };
   const dragMove = (e) => {
     if (!moveState || e.pointerId !== moveState.id) return;
     e.preventDefault(); const r = dock.getBoundingClientRect();
     const x = Math.max(4, Math.min(innerWidth - r.width - 4, moveState.left + e.clientX - moveState.x));
     const y = Math.max(4, Math.min(innerHeight - r.height - 4, moveState.top + e.clientY - moveState.y));
     mobilYerlestir(dock, x, y);
   };
   const dragEnd = (e) => {
     if (!moveState || e.pointerId !== moveState.id) return;
     moveState = null; const r = dock.getBoundingClientRect();
     stablePos = { x: r.left, y: r.top }; stableYon = ekranYonu();
     konumYaz(MOBIL_BAR_POS, stablePos);   // yalnız bu ekran yönü için
   };
   pages.addEventListener('pointerdown', dragDown); pages.addEventListener('pointermove', dragMove); pages.addEventListener('pointerup', dragEnd); pages.addEventListener('pointercancel', dragEnd);
   mobilBeceriDragCleanup = () => { pages.removeEventListener('pointerdown', dragDown); pages.removeEventListener('pointermove', dragMove); pages.removeEventListener('pointerup', dragEnd); pages.removeEventListener('pointercancel', dragEnd); };
   const konumDuzelt = () => {
     if (!dock.isConnected || moveState) return;
     // Klavye açıldığında visualViewport küçülür; skill bar yalnız layout viewport'a göre değil,
     // gerçekten görünen güvenli alana göre sınırlandırılır (iOS Safari dahil).
     const alan = gorunenEkranAlani(), vv = window.visualViewport, r = dock.getBoundingClientRect();
     const metinAlaniOdakta = !!document.activeElement?.matches?.('input, textarea, [contenteditable="true"]');
     const klavyeAcik = !!vv && metinAlaniOdakta && vv.height < innerHeight * 0.85;
     // Ekran döndüyse o yönün kaydına geç. Klavye kapanınca geçici yukarı taşınmış konumu değil,
     // oyuncunun kaydettiği yeri ya da çarpmayan varsayılan yeri kullan (varsayılan kaydedilmez).
     const yon = ekranYonu();
     if (yon !== stableYon) { stableYon = yon; stablePos = konumOku(MOBIL_BAR_POS); }
     let kaynak = r;
     if (!klavyeAcik) {
       if (stablePos) kaynak = { left: stablePos.x, top: stablePos.y };
       else { const b = bosYerBul(dock, r.width, r.height, alan, 'orta'); kaynak = { left: b.x, top: b.y }; }
     }
     const x = Math.max(alan.left + 4, Math.min(Math.max(alan.left + 4, alan.right - r.width - 4), kaynak.left));
     const y = Math.max(alan.top + 4, Math.min(Math.max(alan.top + 4, alan.bottom - r.height - 4), kaynak.top));
     mobilYerlestir(dock, x, y);
   };
   const viewportDuzelt = () => requestAnimationFrame(konumDuzelt);
   addEventListener('resize', viewportDuzelt, { passive: true });
   addEventListener('orientationchange', viewportDuzelt, { passive: true });
   window.visualViewport?.addEventListener('resize', viewportDuzelt, { passive: true });
   window.visualViewport?.addEventListener('scroll', viewportDuzelt, { passive: true });
   mobilBeceriViewportCleanup = () => {
     removeEventListener('resize', viewportDuzelt);
     removeEventListener('orientationchange', viewportDuzelt);
     window.visualViewport?.removeEventListener('resize', viewportDuzelt);
     window.visualViewport?.removeEventListener('scroll', viewportDuzelt);
   };
   viewportDuzelt();
  let page = 1;
  const yaz = () => { pages.querySelector('b').textContent = (document.documentElement.classList.contains('ko-k12') ? '' : 'F') + page; };
  pages.addEventListener('click', (e) => {
    const d = Number(e.target.closest('[data-page]')?.dataset.page || 0); if (!d) return;
    page = ((page - 1 + d + 8) % 8) + 1;
    dispatchEvent(new CustomEvent('ko-kisayol-sayfa', { detail: page })); yaz();
  });
  mobilBeceriPageListener = (e) => { page = Math.max(1, Math.min(8, Number(e.detail) || 1)); yaz(); };
  addEventListener('ko-kisayol-sayfa', mobilBeceriPageListener);
   setTimeout(() => state?.kisayol?.ciz?.(), 500);
  // Orijinal çerçeve ve boş yerleşim mobilde görünmez; gerçek slot düğümleri bu panelde çalışmaya devam eder.
  document.querySelectorAll('.ko-hotkey').forEach((el) => { el.classList.add('ko-mobile-hotkey-hidden'); });
  yaz();
}

// (7.11) dokunmatikte "üzerine gelince" ipuçları (dükkân, depo, takas, pazar, görev ödülü vb. eşya bilgileri): dokunulan yere
//   fare hareketi gönderilir → ipucu açılır; başka yere dokununca kapanır. Çanta eşyaları envanter.js'te (dokun → bilgi).
function hoverKur() {
  if (hover) return;
  let bas = null;
  const indir = (e) => { if (e.pointerType === 'touch') bas = { x: e.clientX, y: e.clientY, id: e.pointerId }; };
  const kaldir = (e) => {
    if (e.pointerType !== 'touch' || !bas || bas.id !== e.pointerId) return;
    const b = bas; bas = null; if (Math.hypot(e.clientX - b.x, e.clientY - b.y) > 10) return;
    setTimeout(() => {
      const el = document.elementFromPoint(e.clientX, e.clientY); if (!el || el.id === 'sahne') return;
      if (el.closest('.inv-esya') && !el.closest('.ko-drop') || el.closest('#ko-tablet-serit, #ko-joy, #ko-atak')) return;
      const o = { pointerId: 9072, pointerType: 'mouse', isPrimary: true, clientX: e.clientX, clientY: e.clientY, bubbles: true, cancelable: true, buttons: 0 };
      el.dispatchEvent(new PointerEvent('pointerover', o)); el.dispatchEvent(new PointerEvent('pointermove', o));
      el.dispatchEvent(new MouseEvent('mouseover', o)); el.dispatchEvent(new MouseEvent('mousemove', o));
    }, 0);
  };
  addEventListener('pointerdown', indir, true); addEventListener('pointerup', kaldir, true);
  hover = () => { removeEventListener('pointerdown', indir, true); removeEventListener('pointerup', kaldir, true); };
}

// Joystik parmağı basılıyken (≥2 dokunuş) HUD düğmeleri bazen tıklama üretmiyor: dokunuş aynı öğede başlayıp biterse tıklamayı biz üretiriz
(() => {
  try {
    if (!window.matchMedia?.('(pointer: coarse)').matches) return;
    const SEL = '.kui-tik, .kui-btn, #ko-atak [data-k], #ko-tablet-serit button, #kohud button, #kohud [onclick]';
    const aktif = new Map(); let sonTik = 0;
    addEventListener('click', () => { sonTik = performance.now(); }, true);
    addEventListener('pointerdown', (e) => {
      if (e.pointerType !== 'touch') return;
      aktif.set(e.pointerId, { x: e.clientX, y: e.clientY, el: e.target?.closest?.(SEL) || null, coklu: aktif.size >= 1 });
    }, true);
    const bit = (e) => {
      const p = aktif.get(e.pointerId); aktif.delete(e.pointerId);
      if (!p || e.type !== 'pointerup' || !p.el || !p.coklu && aktif.size === 0) return;
      if (Math.hypot(e.clientX - p.x, e.clientY - p.y) > 14) return;
      const hedef = p.el, t0 = performance.now();
      setTimeout(() => { if (sonTik < t0 && hedef.isConnected) { try { hedef.click(); } catch {} } }, 70);
    };
    addEventListener('pointerup', bit, true); addEventListener('pointercancel', bit, true);
  } catch {}
})();

// ===== (k327) KO 1299 dokunmatik beceri kümesi =====
// mobilBeceriKur'un kurduğu gerçek yuva düğümleri (#ko-mobile-skills) bu kümeye alınır: 1–8 kılıcın çevresinde yay, 9–10 solda iksir küreleri.
// Görünüm client.css html.ko-k12 #ko-k12-kume. Kılıç = R (saldırı), boğa başı = en yakın canavar, kask = en yakın oyuncu.
const SVG_K12_KILIC = '<svg viewBox="0 0 64 64" aria-hidden="true"><g fill="#f4efe8" stroke="#4a0f0a" stroke-width="1.8" stroke-linejoin="round">'
  + '<g transform="rotate(45 32 32)"><path d="M32 2l5 6v31h-10V8z"/><path d="M19 39h26v5H19z"/><path d="M29 44h6v10h-6z"/><circle cx="32" cy="57.5" r="3.5"/></g>'
  + '<g transform="rotate(-45 32 32)"><path d="M32 2l5 6v31h-10V8z"/><path d="M19 39h26v5H19z"/><path d="M29 44h6v10h-6z"/><circle cx="32" cy="57.5" r="3.5"/></g></g></svg>';
const SVG_K12_KASK = '<svg viewBox="0 0 32 32" aria-hidden="true"><path fill="#f4f4f4" d="M16 3C9.5 3 6 8.2 6 14.5V27h5.2v-9.5h2.6V29h4.4V17.5h2.6V27H26V14.5C26 8.2 22.5 3 16 3z"/></svg>';
const SVG_K12_BOGA = '<svg viewBox="0 0 32 32" aria-hidden="true"><path fill="#f4f4f4" d="M3 5c0 5 2.5 8 6.5 8.6L9 16c0 6 3 11 7 12 4-1 7-6 7-12l-.5-2.4C26.5 13 29 10 29 5c-2 3-4.5 4.5-8 4.4C19.6 8.5 17.9 8 16 8s-3.6.5-5 1.4C7.5 9.5 5 8 3 5z"/>'
  + '<path fill="#2a2a2a" d="M11.5 16.5l3 1.5-3 1.2zM20.5 16.5l-3 1.5 3 1.2zM14 24h4l-2 1.6z"/></svg>';
let kume12 = 0;
function kume12Kaldir() {
  clearInterval(kume12); kume12 = 0;
  const k = document.getElementById('ko-k12-kume'); if (k) { k.id = 'ko-mobile-skills'; k.querySelectorAll('.k12-o').forEach((b) => b.remove()); }
  document.documentElement.classList.remove('ko-k12');
}
function kume12Kur(state) {
  if (kume12) return;
  const root = document.documentElement;
  const dugme = (ad, sinif, svg, etiket, f) => {
    const b = document.createElement('button'); b.type = 'button'; b.className = 'k12-o ' + sinif; b.dataset.k12 = ad; b.innerHTML = svg; b.title = etiket; b.setAttribute('aria-label', etiket);
    b.addEventListener('pointerdown', (e) => { e.stopPropagation(); e.preventDefault(); b.classList.add('basili'); setTimeout(() => b.classList.remove('basili'), 140); try { f(); } catch (er) { console.warn('küme', er); } navigator.vibrate?.(8); });
    b.addEventListener('click', (e) => { e.stopPropagation(); e.preventDefault(); }); b.addEventListener('contextmenu', (e) => e.preventDefault());
    return b;
  };
  const yerlestir = (k) => {
    const w = innerWidth, h = innerHeight, dikey = h > w;
    const ust = (sec) => { let t = h; for (const el of document.querySelectorAll(sec)) { if (!el.getClientRects().length || el.hidden) continue; const r = el.getBoundingClientRect(); if (r.height > 4 && r.width > 4) t = Math.min(t, r.top); } return t; };
    const cmd = ust('.ko-cmd1299 .ko-cmd1299-yari');
    // dikey: sohbet / bilgi kutusu tüm genişliği kaplıyor → küme onların üstünde; yatay: komut şeridinin hemen üstü
    // (k332) dikeyde sohbetin üstünde 4 satırlık bilgi akışı (#orta-yazi.yan) durur: küme onun da üstünde
    const sohbetUst = ust('.ko-chat'), akisDar = dikey && innerWidth - (document.querySelector('.ko-chat')?.getBoundingClientRect().right || 0) < 200;
    const taban = dikey ? Math.min(cmd, sohbetUst - (akisDar ? 74 : 0)) : cmd;
    root.style.setProperty('--k12-alt', Math.max(4, Math.round(h - taban + 4)) + 'px');
    const kk = Math.max(0.6, Math.min(1.05, Math.min(w, h) / (dikey ? 470 : 400)));
    root.style.setProperty('--k12-k', kk.toFixed(3));
    // (k337) çanta açıkken küme çantanın soluna kayar (ekrandan taşmadan), kapanınca yerine döner
    // solda yer yetmezse küme sığacak kadar küçülür (çantanın üstüne asla binmez)
    let sag = 0, solBos = Infinity;
    for (const inv of document.querySelectorAll('.ko-inv')) {
      if (inv.hidden || !inv.getClientRects().length || getComputedStyle(inv).visibility === 'hidden') continue;
      const r = inv.getBoundingClientRect(); if (r.width < 40 || r.height < 40) continue;
      sag = Math.max(sag, w - r.left + 6); solBos = Math.min(solBos, r.left - 6 - 4);
    }
    if (sag > 0 && 300 * kk > solBos) root.style.setProperty('--k12-k', Math.max(0.35, solBos / 300).toFixed(3));
    root.style.setProperty('--k12-sag', Math.max(0, Math.round(sag)) + 'px');
    void k;
  };
  const tik = () => {
    const k = document.getElementById('ko-mobile-skills') || document.getElementById('ko-k12-kume'); if (!k) return;
    if (k.id !== 'ko-k12-kume') { k.id = 'ko-k12-kume'; root.classList.add('ko-k12'); k.querySelector('.ko-mobile-pages b')?.replaceChildren(String((k.querySelector('.ko-mobile-pages b')?.textContent || '1').replace(/\D/g, '') || 1)); setTimeout(() => state?.kisayol?.ciz?.(), 300); }
    if (!k.querySelector('[data-k12="R"]')) k.append(
      dugme('oyuncu', 'k12-oyuncu', SVG_K12_KASK, 'Select nearest player', () => state?.enYakinOyuncuSec?.()),
      dugme('mob', 'k12-mob', SVG_K12_BOGA, 'Select nearest monster', () => state?.combat?.selectNearestTarget?.()),
      dugme('R', 'k12-r', SVG_K12_KILIC, 'Attack (R)', () => state?.combat?.attack?.()));
    document.querySelectorAll('.ko-hotkey').forEach((el) => el.classList.add('ko-mobile-hotkey-hidden'));
    yerlestir(k);
    // çanta açılıp kapanınca beklemeden yeniden yerleştir
    for (const inv of document.querySelectorAll('.ko-inv')) if (!inv._k12Izle) { inv._k12Izle = true; new MutationObserver(() => yerlestir(k)).observe(inv, { attributes: true, attributeFilter: ['hidden', 'style', 'class'] }); }
  };
  tik(); kume12 = setInterval(tik, 500);
}
