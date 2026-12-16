// Oyun sunucusu bağlantısı (aşama 2a, DENEME). Konum paketlerini Türkiye'deki oyun sunucusuna da gönderir ve
// oradan gelen yakın-oyuncu konumlarını verir. Supabase Realtime yolu aynen çalışmaya devam eder (çift gönderim).
// Varsayılan AÇIK. Sunucuya bağlıyken konum yalnız buradan gider; bağlı değilse Supabase Realtime yedek yol olarak kullanılır.
export const WS_URL = 'wss://ws.euroko.pro/oyun';

export function wsAcikMi() {
  try { if (/[?&]ws=0\b/.test(location.search) || localStorage.getItem('ko-ws') === '0') return false; } catch {}
  return true;   // varsayılan AÇIK; kapatmak: ?ws=0 veya localStorage 'ko-ws'='0'
}

export function baglan({ sb, charId, kanal, onPos, onDurum = () => {} }) {
  let ws = null, hazir = false, kapali = false, deneme = 0, zaman = null, sayac = { gelen: 0, giden: 0 };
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
      else if (m.t === 'pb' && Array.isArray(m.l)) { for (const p of m.l) { sayac.gelen++; onPos(p); } }
      else if (m.t === 'pos' && m.p) { sayac.gelen++; onPos(m.p); }
    };
    const kopt = () => { hazir = false; ws = null; if (!kapali) { deneme = Math.min(deneme + 1, 6); zaman = setTimeout(ac, Math.min(5000, 300 * 2 ** deneme)); } };
    ws.onclose = (e) => { durum('kopuk kod=' + (e?.code ?? '?')); kopt(); }; ws.onerror = () => { try { ws?.close(); } catch {} };
  }
  ac();
  return {
    gonder(pl) { if (hazir && ws?.readyState === 1) { try { ws.send(JSON.stringify({ t: 'pos', p: pl })); sayac.giden++; } catch {} } },
    kapat() { kapali = true; clearTimeout(zaman); try { ws?.close(); } catch {} },
    sayac, get hazir() { return hazir; },
  };
}
