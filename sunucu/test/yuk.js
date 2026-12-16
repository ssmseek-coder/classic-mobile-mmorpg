// Yük testi: N sahte oyuncu aynı haritada konum gönderir. Kullanım: node test/yuk.js <oyuncu> <saniye> <alan_kenari>
// Sunucu örneği YUK_TESTI=1 ile ayrı portta (127.0.0.1:8090) çalışmalıdır; canlı servise bağlanmaz.
import WebSocket from 'ws';
import http from 'node:http';
const N = Number(process.argv[2] || 100), SURE = Number(process.argv[3] || 20), ALAN = Number(process.argv[4] || 400);
const URL = process.env.YUK_URL || 'ws://127.0.0.1:8090/oyun', SAGLIK = process.env.YUK_SAGLIK || 'http://127.0.0.1:8090/saglik';
const bots = []; let gelenPaket = 0, gelen = 0, giden = 0, baglandi = 0; const gec = [];
const rnd = (a) => Math.random() * a;
for (let i = 0; i < N; i++) {
  const b = { id: 9000000 + i, x: rnd(ALAN), z: rnd(ALAN), a: rnd(6.28), s: Date.now() };
  b.ws = new WebSocket(URL);
  b.ws.on('open', () => b.ws.send(JSON.stringify({ t: 'giris', jeton: 'yuk', char: String(b.id), zone: 'yuk', kanal: 1, x: b.x, z: b.z })));
  b.ws.on('message', (d) => {
    gelen++;
    const m = JSON.parse(d);
    if (m.t === 'hazir') { baglandi++; b.hazir = true; }
    else if (m.t === 'pb') { gelenPaket += m.l.length; const now = Date.now(); for (const p of m.l) if (p.t0 && gec.length < 300000) gec.push(now - p.t0); }
  });
  b.ws.on('error', () => {}); bots.push(b);
}
const dt = 0.1;
const donguId = setInterval(() => {
  for (const b of bots) {
    if (!b.hazir || b.ws.readyState !== 1) continue;
    if (Math.random() < 0.05) b.a = rnd(6.28);
    b.x = Math.min(ALAN, Math.max(0, b.x + Math.cos(b.a) * 5.25 * dt)); b.z = Math.min(ALAN, Math.max(0, b.z + Math.sin(b.a) * 5.25 * dt));
    b.ws.send(JSON.stringify({ t: 'pos', p: { id: String(b.id), s: ++b.s, x: +b.x.toFixed(2), y: 0, z: +b.z.toFixed(2), yaw: +b.a.toFixed(2), t0: Date.now() } })); giden++;
  }
}, dt * 1000);
function saglik() { return new Promise((r) => http.get(SAGLIK, (res) => { let d = ''; res.on('data', (c) => d += c); res.on('end', () => { try { r(JSON.parse(d)); } catch { r(null); } }); }).on('error', () => r(null))); }
setTimeout(async () => {
  clearInterval(donguId);
  const sg = await saglik();
  gec.sort((a, b) => a - b); const p = (q) => gec.length ? gec[Math.min(gec.length - 1, Math.floor(gec.length * q))] : null;
  console.log(JSON.stringify({ oyuncu: N, sure_sn: SURE, alan: ALAN, baglandi, giden_sn: Math.round(giden / SURE), gelen_mesaj_sn: Math.round(gelen / SURE), gelen_paket_sn: Math.round(gelenPaket / SURE),
    gecikme_ms: { p50: p(0.5), p95: p(0.95), p99: p(0.99), max: gec[gec.length - 1] ?? null }, sunucu: sg ? { olcum: sg.olcum, iletilen: sg.iletilen, reddedilen: sg.reddedilen } : null }));
  for (const b of bots) try { b.ws.close(); } catch {}
  setTimeout(() => process.exit(0), 300);
}, SURE * 1000);
