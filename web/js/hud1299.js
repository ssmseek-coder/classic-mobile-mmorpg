// (k324) KO 1299 HUD — istemcinin kendi pencereleriyle (UI_US: ka/el_statebar_us, ka/el_cmd_us):
//  - sol üst: CUIStateBar (HP / MSP / EXP çubukları + yazıları, konum) ve hemen altında mini harita (Group_MiniMap)
//  - alt: CUICmd şeridi (Exit · Camera · Command list … Inventory · Character · Skill · Walk/Run · Party · Sit/Stand · Attack)
//  - kısayol çubuğu (ka/el_hotkey_us), sohbet (ka/el_chat_us), işlem bilgisi (msgoutput), hedef çubuğu (co_targetbar) hud.js'te zaten 1299 pencereleri
//  Telefonda yalnız joystick eklenir; beceri tekerleği, Z/R, CR / görev panelleri ve yan düğmeler gizlenir (client.css html.ko-h1299).
import { buildLayout, hasLayout } from './kui.js';

const fmt = (n) => Number(n || 0).toLocaleString('en-US');
let kurulu = false;

export function hud1299Kur({ hud, layer, ulus }) {
  if (kurulu) return true;
  const u = ulus === 2 ? 'el' : 'ka';
  const sbAd = `us_${u}_statebar_us`, cmdAd = `us_${u}_cmd_us`;
  if (!hasLayout(sbAd) || !hasLayout(cmdAd) || !layer) return false;
  kurulu = true;
  document.documentElement.classList.add('ko-h1299'); document.documentElement.dataset.ulus1299 = u;   // hmenu.js: 1299 Command penceresi (us_<u>_cmdlist_us)

  // ---- durum çubuğu + mini harita (sol üst)
  const sb = buildLayout(sbAd, { className: 'ko-sb1299' }); layer.append(sb.el);
  for (const id of ['Progress_HP_slow', 'Progress_HP_drop', 'Progress_HP_lasting', 'Progress_ExpC', 'Text_Version', 'string_fps']) sb.show(id, false);
  sb.all('SystemTime').forEach((e) => (e.hidden = true));
  sb.click('btn_quest', () => (hud.panel?.('gorev') || document.querySelector('#menu [data-m="gorev"]')?.click())); sb.all('btn_quest').forEach((e) => (e.title = 'Quest'));
  sb.click('btn_power', () => (hud.panel?.('magaza') || document.querySelector('#menu [data-m="magaza"]')?.click())); sb.all('btn_power').forEach((e) => (e.title = 'Power Up Store'));
  // mini harita: mevcut harita görüntüsü (#mini-img + #mini-dot, main.js günceller) 1299 çerçevesinin Img_MiniMap alanına taşınır
  const host = sb.get('Img_MiniMap');
  let zoom = 1;
  if (host) {
    const z = document.createElement('div'); z.className = 'mini-zoom sb-mini-zoom';
    const img = document.getElementById('mini-img'), dot = document.getElementById('mini-dot');
    if (img) z.append(img); if (dot) z.append(dot);
    host.append(z); host.style.overflow = 'hidden';
    const setZ = (v) => { zoom = Math.max(1, Math.min(4, v)); z.style.transform = `scale(${zoom})`; };
    sb.click('Btn_ZoomIn', () => setZ(zoom * 2)); sb.click('Btn_ZoomOut', () => setZ(zoom / 2));
    sb.click('Btn_close', () => { const g = sb.get('Group_MiniMap'); if (g) g.hidden = true; });
    // konum yazısına dokununca mini harita yeniden açılır (KO: M tuşu)
  }
  const tp = sb.get('Text_Position'), konum = document.getElementById('konum');
  if (tp && konum) { tp.textContent = ''; tp.append(konum); tp.style.pointerEvents = 'auto'; tp.addEventListener('click', (e) => { e.stopPropagation(); const g = sb.get('Group_MiniMap'); if (g) g.hidden = !g.hidden; }); }
  addEventListener('keydown', (e) => { if (e.code === 'KeyM' && !/INPUT|TEXTAREA/.test(document.activeElement?.tagName || '')) { const g = sb.get('Group_MiniMap'); if (g) g.hidden = !g.hidden; } });

  const durum = (S) => {
    if (!S) return;
    if (S.max_hp) { sb.progress('Progress_HP', S.hp / S.max_hp); sb.text('Text_HP', `${fmt(S.hp)} / ${fmt(S.max_hp)}`); }
    if (S.max_mp) { sb.progress('Progress_MSP', S.mp / S.max_mp); sb.text('Text_MSP', `${fmt(S.mp)} / ${fmt(S.max_mp)}`); }
    if (S.expNext) { const p = Math.max(0, Math.min(1, S.exp / S.expNext)); sb.progress('Progress_ExpP', p); sb.text('Text_ExpP', `${(p * 100).toFixed(2)}%`); }
  };
  addEventListener('ko-durum', (e) => durum(e.detail));
  durum(globalThis.koSonDurum);

  // ---- komut şeridi (alt)
  // şerit iki yarıya bölünmüş iki kopya olarak kurulur (sol: Map … Camera, sağ: Trade … Exit): geniş ekranda yan yana tek şerit,
  // dar (dikey telefon) ekranda alt alta iki satır — 1024 px'lik şerit telefona sığdırılınca düğmeler basılamayacak kadar küçülüyordu
  const kap = document.createElement('div'); kap.className = 'ko-cmd1299';
  const yarim = (sag) => { const k = document.createElement('div'); k.className = 'ko-cmd1299-yari' + (sag ? ' sag' : ''); const l = buildLayout(cmdAd, { className: 'ko-cmd1299-ic' }); k.append(l.el); kap.append(k); return l; };
  const cmdL = yarim(false), cmdR = yarim(true);
  layer.append(kap);
  const olcekle = () => {
    const w = window.visualViewport?.width || innerWidth, dar = w <= 760;
    const z = parseFloat(getComputedStyle(layer).zoom) || 1;   // #kohud dar ekranda zoom ile küçülür (client.css); şerit ekran genişliğine göre ölçeklenir
    const k = (dar ? Math.min(1, w / 513) : Math.min(1, w / 1026)) / z;
    kap.classList.toggle('dar', dar);
    document.documentElement.style.setProperty('--cmd-k', String(k));
    document.documentElement.style.setProperty('--cmd-h', Math.round((dar ? 114 : 57) * k) + 'px');
    // (k325) durum çubuğu (340 px) dar ekranda genişliğin ~%64'ü: HP / MP / EXP yazıları okunur boyutta kalır, ekrandan taşmaz
    sb.el.classList.toggle('olcekli', dar);
    document.documentElement.style.setProperty('--sb-k', String(Math.min(1.25, w * 0.64 / 340) / z));
  };
  olcekle(); addEventListener('resize', olcekle, { passive: true }); window.visualViewport?.addEventListener('resize', olcekle, { passive: true });
  const cmd = { click: (id, f) => { cmdL.click(id, f); cmdR.click(id, f); }, all: (id) => [...cmdL.all(id), ...cmdR.all(id)], show: (id, v) => { cmdL.show(id, v); cmdR.show(id, v); } };
  const panel = (m) => hud.panel?.(m) || document.querySelector(`#menu [data-m="${m}"]`)?.click();
  const komut = (k) => { const st = hud._state; if (st?.koKomut?.calistir) return st.koKomut.calistir('/' + k); hud.info?.('Commands are loading.'); };
  const tus = (code, key) => { const o = { code, key, bubbles: true, cancelable: true }; dispatchEvent(new KeyboardEvent('keydown', o)); dispatchEvent(new KeyboardEvent('keyup', o)); };
  const ISLEM = {
    btn_inventory: ['Inventory (I)', () => panel('envanter')],
    btn_character: ['Character (U)', () => panel('karakter')],
    btn_skill: ['Skill (K)', () => panel('beceri')],
    // (k325) KO 1299 CUICmd: Command → komut listesi penceresi (CUICmdList; H menüsü)
    btn_option: ['Command (H)', () => { if (hud._state?.hmenu?.ac) hud._state.hmenu.ac(); else tus('KeyH', 'h'); }],
    btn_exit: ['Exit', () => panel('sistem')],
    btn_camera: ['Camera', () => { const st = hud._state; if (st) { st.camDist = st.camDist > 12 ? 7 : st.camDist > 6 ? 3.5 : 16; } }],   // KO: kamera görüş mesafesi (yakın / orta / uzak)
    // (k325) KO 1299 CUICmd: Invite → seçili oyuncuya parti daveti (/Party); Disband → partiden ayrıl (/Quit_party)
    btn_invite: ['Invite', () => komut('party')],
    btn_disband: ['Disband', () => komut('quit_party')],
    btn_attack: ['Attack (R)', () => tus('KeyR', 'r')],
    btn_sit: ['Sit (C)', () => hud._otur?.()],
    btn_stand: ['Stand (C)', () => hud._otur?.()],
    btn_control: ['Trade', () => panel('takas')],
    btn_walk: ['Walk (T)', () => tus('KeyT', 't')],
    btn_run: ['Run (T)', () => tus('KeyT', 't')],
    btn_map: ['Map (M)', () => { const g = sb.get('Group_MiniMap'); if (g) g.hidden = !g.hidden; }],
  };
  for (const [id, [t, f]] of Object.entries(ISLEM)) { cmd.click(id, f); cmd.all(id).forEach((e) => (e.title = t)); }
  cmd.show('btn_stand', false); cmd.show('btn_disband', false);
  // yürü / koş düğmesi: KO'da aynı yerde iki düğme; şu anki kipin tersi görünür
  // Invite / Disband aynı yerde (KO CUICmd): partideyken Disband, değilken Invite
  const kip = () => { const kos = !!hud._state?.run; cmd.show('btn_walk', kos); cmd.show('btn_run', !kos); const p = !!hud._state?.parti?.partide; cmd.show('btn_disband', p); cmd.show('btn_invite', !p); };
  kip(); addEventListener('keydown', (e) => { if (e.code === 'KeyT') setTimeout(kip, 0); }); setInterval(kip, 1500);
  // otur / kalk düğmesi durumu (dinlen.js hud._oturuyor bildirir)
  addEventListener('ko-otur', (e) => { const o = !!e.detail; cmd.show('btn_sit', !o); cmd.show('btn_stand', o); });
  return true;
}
