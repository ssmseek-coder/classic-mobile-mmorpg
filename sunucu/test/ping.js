// Sunucu üzerinde ping/pong doğrulaması: yerel bağlantı, giriş yapmadan 20 ping (oyun durumuna dokunmaz)
import WebSocket from 'ws';
const ws = new WebSocket('ws://127.0.0.1:8080/oyun');
const t = new Map(), rtt = [];
ws.on('open', () => { let n = 0; const iv = setInterval(() => { if (++n > 20) { clearInterval(iv); return; } t.set(n, performance.now()); ws.send(JSON.stringify({ t: 'ping', n })); }, 100); });
ws.on('message', (d) => { const m = JSON.parse(d); if (m.t === 'pong' && t.has(m.n)) rtt.push(performance.now() - t.get(m.n)); if (rtt.length === 20) { console.log('pong', rtt.length, '/20  ort_ms', (rtt.reduce((a, b) => a + b, 0) / 20).toFixed(2), 'max_ms', Math.max(...rtt).toFixed(2)); ws.close(); } });
ws.on('close', (c) => { if (rtt.length < 20) console.log('kapandı kod', c, 'pong', rtt.length); process.exit(0); });
setTimeout(() => { console.log('zaman aşımı, pong', rtt.length); process.exit(1); }, 8000);
