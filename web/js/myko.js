// Myko tarzı mobil HUD (yalnız dokunmatik cihazlar): sağ altta büyük saldırı düğmesi + yay dizilimli yetenek yuvaları + adetli kutular,
// oyuncu çerçevesinin yanında menü düğmesi, altta klasik KO düğme çubuğu (Map / Inventory / Character / Skill … Trade / Invite / Command / Exit). Oyun mantığına dokunmaz: var olan hud / kisayol / combat işlevlerini çağırır.
//   Açma: 1299 dünyasında (?sunucu=98) varsayılan açık · ana dünyada ?hud=myko ile açılır (hatırlanır) · ?hud=klasik ile kapanır (hatırlanır).
//   Görünüm: myko.css (html.ko-myko). Yetenek yuvaları tablet.js'in kurduğu kümedeki gerçek .slot düğümleridir.
import { DUNYA_98 } from './config.js';
import { hud } from './hud.js';
import { ekUI, hasLayout, buildLayout } from './kui.js';

const ANAHTAR = 'ko-hud';
const KUME = 'ko-myko-kume', ESKI_KUME = 'ko-mobile-skills';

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
  ust.innerHTML = '<button data-a="menu" title="Menu" aria-label="Menu"><i></i></button>';
  // ── oyuncu çerçevesi (klasik KO): isim + LV, HP / MP / EXP çubukları, ulus + koordinat bandı ──
  const cer = D.cer = document.createElement('div'); cer.id = 'ko-myko-cer';
  cer.innerHTML = '<div class="mc-ad"><span class="n"></span><span class="l"></span></div>'
    + '<div class="mc-c hp"><i></i><b></b></div><div class="mc-c mp"><i></i><b></b></div><div class="mc-c xp"><i></i><b></b></div>'
    + '<div class="mc-b"><span class="u"></span><em></em></div>';
  const cerYaz = () => {
    const S = globalThis.koSonDurum; if (!S) return;
    const zone = (document.querySelector('[data-id="str_zoneid"]')?.textContent || '').trim() || (document.documentElement.classList.contains('ulus-2') ? 'El Morad' : 'Karus');
    const pos = ((document.getElementById('konum') || document.querySelector('[data-id="Text_Position"]:not(.mc-kui *)'))?.textContent || '').match(/X\s*(-?\d+)\s*Z\s*(-?\d+)/i);
    if (D.cerL) {   // yeni çerçeve (ka/el_statebar_us)
      const Lc = D.cerL, oran = (c, m) => (m > 0 ? sinirla(c / m, 0, 1) : 0);
      Lc.text('Text_Version', S.name || ''); Lc.text('string_fps', String(S.level ?? ''));
      Lc.progress('Progress_HP', oran(S.hp, S.max_hp)); Lc.text('Text_HP', `${S.hp ?? 0}/${S.max_hp ?? 0}`);
      Lc.progress('Progress_MSP', oran(S.mp, S.max_mp)); Lc.text('Text_MSP', `${S.mp ?? 0}/${S.max_mp ?? 0}`);
      const xo = oran(Number(S.exp) || 0, S.expNext); Lc.progress('Progress_ExpP', xo); Lc.text('text_expp', (xo * 100).toFixed(2) + '%');
      Lc.text('str_zone', zone); Lc.text('Text_Position', pos ? `${pos[1]}, ${pos[2]}` : '');
      return;
    }
    const q = (k) => cer.querySelector(k);
    const bar = (k, cur, max, yazi) => { const c = cer.querySelector('.mc-c.' + k); c.querySelector('i').style.width = sinirla(max > 0 ? cur / max : 0, 0, 1) * 100 + '%'; c.querySelector('b').textContent = yazi; };
    q('.mc-ad .n').textContent = S.name || '';
    q('.mc-ad .l').textContent = 'LV ' + (S.level ?? '');
    bar('hp', S.hp, S.max_hp, `${S.hp ?? 0}/${S.max_hp ?? 0}`);
    bar('mp', S.mp, S.max_mp, `${S.mp ?? 0}/${S.max_mp ?? 0}`);
    const xp = S.expNext > 0 ? sinirla((Number(S.exp) || 0) / S.expNext, 0, 1) * 100 : 0;
    bar('xp', xp, 100, xp.toFixed(2) + '%');
    q('.mc-b .u').textContent = zone;   // KO: harita adı
    q('.mc-b em').textContent = pos ? `${pos[1]}, ${pos[2]}` : '';
  };
  dinle(window, 'ko-durum', cerYaz);
  // sistem menüsü kendi dışındaki dokunuşta kapanır; M'ye basılınca zaten açıksa yeniden açılmasın (kapat-aç yerine kapat)
  dinle(window, 'pointerdown', (e) => { D.sonSis = !!e.target.closest?.('#ko-myko-ust [data-a="menu"], #ko-myko-cer [data-id="Btn_power"]') && document.querySelector('.ko-sismenu:not([hidden])') != null; }, true);
  ust.addEventListener('pointerdown', (e) => e.stopPropagation());
  ust.addEventListener('click', (e) => {
    const a = e.target.closest('[data-a]')?.dataset.a; if (!a) return;
    if (a === 'menu') { if (!D.sonSis) hud.panel('sismenu'); D.sonSis = false; }
  });

  // ── alt: yazılı düğme çubuğu ─────────────────────────────────────────────
  const alt = D.alt = document.createElement('div'); alt.id = 'ko-myko-alt';
  // KO 1298 komut çubuğu (ka_cmd_us / el_cmd_us): sol blok Map…Skill, sağ blok Trade…Exit; ortada EXP. Görseller assets/myko/{ka,el}_cmd.webp
  const CMD = {"ka":{"strips":[{"uv":[0.0,0.0,512.0,58.0]},{"uv":[0.0,58.0,512.0,115.0]}],"buttons":[{"a":"inv","x":101,"y":19,"w":88,"h":37,"n":[50,122,88,37],"p":[316,208,88,37],"t":"Inventory"},{"a":"char","x":201,"y":20,"w":88,"h":36,"n":[139,123,88,36],"p":[405,209,88,36],"t":"Character"},{"a":"skill","x":300,"y":20,"w":85,"h":36,"n":[228,123,85,36],"p":[0,252,85,36],"t":"Skill"},{"a":"trade","x":634,"y":20,"w":86,"h":36,"n":[314,123,86,36],"p":[87,252,86,36],"t":"Trade"},{"a":"invite","x":735,"y":20,"w":88,"h":36,"n":[401,123,88,36],"p":[174,252,88,36],"t":"Invite"},{"a":"cmd","x":834,"y":20,"w":89,"h":36,"n":[0,166,89,36],"p":[263,252,89,36],"t":"Command"},{"a":"map","x":24,"y":14,"w":63,"h":42,"n":[275,292,63,42],"p":[339,292,63,42],"t":"Map"},{"a":"exit","x":936,"y":14,"w":63,"h":42,"n":[275,341,63,42],"p":[339,341,63,42],"t":"Exit"}]},"el":{"strips":[{"uv":[0.0,0.0,512.0,62.0]},{"uv":[0.0,60.0,512.0,120.0]}],"buttons":[{"a":"inv","x":102,"y":13,"w":88,"h":37,"n":[48,125,88,37],"p":[366,223,88,37],"t":"Inventory"},{"a":"char","x":201,"y":13,"w":88,"h":37,"n":[137,125,88,37],"p":[0,266,88,37],"t":"Character"},{"a":"skill","x":301,"y":12,"w":88,"h":43,"n":[226,124,88,43],"p":[89,265,88,43],"t":"Skill"},{"a":"trade","x":634,"y":12,"w":89,"h":43,"n":[315,124,89,43],"p":[178,265,89,43],"t":"Trade"},{"a":"cmd","x":834,"y":13,"w":87,"h":37,"n":[0,174,87,37],"p":[358,266,87,37],"t":"Command"},{"a":"invite","x":734,"y":13,"w":89,"h":37,"n":[405,125,89,37],"p":[268,266,89,37],"t":"Invite"},{"a":"exit","x":929,"y":7,"w":68,"h":43,"n":[274,312,68,43],"p":[413,310,68,43],"t":"Exit"},{"a":"map","x":29,"y":8,"w":65,"h":42,"n":[276,362,65,42],"p":[408,362,65,42],"t":"Map"}]}};
  const SOL_W = 432, SAG_X = 596, SAG_W = 428, BAR_H = { ka: 58, el: 62 };
  const barKur = (k) => {
    const C = CMD[k], hs = BAR_H[k], sag = (b) => b.x >= SAG_X;
    const bt = (b) => { const x = sag(b) ? b.x - SAG_X : b.x;
      return `<button data-a="${b.a}" class="mb-b" style="left:${x}px;top:${b.y}px;width:${b.w}px;height:${b.h}px;--n:${-b.n[0]}px ${-b.n[1]}px;--p:${-b.p[0]}px ${-b.p[1]}px"><span class="u">${b.t}</span><span class="k">${{ Inventory: 'Inv', Character: 'Char', Command: 'Cmd' }[b.t] || b.t}</span></button>`; };
    alt.dataset.u = k;
    alt.innerHTML = `<div class="mb mb-l"><div class="mb-in" style="width:${SOL_W}px;height:${hs}px;background-position:0 ${-C.strips[0].uv[1]}px">${C.buttons.filter((b) => !sag(b)).map(bt).join('')}</div></div>`
      + '<div class="myko-exp"><i><u></u></i><span>EXP 0.00%</span></div>'
      + `<div class="mb mb-r"><div class="mb-in" style="width:${SAG_W}px;height:${hs}px;background-position:${-(512 - SAG_W)}px ${-C.strips[1].uv[1]}px">${C.buttons.filter(sag).map(bt).join('')}</div></div>`;
    if (typeof expYaz === 'function') expYaz(globalThis.koSonDurum);
  };
  // ── yeni görünüm: UI_US (1299) oyuncu çerçevesi + iki kapsül düğme çubuğu (k99win paketi) ──
  const eylem = (a) => {
    const S = D.state;
    switch (a) {
      case 'party': hud.panel('parti'); break;
      case 'sit': tus('KeyC', 'c'); break;
      case 'char': hud.panel('karakter'); break;
      case 'map': if (S?.haritaAc) S.haritaAc(); else tus('KeyM', 'm'); break;
      case 'skill': hud.panel('beceri'); break;
      case 'inv': hud.panel('envanter'); break;
      case 'trade': hud.panel('takas'); break;
      case 'town': { if (hud.onTown) hud.onTown(); else hud.notice?.('Town is not available right now.', 'hata'); break; }
      case 'invite': { const K = window.__ko?.state?.koKomut; if (K) K.calistir('/Party'); else hud.notice?.('Select a player to invite.', 'hata'); break; }
      case 'cmd': tus('KeyH', 'h'); break;
      case 'exit': hud.panel('sistem'); break;
    }
  };
  alt.addEventListener('pointerdown', (e) => e.stopPropagation());
  alt.addEventListener('click', (e) => { const a = e.target.closest('button[data-a]')?.dataset.a; if (a) eylem(a); });
  const yeniKur = (k) => {
    if (!hasLayout('k99_hp_' + k) || !hasLayout('k99_cmdl_' + k)) return false;
    D.cerL?.el.remove();
    const Lc = D.cerL = buildLayout('k99_hp_' + k, { className: 'mc-kui' });
    Lc.show('Progress_ExpC', false);
    for (const id of ['Progress_HP_slow', 'Progress_HP_drop', 'Progress_HP_lasting']) Lc.show(id, false);   // (k176) aynı yerde üstte duran boş çubuklar asıl (kırmızı) HP dolgusunu örtüyordu
    cer.classList.add('yeni'); cer.append(Lc.el);
    { const P = Lc.get('Btn_power');   // (k173) P düğmesinin altında FPS (main.js yarım saniyede bir yazar)
      if (P) { const f = document.createElement('div'); f.className = 'kui ko-fps-p mc-fps';
        f.style.cssText = `left:${parseFloat(P.style.left) - 12}px;top:${parseFloat(P.style.top) + parseFloat(P.style.height) + 1}px;width:${parseFloat(P.style.width) + 24}px;height:12px`;
        P.parentElement.append(f); hud._fpsP = f;
        // (k189) P'nin sağında L: oyun içi posta kutusu (okunmamış posta varsa kırmızı nokta — hud.mailIkon)
        const L = document.createElement('div'); L.className = 'kui ko-mail-l'; L.textContent = 'L'; L.title = 'Posta kutusu (L)';
        L.style.cssText = `left:${parseFloat(P.style.left) + parseFloat(P.style.width) + 4}px;top:${P.style.top};width:${P.style.width};height:${P.style.height};pointer-events:auto;cursor:pointer;z-index:5`;
        L.addEventListener('pointerdown', (e) => e.stopPropagation()); L.addEventListener('click', (e) => { e.stopPropagation(); hud._mail?.(); });
        P.parentElement.append(L); hud._mailL = L; } }
    Lc.click('Btn_power', () => { D.sonSis = false; if (hud.onMagaza) hud.onMagaza(); else hud.notice?.('Power Up Store is not available yet.', 'hata'); });   // P: Power Up Store
    const sol = buildLayout('k99_cmdl_' + k, { className: 'kb-kui' }), sag = buildLayout('k99_cmdr_' + k, { className: 'kb-kui' });
    for (const [id, a] of [['btn_exit', 'exit'], ['btn_camera', 'party'], ['btn_option', 'map']]) sol.click(id, () => eylem(a));
    for (const [id, a] of [['btn_trade', 'town'], ['btn_inventory', 'inv'], ['btn_character', 'char'], ['btn_skill', 'skill'], ['btn_control', 'cmd'], ['btn_invite', 'invite'], ['btn_sit', 'sit']]) sag.click(id, () => eylem(a));
    const kap = (L, c) => { const d = document.createElement('div'); d.className = 'kb ' + c; d.append(L.el); return d; };
    alt.replaceChildren(kap(sol, 'kb-l'), kap(sag, 'kb-r')); alt.dataset.u = k;
    alt.classList.add('yeni'); root.classList.add('ko-myko-yeni');
    D.yeni = k; cerYaz();
    return true;
  };
  D.yeniKur = yeniKur;
  document.body.append(ust, alt, cer);
  cerYaz();

  // EXP: hud.stats() her güncellemede 'ko-durum' yayınlar
  const expYaz = (s) => {
    if (!s || !(s.expNext > 0) || !alt.querySelector('.myko-exp u')) return;
    const p = sinirla((Number(s.exp) || 0) / s.expNext, 0, 1) * 100;
    alt.querySelector('.myko-exp u').style.width = p.toFixed(2) + '%';
    alt.querySelector('.myko-exp span').textContent = `EXP ${p.toFixed(2)}%`;
  };
  dinle(window, 'ko-durum', (e) => expYaz(e.detail));
  barKur(root.classList.contains('ulus-2') ? 'el' : 'ka');   // (içinde expYaz çağrılır)

  // ── yerleşim: küme ölçeği, M / P / C konumu, sohbet / bilgi kutusu payları ──
  const yerlestir = () => {
    const w = innerWidth, h = innerHeight, yatay = w > h;
    root.style.setProperty('--myko-k', (yatay ? sinirla(h / 520, .66, 1.1) : sinirla(w / 470, .7, 1.05)).toFixed(3));
    // menü düğmesi oyuncu çerçevesinin görünen sağ kenarının hemen yanında (çerçeve yoksa sabit bir yerde)
    const hp = gorunenKutu(document.querySelector('.ko-hp'));
    const x0 = Math.round(hp ? hp.right + 4 : 176), y0 = Math.round(hp ? hp.top + 4 : 6);
    const boy = h < 430 ? 30 : 36;
    ust.style.left = x0 + 'px'; ust.style.top = y0 + 'px'; ust.style.setProperty('--myko-ust-boy', boy + 'px');
    // komut çubuğu ölçeği: dikeyde iki blok ekrana sığar, yatayda ortada EXP için yer kalır
    if (D.yeni) {   // yeni kapsül çubuğu: sol 156 + sağ 323 px tasarım genişliği, 44 px yükseklik
      const ms = sinirla((yatay ? h / 540 : (w - 8) / 487) * .84, .5, .84);
      alt.style.setProperty('--mb-s', ms.toFixed(3));
      root.style.setProperty('--myko-bar', Math.ceil(44 * ms) + 'px');
    } else { const k = alt.dataset.u || 'ka', ms = sinirla(yatay ? Math.min((w - 190) / (SOL_W + SAG_W), h * .125 / BAR_H[k]) : w / (SOL_W + SAG_W), .4, .9);
      alt.style.setProperty('--mb-s', ms.toFixed(3)); alt.style.setProperty('--mb-f', Math.max(10, 9.5 / ms).toFixed(1));
      alt.classList.toggle('kisa', ms < .62);
      root.style.setProperty('--myko-bar', Math.ceil(BAR_H[k] * ms) + 'px'); }
    // oyuncu çerçevesi: eski çerçevenin yerinde (üst sol), klasik KO ölçüsünde
    { const cs = sinirla(w * (yatay ? .2 : .41) / 294, .42, .56);   // yeni çerçeve ölçeği (tasarım 294 x 91)
      if (D.cerL) { cer.style.setProperty('--cs', cs.toFixed(3)); cer.style.width = Math.round(294 * cs) + 'px'; cer.style.height = Math.round(91 * cs) + 'px'; root.style.setProperty('--myko-cer-h', Math.round(91 * cs + 2) + 'px');
        { const kh = document.getElementById('kohud'), z = (kh && parseFloat(getComputedStyle(kh).zoom)) || 1; root.style.setProperty('--myko-tgt-top', ((91 * cs + 20) / z).toFixed(1) + 'px'); } }
      const cw = Math.round(sinirla(w * (yatay ? .19 : .34), 118, 185)); cer.style.left = '2px'; cer.style.top = '2px'; if (!D.cerL) { cer.style.width = cw + 'px'; cer.style.fontSize = (cw / 15).toFixed(1) + 'px'; }
      const cb = cer.getBoundingClientRect(); let sx = cb.right + 4;
      // kum saati + parşömen simgeleri (gecici-esya, kendi yerinde kalır): menü düğmesi çerçeve ile bu simgeler arasında boşsa onların sağına, çakışıyorsa çerçevenin yanına
      const sm = document.querySelector('.ko-ust-simge');
      if (sm) {
        let mn = 1e9, mx = 0; for (const c of sm.querySelectorAll(':scope > *')) { const r = c.getBoundingClientRect(); if (r.width > 4 && r.height > 4) { mn = Math.min(mn, r.left); mx = Math.max(mx, r.right); } }
        if (mx > 0 && mn >= cb.right - 2 && mn < w * .62 && mx + 36 < w * .72) sx = mx + 4;        // simgeler çerçevenin hemen sağında: düğme onların sağına
      }
      ust.style.left = Math.round(sx) + 'px'; ust.style.top = Math.round(cb.top + 2) + 'px'; }
    // sohbet + bilgi kutusu: dikeyde küme bu satırın üstüne çıkar; yatayda bilgi kutusu sohbetin sağına geçer (kümeye çarpacaksa gizlenir)
    const ch = gorunenKutu(document.querySelector('.ko-chat')), inf = gorunenKutu(document.querySelector('.ko-info'));
    const kume = document.getElementById(KUME), kr = kume?.getBoundingClientRect();
    const ustCizgi = alt.getBoundingClientRect().top;   // komut çubuğunun üst kenarı (EXP şeridi kaldırıldı: yüzde oyuncu çerçevesinde)
    root.style.setProperty('--myko-info-ek', '0px');
    const satirTepe = Math.min(ch ? ch.top : 1e9, inf ? inf.top : 1e9);
    root.style.setProperty('--myko-sohbet-h', yatay || satirTepe > 1e8 ? '0px' : Math.max(0, Math.ceil(ustCizgi - satirTepe - 2)) + 'px');
    let bilgiGizli = false;
    if (ch) {
      const kh = document.getElementById('kohud'), z = (kh && parseFloat(getComputedStyle(kh).zoom)) || 1;
      // sohbet (solda) + bilgi kutusu (hemen sağında) yan yana, her iki yönde de; yatayda yuva kümesine çarpmasın diye birlikte küçülür, dikeyde ekran genişliğine sığar
      const cur = parseFloat(root.style.getPropertyValue('--myko-ys')) || 1, zc = (ch.width / cur) / 541;
      let ys = 1;
      if (zc > 0) {
        if (yatay) { if (kr && kr.width) ys = sinirla((kr.left - 8 - ch.left) / ((541 + 323) * zc + 6), .5, .8); }
        else ys = sinirla((w - 4 - ch.left) / ((541 + 323) * zc + 6) * .86, .32, .6);   // dikey: sohbet + bilgi kutusu daha dar, sağda yuva kümesine yer açılır
      }
      root.style.setProperty('--myko-ys', ys.toFixed(3));
      const sagKenar = ch.left + (541 * zc) * ys;
      root.style.setProperty('--myko-info-left', ((sagKenar + 6) / z).toFixed(1) + 'px');
      if (yatay && kr && kr.width && sagKenar + 6 + 323 * zc * ys > kr.left - 2) bilgiGizli = true;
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
    { const k = root.classList.contains('ulus-2') ? 'el' : 'ka';
      if (D.yeni !== k && !D.yeniBekle) { D.yeniBekle = true; ekUI('k99win').then(() => { D.yeniBekle = false; if (durum === D && !yeniKur(k) && alt.dataset.u !== k) barKur(k); }); }
      else if (!D.yeni && alt.dataset.u !== k) barKur(k); }
    cerYaz();
    // pencere açıkken #kohud yuva kümesinin / çubukların üstüne çıkar (yoksa beceri yayı pencerenin üstünden görünür)
    root.classList.toggle('ko-pencere-acik', !!document.querySelector('.ko-k98:not([hidden]), .ko-pazar:not([hidden])'));
    // Genie çubuğu: küçük simge; dokununca açılır / kapanır
    { const g = document.querySelector('.ko-genie-sub');
      if (g && !g._mykoGn) { g._mykoGn = true; g.addEventListener('click', (e) => {
        if (!root.classList.contains('ko-myko')) return;
        const r = g.getBoundingClientRect(), lx = (e.clientX - r.left) / (r.width || 1) * 189, ly = (e.clientY - r.top) / (r.height || 1) * 119;
        if (!g.classList.contains('gn-acik') || (lx < 34 && ly < 36)) { g.classList.toggle('gn-acik'); e.stopPropagation(); e.preventDefault(); }
      }, true); } }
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
  D.ust?.remove(); D.alt?.remove(); D.cer?.remove();
  const kume = document.getElementById(KUME);
  if (kume) { kume.id = ESKI_KUME; kume.querySelectorAll('[data-myko]').forEach((b) => b.remove()); }
  const root = document.documentElement;
  root.classList.remove('ko-myko'); root.classList.remove('ko-myko-yeni');
  root.classList.remove('ko-myko-bilgi-gizli'); root.classList.remove('ko-pencere-acik');
  for (const v of ['--myko-info-ek', '--myko-bar', '--myko-k', '--myko-sohbet-h', '--myko-info-left', '--myko-cer-h', '--myko-tgt-top']) root.style.removeProperty(v);
}
