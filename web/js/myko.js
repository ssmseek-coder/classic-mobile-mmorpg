// Myko tarzı mobil HUD (yalnız dokunmatik cihazlar): sağ altta büyük saldırı düğmesi + yay dizilimli yetenek yuvaları + adetli kutular,
// üstte M / P / C düğmeleri, altta yazılı düğme çubuğu. Oyun mantığına dokunmaz: var olan hud / kisayol / combat işlevlerini çağırır.
//   Açma: 1299 dünyasında (?sunucu=98) varsayılan açık · ana dünyada ?hud=myko ile açılır (hatırlanır) · ?hud=klasik ile kapanır (hatırlanır).
//   Görünüm: myko.css (html.ko-myko). Yetenek yuvaları tablet.js'in kurduğu kümedeki gerçek .slot düğümleridir.
import { DUNYA_98 } from './config.js';
import { hud } from './hud.js';

const ANAHTAR = 'ko-hud';
const KUME = 'ko-myko-kume', ESKI_KUME = 'ko-mobile-skills';
const SERIT_K = .8;   // client.css: dokunmatikte #ust-dugmeler scale(.8)

export function mykoAcik() {
  let q = null; try { q = new URLSearchParams(location.search).get('hud'); } catch {}
  try {
    if (q === 'myko' || q === 'klasik') localStorage.setItem(ANAHTAR, q);
    const v = localStorage.getItem(ANAHTAR);
    if (v === 'myko') return true;
    if (v === 'klasik') return false;
  } catch { if (q === 'myko') return true; if (q === 'klasik') return false; }
  return DUNYA_98;
}

const SVG_KILIC = '<svg viewBox="0 0 64 64" aria-hidden="true"><defs>'
  + '<linearGradient id="mk-b" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="#97a3ab"/><stop offset=".5" stop-color="#f6f9fb"/><stop offset="1" stop-color="#8a969e"/></linearGradient>'
  + '<linearGradient id="mk-g" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#ffe9a6"/><stop offset="1" stop-color="#b9842a"/></linearGradient>'
  + '<g id="mk-kilic"><path d="M32 4L36.2 11V38H27.8V11Z" fill="url(#mk-b)" stroke="#1b1208" stroke-width="1.1" stroke-linejoin="round"/>'
  + '<path d="M32 7V37" stroke="#7d8a93" stroke-width=".8"/>'
  + '<rect x="21" y="38" width="22" height="4.6" rx="2.2" fill="url(#mk-g)" stroke="#2a1706" stroke-width="1"/>'
  + '<rect x="29.2" y="42.6" width="5.6" height="10" rx="1.6" fill="#7a4418" stroke="#2a1706" stroke-width="1"/>'
  + '<circle cx="32" cy="56" r="3.4" fill="url(#mk-g)" stroke="#2a1706" stroke-width="1"/></g></defs>'
  + '<use href="#mk-kilic" transform="rotate(45 32 32)"/><use href="#mk-kilic" transform="rotate(-45 32 32)"/></svg>';
const SVG_HEDEF = '<svg viewBox="0 0 32 32" aria-hidden="true"><circle cx="16" cy="16" r="8.5" fill="none" stroke="#e6f0ff" stroke-width="2"/>'
  + '<circle cx="16" cy="16" r="2" fill="#e6f0ff"/><path d="M16 2v7M16 23v7M2 16h7M23 16h7" stroke="#e6f0ff" stroke-width="2" stroke-linecap="round"/></svg>';

const tus = (code, key) => { dispatchEvent(new KeyboardEvent('keydown', { code, key, bubbles: true })); setTimeout(() => dispatchEvent(new KeyboardEvent('keyup', { code, key, bubbles: true })), 30); };
const sinirla = (v, a, b) => Math.max(a, Math.min(b, v));
// KUI pencerelerinin kök kutusu görünen çerçeveden dar / kısa olabilir (dar ekranda sohbet): kök + görünen çocukların birleşimi
function gorunenKutu(el) {
  if (!el?.getClientRects().length) return null;
  const r = el.getBoundingClientRect(); let l = r.left, t = r.top, sag = r.right, b = r.bottom;
  for (const c of el.querySelectorAll('.kui-img, .kui-btn, .kui-tx, .kui-sc')) {
    if (c.hidden) continue;
    const q = c.getBoundingClientRect(); if (q.width < 8 || q.height < 4) continue;
    l = Math.min(l, q.left); t = Math.min(t, q.top); sag = Math.max(sag, q.right); b = Math.max(b, q.bottom);
  }
  return { left: l, top: t, right: sag, bottom: b, width: sag - l, height: b - t };
}

