// Oyun sunucusu bağlantısı (aşama 2a, DENEME). Konum paketlerini Türkiye'deki oyun sunucusuna da gönderir ve
// oradan gelen yakın-oyuncu konumlarını verir. Supabase Realtime yolu aynen çalışmaya devam eder (çift gönderim).
// Varsayılan AÇIK. Sunucuya bağlıyken konum yalnız buradan gider; bağlı değilse Supabase Realtime yedek yol olarak kullanılır.
export const WS_URL = 'wss://ws.euroko.pro/oyun';

export function wsAcikMi() {
  try { if (sessionStorage.getItem('ko-yeni-api') === '1') return false; } catch {}   // yeni API denemesinde jeton başka sistemden: oyun sunucusu şimdilik kapalı
  try { if (/[?&]ws=0\b/.test(location.search) || localStorage.getItem('ko-ws') === '0') return false; } catch {}
  return true;   // varsayılan AÇIK; kapatmak: ?ws=0 veya localStorage 'ko-ws'='0'
}

export const svYol = { vur: null, yet: null };   // net.js bağlanınca doldurur (yalnız ?sv=1)
export function svAcikMi() {
  try { return /[?&]sv=1\b/.test(location.search) || localStorage.getItem('ko-sv') === '1'; } catch { return false; }
}

export function baglan({ sb, charId, kanal, onPos, onDurum = () => {} }) {
  let ws = null, bekleyen = new Map(), no = 0, hazir = false, kapali = false, deneme = 0, zaman = null, sayac = { gelen: 0, giden: 0 };
  const durum = (d) => { try { onDurum(d); } catch {} };
  durum('baslatiliyor');
  async function ac() {
    if (kapali) return;
    let jeton = null; try { jeton = (await sb.auth.getSession())?.data?.session?.access_token; } catch {}
    if (!jeton) { durum('jeton yok'); zaman = setTimeout(ac, 5000); return; }
    try { ws = new WebSocket(WS_URL); } catch { durum('hata'); return; }
    ws.onopen = () => ws.send(JSON.stringify({ t: 'giris', jeton, char: String(charId), kanal }));
    ws.onmessage = (e) => {
      let m; try { m = JSON.parse(e.data); } catch { return; }
      if (m.t === 'hazir') { hazir = true; deneme = 0; durum('bagli'); }
      else if (m.t === 'vur' || m.t === 'yet') { const b = bekleyen.get(m.n); if (b) { bekleyen.delete(m.n); clearTimeout(b.z); b.coz(m.hata ? null : m.r); } }
      else if (m.t === 'pb' && Array.isArray(m.l)) { for (const p of m.l) { sayac.gelen++; onPos(p); } }
      else if (m.t === 'pos' && m.p) { sayac.gelen++; onPos(m.p); }
    };
    const kopt = () => { hazir = false; ws = null; if (!kapali) { deneme = Math.min(deneme + 1, 6); zaman = setTimeout(ac, Math.min(5000, 300 * 2 ** deneme)); } };
    ws.onclose = (e) => { durum('kopuk kod=' + (e?.code ?? '?')); kopt(); }; ws.onerror = () => { try { ws?.close(); } catch {} };
  }
  ac();
  return {
    gonder(pl) { if (hazir && ws?.readyState === 1) { try { ws.send(JSON.stringify({ t: 'pos', p: pl })); sayac.giden++; } catch {} } },
    // sunucuya vuruş isteği: yanıt (sonuç nesnesi) ya da null (hata / bağlı değil / zaman aşımı → çağıran eski yola döner)
    vur(mob, mx, mz) {
      if (!(hazir && ws?.readyState === 1)) return Promise.resolve(null);
      return new Promise((coz) => { const n = ++no; const z = setTimeout(() => { bekleyen.delete(n); coz(null); }, 9000); bekleyen.set(n, { coz, z }); try { ws.send(JSON.stringify({ t: 'vur', n, mob, mx, mz })); } catch { bekleyen.delete(n); clearTimeout(z); coz(null); } });
    },
    yet(skill, mob, mx, mz) {
      if (!(hazir && ws?.readyState === 1)) return Promise.resolve(null);
      return new Promise((coz) => { const n = ++no; const z = setTimeout(() => { bekleyen.delete(n); coz(null); }, 9000); bekleyen.set(n, { coz, z }); try { ws.send(JSON.stringify({ t: 'yet', n, skill, mob, mx, mz })); } catch { bekleyen.delete(n); clearTimeout(z); coz(null); } });
    },
    kapat() { kapali = true; clearTimeout(zaman); try { ws?.close(); } catch {} },
    sayac, get hazir() { return hazir; },
  };
}
