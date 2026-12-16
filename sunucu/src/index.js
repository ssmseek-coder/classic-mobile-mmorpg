// ASGARD oyun sunucusu — İSKELET (aşama 2'ye hazırlık). Henüz canlı oyuna bağlı değil.
// Görevleri: sağlık ucu, WebSocket bağlantısı + kimlik doğrulama (Supabase JWT), harita döngüsü, alan filtresi,
// konum doğrulaması (hız tavanı). Savaş/mob aşama 3'te.
import http from 'node:http';
import { WebSocketServer } from 'ws';
import { Izgara } from './alan.js';

const PORT = Number(process.env.PORT || 8080);
const SUPABASE_URL = process.env.SUPABASE_URL || '';
const SUPABASE_ANON = process.env.SUPABASE_ANON_KEY || '';
const TICK_MS = 100;                 // 10 Hz yayın
const MAX_HIZ = 5.25 * 3.2 + 2;      // birim/sn: GM hızı (%300) + pay
const baslangic = Date.now();

const haritalar = new Map();          // zone → { izgara, oyuncular: Map(id → o) }
const istatistik = { baglanti: 0, mesaj: 0, reddedilen: 0 };

function harita(zone) {
  let h = haritalar.get(zone);
  if (!h) haritalar.set(zone, (h = { izgara: new Izgara(), oyuncular: new Map() }));
  return h;
}

// Kimlik: istemci Supabase erişim jetonunu gönderir; Supabase /auth/v1/user ile doğrulanır (imza kontrolü Supabase'te).
async function dogrula(jeton) {
  if (!SUPABASE_URL || !jeton) return null;
  try {
    const r = await fetch(SUPABASE_URL + '/auth/v1/user', { headers: { apikey: SUPABASE_ANON, Authorization: 'Bearer ' + jeton } });
    if (!r.ok) return null;
    const u = await r.json(); return u?.id || null;
  } catch { return null; }
}

const sunucu = http.createServer((q, s) => {
  if (q.url === '/saglik') {
    const oyuncu = [...haritalar.values()].reduce((a, h) => a + h.oyuncular.size, 0);
    s.writeHead(200, { 'content-type': 'application/json' });
    return s.end(JSON.stringify({ ok: true, calisma_sn: Math.round((Date.now() - baslangic) / 1000), oyuncu, harita: haritalar.size, ...istatistik }));
  }
  s.writeHead(404); s.end();
});

const wss = new WebSocketServer({ server: sunucu, path: '/oyun', maxPayload: 4096 });

wss.on('connection', (ws) => {
  istatistik.baglanti++;
  let o = null;
  const kimlik = setTimeout(() => { if (!o) ws.close(4001, 'kimlik'); }, 5000);
  ws.on('message', async (ham) => {
    istatistik.mesaj++;
    let m; try { m = JSON.parse(ham); } catch { return; }
    if (!o) {                                         // ilk mesaj: { t:'giris', jeton, char, zone, x, z }
      if (m.t !== 'giris') return;
      const uid = await dogrula(m.jeton);
      if (!uid) { ws.close(4003, 'yetkisiz'); return; }
      // Aşama 2: karakterin bu hesaba ait olduğu Supabase'ten doğrulanacak (char sahibi == uid) ve konum sunucudan alınacak.
      o = { id: String(m.char), uid, zone: String(m.zone || 'moradon'), x: Number(m.x) || 0, z: Number(m.z) || 0, yaw: 0, ws, t: Date.now() };
      clearTimeout(kimlik);
      const h = harita(o.zone); h.oyuncular.set(o.id, o); h.izgara.koy(o.id, o.x, o.z);
      return;
    }
    if (m.t === 'pos') {                              // { t:'pos', x, z, yaw }
      const dt = Math.max(0.05, (Date.now() - o.t) / 1000), x = Number(m.x), z = Number(m.z);
      if (!Number.isFinite(x) || !Number.isFinite(z)) return;
      const hiz = Math.hypot(x - o.x, z - o.z) / dt;
      if (hiz > MAX_HIZ) { istatistik.reddedilen++; ws.send(JSON.stringify({ t: 'duzelt', x: o.x, z: o.z })); return; }   // sunucu konumuna geri çek
      o.x = x; o.z = z; o.yaw = Number(m.yaw) || 0; o.t = Date.now();
      harita(o.zone).izgara.koy(o.id, x, z);
    }
  });
  ws.on('close', () => {
    clearTimeout(kimlik);
    if (o) { const h = harita(o.zone); h.oyuncular.delete(o.id); h.izgara.sil(o.id); }
  });
});

// Harita döngüsü: her oyuncuya yalnız yakınındakilerin konumunu gönder
setInterval(() => {
  for (const h of haritalar.values()) {
    for (const o of h.oyuncular.values()) {
      if (o.ws.readyState !== 1) continue;
      const l = [];
      for (const id of h.izgara.yakin(o.x, o.z)) { if (id === o.id) continue; const d = h.oyuncular.get(id); if (d) l.push([d.id, +d.x.toFixed(1), +d.z.toFixed(1), +d.yaw.toFixed(2)]); }
      if (l.length) o.ws.send(JSON.stringify({ t: 'p', l }));
    }
  }
}, TICK_MS);

sunucu.listen(PORT, () => console.log('oyun sunucusu dinliyor', PORT));
process.on('SIGTERM', () => { wss.close(); sunucu.close(() => process.exit(0)); });