let durum = null;   // { state, ust, alt, nobet, ... } — açıkken dolu

export function mykoUygula(state) {
  if (durum) { durum.state = state; return; }
  const root = document.documentElement;
  const D = durum = { state, ust: null, alt: null, nobet: 0, dinleyiciler: [], sonSis: false };
  root.classList.add('ko-myko');
  const dinle = (hedef, tip, fn, opt) => { hedef.addEventListener(tip, fn, opt); D.dinleyiciler.push(() => hedef.removeEventListener(tip, fn, opt)); };

  // ── üst: M / P / C ───────────────────────────────────────────────────────
  const ust = D.ust = document.createElement('div'); ust.id = 'ko-myko-ust';
  ust.innerHTML = '<button data-a="menu" title="Menu" aria-label="Menu">M</button><button data-a="parti" title="Party" aria-label="Party">P</button><button data-a="klan" title="Clan" aria-label="Clan">C</button>';
  // sistem menüsü kendi dışındaki dokunuşta kapanır; M'ye basılınca zaten açıksa yeniden açılmasın (kapat-aç yerine kapat)
  dinle(window, 'pointerdown', (e) => { D.sonSis = !!e.target.closest?.('#ko-myko-ust [data-a="menu"]') && document.querySelector('.ko-sismenu:not([hidden])') != null; }, true);
  ust.addEventListener('pointerdown', (e) => e.stopPropagation());
  ust.addEventListener('click', (e) => {
    const a = e.target.closest('[data-a]')?.dataset.a; if (!a) return;
    if (a === 'menu') { if (!D.sonSis) hud.panel('sismenu'); D.sonSis = false; } else if (a === 'parti') hud.panel('parti'); else if (a === 'klan') hud.panel('klan');
  });

  // ── alt: yazılı düğme çubuğu ─────────────────────────────────────────────
  const alt = D.alt = document.createElement('div'); alt.id = 'ko-myko-alt';
  // uzun etiket geniş ekranda, kısa etiket dar (dikey telefon) ekranda görünür (myko.css)
  const dg = (a, uzun, kisa = uzun) => `<button data-a="${a}"><span class="u">${uzun}</span><span class="k">${kisa}</span></button>`;
  alt.innerHTML = dg('pm', 'PM') + dg('char', 'Character', 'Char') + dg('map', 'Map') + dg('skill', 'Skills', 'Skill') + dg('otur', 'Sit')
    + '<div class="myko-exp"><i><u></u></i><span>EXP 0.00%</span></div>'
    + dg('town', 'Town') + dg('cmd', 'Commands', 'Cmd') + dg('inv', 'Inventory', 'Inv') + dg('trade', 'Trade') + dg('exit', 'Exit');
  alt.addEventListener('pointerdown', (e) => e.stopPropagation());
  alt.addEventListener('click', (e) => {
    const a = e.target.closest('button[data-a]')?.dataset.a; if (!a) return;
    const S = D.state;
    switch (a) {
      case 'pm': { const s = S?.seciliOyuncu; if (s?.id) hud.onWhisper?.(); else hud.notice?.('Select a player to whisper.', 'hata'); break; }
      case 'char': hud.panel('karakter'); break;
      case 'map': if (S?.haritaAc) S.haritaAc(); else tus('KeyM', 'm'); break;
      case 'skill': hud.panel('beceri'); break;
      case 'otur': hud._otur?.(); break;
      case 'town': hud.panel('ev'); break;
      case 'cmd': tus('KeyH', 'h'); break;
      case 'inv': hud.panel('envanter'); break;
      case 'trade': hud.panel('takas'); break;
      case 'exit': hud.panel('sistem'); break;
    }
  });
  document.body.append(ust, alt);

  // EXP: hud.stats() her güncellemede 'ko-durum' yayınlar
  const expYaz = (s) => {
    if (!s || !(s.expNext > 0)) return;
    const p = sinirla((Number(s.exp) || 0) / s.expNext, 0, 1) * 100;
    alt.querySelector('.myko-exp u').style.width = p.toFixed(2) + '%';
    alt.querySelector('.myko-exp span').textContent = `EXP ${p.toFixed(2)}%`;
  };
  dinle(window, 'ko-durum', (e) => expYaz(e.detail));
  expYaz(globalThis.koSonDurum);

  // ── yerleşim: küme ölçeği, M / P / C konumu, sohbet / bilgi kutusu payları ──
  const yerlestir = () => {
    const w = innerWidth, h = innerHeight, yatay = w > h;
    root.style.setProperty('--myko-k', (yatay ? sinirla(h / 520, .66, 1.1) : sinirla(w / 470, .7, 1.05)).toFixed(3));
    // M / P / C oyuncu çerçevesinin görünen sağ kenarının hemen yanında (çerçeve yoksa sabit bir yerde)
    const hp = gorunenKutu(document.querySelector('.ko-hp'));
    const x0 = Math.round(hp ? hp.right + 4 : 176), y0 = Math.round(hp ? hp.top + 4 : 6);
    // sağ üstteki sunucu / kanal şeritlerinin (#ust-dugmeler) soluna kadar olan yer: düğmeler ona göre küçülür (en az 24 px, en çok 38 px)
    // dar dikey ekranda yer yetmezse şeritler biraz küçülür (en az %60)
    const sag = document.getElementById('ust-dugmeler'), sr = sag?.getClientRects().length ? sag.getBoundingClientRect() : null;
    let seritK = SERIT_K, bos = w - 8 - x0, seritSol = w;
    if (sr && sr.top < y0 + 36) {
      const tam = sr.width / (D.seritK || SERIT_K), gerek = 3 * 26 + 8, kalan = sr.right - x0 - 8;
      if (kalan - tam * SERIT_K < gerek) seritK = sinirla((kalan - gerek) / tam, .6, SERIT_K);
      seritSol = sr.right - tam * seritK; bos = seritSol - 4 - x0;
    }
    if (seritK !== D.seritK) { D.seritK = seritK; root.style.setProperty('--myko-serit-k', seritK.toFixed(3)); }
    const boy = Math.floor(sinirla((bos - 8) / 3, 24, !yatay || h < 430 ? 32 : 38));
    ust.style.left = x0 + 'px'; ust.style.top = y0 + 'px'; ust.style.setProperty('--myko-ust-boy', boy + 'px');
    // hedef çubuğu M / P / C ile aynı satıra düşüyorsa (yatay ekran) sağa kaydırılır
    const tg = document.querySelector('.ko-target');
    if (tg && !tg.hidden && tg.getClientRects().length) {
      const kh = document.getElementById('kohud'), z = (kh && parseFloat(getComputedStyle(kh).zoom)) || 1, kay = D.hedefKay || 0;
      const ad = tg.querySelector('[data-id="name"]'), bar = tg.querySelector('[data-id="base_mon_hp_level"]');
      const rs = [ad, bar].filter((e) => e?.getClientRects().length).map((e) => e.getBoundingClientRect());
      if (rs.length) {
        const l = Math.min(...rs.map((r) => r.left), bar ? bar.getBoundingClientRect().left - 24 * z : 1e9) - kay;   // barın solunda sembol / sandık kutusu
        const r = Math.max(...rs.map((q) => q.right)) - kay, t = Math.min(...rs.map((q) => q.top)), b = Math.max(...rs.map((q) => q.bottom));
        const ustSag = x0 + 3 * boy + 8;
        let yeni = 0;
        if (t < y0 + boy + 4 && b > y0 - 4 && l < ustSag + 8) yeni = Math.max(0, Math.min(ustSag + 8 - l, seritSol - 6 - r));
        if (Math.abs(yeni - kay) > .5) { D.hedefKay = yeni; tg.style.translate = yeni ? (yeni / z).toFixed(1) + 'px 0' : ''; }
      }
    }
    // sohbet + bilgi kutusu: dikeyde küme bu satırın üstüne çıkar; yatayda bilgi kutusu sohbetin sağına geçer (kümeye çarpacaksa gizlenir)
    const ch = gorunenKutu(document.querySelector('.ko-chat')), inf = gorunenKutu(document.querySelector('.ko-info'));
    const kume = document.getElementById(KUME), kr = kume?.getBoundingClientRect();
    const ustCizgi = Math.min(alt.getBoundingClientRect().top, alt.querySelector('.myko-exp').getBoundingClientRect().top);   // çubuğun (dar ekranda EXP şeridinin) üst kenarı
    const satirTepe = Math.min(ch ? ch.top : 1e9, inf ? inf.top : 1e9);
    root.style.setProperty('--myko-sohbet-h', yatay || satirTepe > 1e8 ? '0px' : Math.max(0, Math.ceil(ustCizgi - satirTepe - 2)) + 'px');
    let bilgiGizli = false;
    if (yatay && ch) {
      const kh = document.getElementById('kohud'), z = (kh && parseFloat(getComputedStyle(kh).zoom)) || 1;
      root.style.setProperty('--myko-info-left', ((ch.right + 6) / z).toFixed(1) + 'px');
      if (inf && kr && kr.width && ch.right + 6 + inf.width > kr.left - 2) bilgiGizli = true;
    }
    root.classList.toggle('ko-myko-bilgi-gizli', bilgiGizli);
  };
  dinle(window, 'resize', yerlestir, { passive: true });
  dinle(window, 'orientationchange', yerlestir, { passive: true });
  if (window.visualViewport) dinle(window.visualViewport, 'resize', yerlestir, { passive: true });

  // ── nöbetçi: tablet.js kümeyi (yuvaları) kurunca / yeniden kurunca R, Z ve yeni kimliği uygular ──
  const dokun = (b) => (e) => {
    e.stopPropagation(); e.preventDefault();
    b.classList.add('basili'); setTimeout(() => b.classList.remove('basili'), 140);
    const c = D.state?.combat;
    if (b.dataset.myko === 'Z') c?.selectNearestTarget?.(); else c?.attack?.();
    navigator.vibrate?.(8);
  };
  const dugmeYap = (ad, sinif, svg, etiket) => {
    const b = document.createElement('button'); b.type = 'button'; b.className = 'myko-o ' + sinif; b.dataset.myko = ad; b.innerHTML = svg;
    b.setAttribute('aria-label', etiket); b.title = etiket;
    b.addEventListener('pointerdown', dokun(b)); b.addEventListener('click', (e) => { e.stopPropagation(); e.preventDefault(); }); b.addEventListener('contextmenu', (e) => e.preventDefault());
    return b;
  };
  const tik = () => {
    const kume = document.getElementById(ESKI_KUME) || document.getElementById(KUME);
    if (kume) {
      if (kume.id !== KUME) { kume.id = KUME; setTimeout(() => D.state?.kisayol?.ciz?.(), 300); }   // yuva boyutu değişti: ikonlar yeni boyutta çizilsin
      if (!kume.querySelector('[data-myko="R"]')) kume.append(dugmeYap('Z', 'myko-z', SVG_HEDEF, 'Select nearest target'), dugmeYap('R', 'myko-r', SVG_KILIC, 'Attack'));
    }
    // hedef çubuğu görünür olunca hemen (aynı karede) yerleşim yenilensin
    if (!D.hedefGozcu) { const tg = document.querySelector('.ko-target'); if (tg) { const mo = D.hedefGozcu = new MutationObserver(() => durum === D && yerlestir()); mo.observe(tg, { attributes: true, attributeFilter: ['hidden'] }); D.dinleyiciler.push(() => mo.disconnect()); } }
    // otur / kalk etiketi
    const t = D.state?.otur ? 'Stand' : 'Sit';
    for (const o of alt.querySelectorAll('[data-a="otur"] .u, [data-a="otur"] .k')) if (o.textContent !== t) o.textContent = t;
    yerlestir();
  };
  tik();
  D.nobet = setInterval(tik, 500);
}

export function mykoKaldir() {
  const D = durum; if (!D) return;
  durum = null;
  clearInterval(D.nobet);
  for (const f of D.dinleyiciler) f();
  D.ust?.remove(); D.alt?.remove();
  const kume = document.getElementById(KUME);
  if (kume) { kume.id = ESKI_KUME; kume.querySelectorAll('[data-myko]').forEach((b) => b.remove()); }
  const root = document.documentElement;
  root.classList.remove('ko-myko');
  root.classList.remove('ko-myko-bilgi-gizli');
  for (const v of ['--myko-k', '--myko-sohbet-h', '--myko-info-left', '--myko-serit-k']) root.style.removeProperty(v);
  const tg = document.querySelector('.ko-target'); if (tg && D.hedefKay) tg.style.translate = '';
}
