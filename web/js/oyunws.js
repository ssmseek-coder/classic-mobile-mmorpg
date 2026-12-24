// Oyun sunucusu bağlantısı (aşama 2a, DENEME). Konum paketlerini Türkiye'deki oyun sunucusuna da gönderir ve
// oradan gelen yakın-oyuncu konumlarını verir. Supabase Realtime yolu aynen çalışmaya devam eder (çift gönderim).
// Varsayılan AÇIK. Sunucuya bağlıyken konum yalnız buradan gider; bağlı değilse Supabase Realtime yedek yol olarak kullanılır.
import { YENI_API } from './config.js';
export const WS_URL = 'wss://ws.euroko.pro/oyun';

export function wsAcikMi() {
  if (!YENI_API) return false;   // eski projeye dönüş modunda jeton başka sistemden: oyun sunucusu kapalı
  try { if (/[?&]ws=0\b/.test(location.search) || localStorage.getItem('ko-ws') === '0') return false; } catch {}
  return true;   // varsayılan AÇIK; kapatmak: ?ws=0 veya localStorage 'ko-ws'='0'
}

export const svYol = { vur: null, yet: null };   // net.js bağlanınca doldurur (yalnız ?sv=1)
export function svAcikMi() {
  try { return /[?&]sv=1\b/.test(location.search) || localStorage.getItem('ko-sv') === '1'; } catch { return false; }
}

