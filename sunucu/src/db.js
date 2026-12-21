// Supabase'e kalıcı (keep-alive) bağlantı: her çağrıda TLS el sıkışması (İstanbul↔Frankfurt ≈ birkaç yüz ms) olmasın.
import https from 'node:https';
import http from 'node:http';

const ajan = new https.Agent({ keepAlive: true, keepAliveMsecs: 20000, maxSockets: 16, maxFreeSockets: 8, scheduling: 'lifo' });
const ajanHttp = new http.Agent({ keepAlive: true, keepAliveMsecs: 20000, maxSockets: 16, maxFreeSockets: 8, scheduling: 'lifo' });   // (k179) VDS'te Supabase yerel (http://127.0.0.1) olabilir

// POST JSON → { durum, json }
export function postJson(url, basliklar, govde, zamanAsimi = 8000) {
  return istek('POST', url, basliklar, JSON.stringify(govde), zamanAsimi);
}
export function getJson(url, basliklar, zamanAsimi = 8000) { return istek('GET', url, basliklar, null, zamanAsimi); }

function istek(yontem, url, basliklar, govde, zamanAsimi) {
  return new Promise((coz, red) => {
    const u = new URL(url);
    const h = { ...basliklar, ...(govde != null ? { 'content-type': 'application/json', 'content-length': Buffer.byteLength(govde) } : {}) };
    const duz = u.protocol === 'http:';
    const r = (duz ? http : https).request({ agent: duz ? ajanHttp : ajan, method: yontem, hostname: u.hostname, port: u.port || (duz ? 80 : 443), path: u.pathname + u.search, headers: h, timeout: zamanAsimi }, (cevap) => {
      const parcalar = []; cevap.on('data', (c) => parcalar.push(c));
      cevap.on('end', () => { let json = null; try { json = JSON.parse(Buffer.concat(parcalar).toString('utf8')); } catch {} coz({ durum: cevap.statusCode, json }); });
    });
    r.on('timeout', () => r.destroy(new Error('zaman asimi')));
    r.on('error', red);
    if (govde != null) r.write(govde);
    r.end();
  });
}

// Bağlantıyı sıcak tut: boşta kalan soketler kapanmasın
export function sicakTut(url, anahtar) {
  const bak = () => { getJson(`${url}/rest/v1/`, { apikey: anahtar }, 5000).catch(() => {}); };
  bak(); return setInterval(bak, 15000).unref();
}