export function baglan({ sb, charId, kanal, onPos, onDurum = () => {}, onMobSnapshot = () => {}, onMobStrike = () => {}, onBotMeta = () => {}, onBotAnim = () => {}, onBotFx = () => {}, onPvp = null, onMeta = null, onHazir = null, onCanli = null, onAyril = null, mobws = false }) {
  const pingGizli = new Set();   // gizliyken gönderilen / yanıtı beklenirken sayfa gizlenen pingler
  let ws = null, bekleyen = new Map(), no = 0, hazir = false, kapali = false, deneme = 0, zaman = null, mobEpoch = null, mobSeq = 0, sayac = { gelen: 0, giden: 0, msjGelen: 0, msjGiden: 0, baytGelen: 0, baytGiden: 0, rtt: [], pingNo: 0, pingBekle: new Map() };
  const gonderHam = (str) => { ws.send(str); sayac.msjGiden++; sayac.baytGiden += str.length; };
  const durum = (d) => { try { onDurum(d); } catch {} };
  durum('baslatiliyor');
  async function ac() {
    if (kapali) return;
    let jeton = null; try { jeton = (await sb.auth.getSession())?.data?.session?.access_token; } catch {}
    if (!jeton) { durum('jeton yok'); zaman = setTimeout(ac, 5000); return; }
    try { ws = new WebSocket(WS_URL); } catch { durum('hata'); return; }
    ws.onopen = () => gonderHam(JSON.stringify({ t: 'giris', jeton, char: String(charId), kanal, ...(mobws ? { mobws: 1 } : {}) }));
    ws.onmessage = (e) => {
      sayac.msjGelen++; sayac.baytGelen += (e.data?.length || 0);
      let m; try { m = JSON.parse(e.data); } catch { return; }
      if (m.t === 'pong') { const t0 = sayac.pingBekle.get(m.n); if (t0 != null) { sayac.pingBekle.delete(m.n);
        // (k160) ping gönderilirken ya da yanıt gelirken sayfa gizliyse örnek sayılmaz (arka plan kısıtlaması gerçek ağ süresi değil)
        if (document.hidden || pingGizli.has(m.n)) { sayac.rttGizli = (sayac.rttGizli || 0) + 1; pingGizli.delete(m.n); }
        else { sayac.rtt.push(Math.round(performance.now() - t0)); if (sayac.rtt.length > 60) sayac.rtt.shift(); } } return; }
      if (m.t === 'hazir') { hazir = true; deneme = 0; durum('bagli'); try { onHazir?.(); } catch {} }
      else if (m.t === 'vur' || m.t === 'yet') { const b = bekleyen.get(m.n); if (b) { bekleyen.delete(m.n); clearTimeout(b.z); b.coz(m.hata ? null : m.r); } }
      else if (m.t === 'ms') { try { onMobStrike(m); } catch {} }
      else if (m.t === 'pb' && Array.isArray(m.l)) { for (const p of m.l) { sayac.gelen++; onPos(p); } }
      else if (m.t === 'mb' && Array.isArray(m.l)) { const ep = Number(m.epoch) || 0, q = Number(m.q) || 0; if (mobEpoch === ep && q <= mobSeq) { sayac.mobEski = (sayac.mobEski || 0) + 1; return; } if (mobEpoch !== ep) { mobEpoch = ep; mobSeq = 0; } mobSeq = q; sayac.mobPaket = (sayac.mobPaket || 0) + 1; sayac.mobKayit = (sayac.mobKayit || 0) + m.l.length; sayac.mobSonAt = Number(m.at) || Date.now(); sayac.mobSonSira = q; try { onMobSnapshot(m); } catch {} }
      else if (m.t === 'pos' && m.p) { sayac.gelen++; onPos(m.p); }
      else if (m.t === 'bm' && Array.isArray(m.l)) { for (const b of m.l) try { onBotMeta(String(b.id), b.m); } catch {} }   // (k179) sunucu botlarının bilgisi (ad, ulus, donanım)
      else if (m.t === 'ba' && Array.isArray(m.l)) { for (const a of m.l) try { onBotAnim(a); } catch {} }   // bot vuruş animasyonu
      else if (m.t === 'm' && m.id && m.m) { try { onMeta?.(String(m.id), m.m); } catch {} }   // (k213) gerçek oyuncu bilgisi
      else if (m.t === 'ml' && Array.isArray(m.l)) { for (const x of m.l) try { onMeta?.(String(x.id), x.m); } catch {} }
      else if (m.t === 'cv' && Array.isArray(m.l)) { try { onCanli?.(m.l); } catch {} }   // (k216) yakındaki bağlı / hayalet oyuncular
      else if (m.t === 'ayr' && m.id) { try { onAyril?.(String(m.id)); } catch {} }
      else if (m.t === 'bs') { try { dispatchEvent(new CustomEvent('ko-bot-sifa', { detail: m })); } catch {} }   // (k260) partideki rahip bot iyileştirdi
      else if (m.t === 'pm') { try { dispatchEvent(new CustomEvent('ko-ws-pm', { detail: m })); } catch {} }   // (k211) özel mesaj
      else if (m.t === 'c') { try { dispatchEvent(new CustomEvent('ko-ws-sohbet', { detail: m })); } catch {} }   // (k208) sohbet
      else if (m.t === 'bpv') { try { dispatchEvent(new CustomEvent('ko-bot-vurus', { detail: m })); } catch {} }   // (k202) parti botunun öldürdüğü mob (ödül bende)
      else if (m.t === 'bpk') { try { dispatchEvent(new CustomEvent('ko-bot-parti', { detail: m })); } catch {} }   // (k193) bota parti daveti yanıtı
      else if (m.t === 'kl') { try { dispatchEvent(new CustomEvent('ko-olum-duyuru', { detail: m })); } catch {} }   // (k286) öldürme duyurusu
      else if (m.t === 'pvp' && m.p) { try { onPvp?.(m.p); } catch {} }   // (k279) bot → oyuncu vuruşu (Realtime yerine oyun sunucusundan)
      else if (m.t === 'bf' && Array.isArray(m.l)) { for (const f of m.l) try { onBotFx(String(f.id), f.p); } catch {} }   // (k183) bot yetenek efekti
    };
    const kopt = () => { hazir = false; ws = null; if (!kapali) { deneme = Math.min(deneme + 1, 6); zaman = setTimeout(ac, Math.min(5000, 300 * 2 ** deneme)); } };
    ws.onclose = (e) => { durum('kopuk kod=' + (e?.code ?? '?')); kopt(); }; ws.onerror = () => { try { ws?.close(); } catch {} };
  }
  // (18.12) RTT ölçümü yalnız ?perf=1 iken (oyuncu trafiğine ek yük yok): 2 sn'de bir ping
  const PERF_WS = /[?&]perf=1\b/.test(location.search);
  if (PERF_WS) document.addEventListener('visibilitychange', () => { if (document.hidden) for (const n of sayac.pingBekle.keys()) pingGizli.add(n); });
  if (PERF_WS) setInterval(() => { if (!(hazir && ws?.readyState === 1)) return; const n = ++sayac.pingNo; sayac.pingBekle.set(n, performance.now()); if (document.hidden) pingGizli.add(n); if (pingGizli.size > 40) pingGizli.clear(); if (sayac.pingBekle.size > 20) sayac.pingBekle.delete(sayac.pingBekle.keys().next().value); try { gonderHam(JSON.stringify({ t: 'ping', n })); } catch {} }, 2000);
  ac();
  return {
    gonder(pl) { if (hazir && ws?.readyState === 1) { try { gonderHam(JSON.stringify({ t: 'pos', p: pl })); sayac.giden++; } catch {} } },
    // sunucuya vuruş isteği: yanıt (sonuç nesnesi) ya da null (hata / bağlı değil / zaman aşımı → çağıran eski yola döner)
    vur(mob, mx, mz) {
      if (!(hazir && ws?.readyState === 1)) return Promise.resolve(null);
      return new Promise((coz) => { const n = ++no; const z = setTimeout(() => { bekleyen.delete(n); coz(null); }, 9000); bekleyen.set(n, { coz, z }); try { gonderHam(JSON.stringify({ t: 'vur', n, mob, mx, mz })); } catch { bekleyen.delete(n); clearTimeout(z); coz(null); } });
    },
    yet(skill, mob, mx, mz) {
      if (!(hazir && ws?.readyState === 1)) return Promise.resolve(null);
      return new Promise((coz) => { const n = ++no; const z = setTimeout(() => { bekleyen.delete(n); coz(null); }, 9000); bekleyen.set(n, { coz, z }); try { gonderHam(JSON.stringify({ t: 'yet', n, skill, mob, mx, mz })); } catch { bekleyen.delete(n); clearTimeout(z); coz(null); } });
    },
    ozel(o) { if (!(hazir && ws?.readyState === 1)) return false; try { gonderHam(JSON.stringify(o)); return true; } catch { return false; } },   // (k193) bot partisi mesajları
    kapat() { kapali = true; clearTimeout(zaman); try { ws?.close(); } catch {} },
    sayac, get hazir() { return hazir; },
  };
}
