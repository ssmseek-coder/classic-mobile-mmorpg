// (k212) Site "İletişim" formu: POST /iletisim → mesaj e-posta olarak ILETISIM_ALICI adresine gider.
// Gönderim, bağımlılıksız küçük bir SMTP istemcisiyle (TLS 465, AUTH LOGIN) yapılır. Ayarlar /etc/asgard/ortam.env:
//   SMTP_HOST (vars. smtp.gmail.com), SMTP_PORT (465), SMTP_USER, SMTP_PASS (Gmail uygulama şifresi), ILETISIM_ALICI
import tls from 'node:tls';
import net from 'node:net';
import { appendFile } from 'node:fs/promises';

const ALICI = () => process.env.ILETISIM_ALICI || 'ssmseek@gmail.com';
const sinir = new Map();   // ip → [zamanlar]  (10 dakikada en fazla 3 mesaj)
const b64 = (s) => Buffer.from(String(s), 'utf8').toString('base64');
const baslik = (s) => `=?UTF-8?B?${b64(s)}?=`;
const temiz = (s, n) => String(s ?? '').replace(/\r/g, '').trim().slice(0, n);

// (k215) önce 465 (doğrudan TLS), olmazsa 587 (STARTTLS); IPv4 zorunlu (IPv6 yolu kapalı sunucularda bağlantı boş hatayla düşüyordu)
async function smtpGonder(o) {
  const portlar = o.port && o.port !== 465 ? [o.port] : [465, 587]; let son;
  for (const port of portlar) { try { return await smtpDene({ ...o, port }); } catch (h) { son = h; console.warn(`[iletisim] ${o.host}:${port} →`, h?.code || '', h?.message || String(h)); } }
  throw son;
}
function smtpDene({ host, port, user, pass, from, to, replyTo, subject, text }) {
  return new Promise((coz, reddet) => {
    const starttls = port !== 465;
    let s = starttls ? net.connect({ host, port, family: 4, timeout: 15000 }) : tls.connect({ host, port, family: 4, servername: host, timeout: 15000 });
    let tampon = '', adim = 0, bitti = false;
    const govde = text.replace(/\n/g, '\r\n').replace(/^\./gm, '..');
    const mesaj = [
      `From: ${baslik('EUROKO Site')} <${from}>`, `To: <${to}>`, ...(replyTo ? [`Reply-To: <${replyTo}>`] : []),
      `Subject: ${baslik(subject)}`, `Date: ${new Date().toUTCString()}`, 'MIME-Version: 1.0',
      'Content-Type: text/plain; charset=UTF-8', 'Content-Transfer-Encoding: base64', '',
      b64(govde).replace(/.{76}/g, '$&\r\n'), '.',
    ].join('\r\n');
    const komutlar = [
      [220, 'EHLO euroko.pro'], ...(starttls ? [[250, 'STARTTLS'], [220, null], [250, 'AUTH LOGIN']] : [[250, 'AUTH LOGIN']]),
      [334, b64(user)], [334, b64(pass)],
      [235, `MAIL FROM:<${from}>`], [250, `RCPT TO:<${to}>`], [250, 'DATA'], [354, mesaj], [250, 'QUIT'],
    ];
    const bitir = (h) => { if (bitti) return; bitti = true; try { s.destroy(); } catch {} h ? reddet(h) : coz(); };
    const veri = (d) => {
      tampon += d.toString('utf8');
      const satirlar = tampon.split('\r\n'); tampon = satirlar.pop();
      for (const l of satirlar) {
        if (!/^\d{3} /.test(l)) continue;
        const kod = Number(l.slice(0, 3));
        if (adim >= komutlar.length) return bitir();
        if (kod !== komutlar[adim][0]) return bitir(new Error(`SMTP beklenen ${komutlar[adim][0]}, gelen: ${l.slice(0, 120)}`));
        const k = komutlar[adim][1]; adim++;
        if (k === null) {   // STARTTLS kabul edildi: bağlantı TLS'e yükseltilir, EHLO tekrarlanır
          s.removeAllListeners('data'); tampon = '';
          s = tls.connect({ socket: s, servername: host }, () => { s.write('EHLO euroko.pro\r\n'); });
          s.on('data', veri); s.on('error', (h) => bitir(h));
          return;
        }
        s.write(k + '\r\n');
        if (adim === komutlar.length) setTimeout(() => bitir(), 300);
      }
    };
    s.on('data', veri);
    s.on('timeout', () => bitir(Object.assign(new Error('SMTP zaman aşımı'), { code: 'ZAMAN' })));
    s.on('error', (h) => bitir(h));
  });
}

export async function iletisimIstek(q, s, izinli) {
  const koken = q.headers.origin && izinli.includes(q.headers.origin) ? q.headers.origin : null;
  const cevap = (kod, j) => { s.writeHead(kod, { 'content-type': 'application/json', 'access-control-allow-origin': koken || izinli[0] }); s.end(JSON.stringify(j)); };
  if (q.method === 'OPTIONS') { s.writeHead(204, { 'access-control-allow-origin': koken || izinli[0], 'access-control-allow-methods': 'POST', 'access-control-allow-headers': 'content-type', 'access-control-max-age': '600' }); return s.end(); }
  if (q.method !== 'POST' || !koken) return cevap(403, { ok: false, reason: 'İzin yok.' });
  let ham = ''; for await (const p of q) { ham += p; if (ham.length > 12000) return cevap(413, { ok: false, reason: 'Mesaj çok uzun.' }); }
  let v; try { v = JSON.parse(ham); } catch { return cevap(400, { ok: false, reason: 'Geçersiz istek.' }); }
  if (v.web) return cevap(200, { ok: true });   // bot tuzağı (gizli alan doluysa sessizce yut)
  const ad = temiz(v.ad, 60), eposta = temiz(v.eposta, 120), konu = temiz(v.konu, 120) || 'Genel', metin = temiz(v.mesaj, 4000);
  if (ad.length < 2 || metin.length < 10) return cevap(400, { ok: false, reason: 'Adını ve en az 10 karakterlik mesajını yaz.' });
  if (!/^[^\s@<>]+@[^\s@<>]+\.[^\s@<>]+$/.test(eposta)) return cevap(400, { ok: false, reason: 'Geçerli bir e-posta adresi yaz.' });
  const ip = String(q.headers['cf-connecting-ip'] || q.headers['x-forwarded-for'] || q.socket.remoteAddress || '').split(',')[0].trim();
  const simdi = Date.now(), l = (sinir.get(ip) || []).filter((t) => simdi - t < 600000);
  if (l.length >= 3) return cevap(429, { ok: false, reason: 'Çok sık mesaj gönderdin, biraz sonra tekrar dene.' });
  l.push(simdi); sinir.set(ip, l); if (sinir.size > 5000) sinir.clear();
  const kayit = { t: new Date().toISOString(), ip, ad, eposta, konu, metin };
  appendFile('/tmp/asgard-iletisim.jsonl', JSON.stringify(kayit) + '\n').catch(() => {});   // yedek kayıt
  // (k217) sunucu firması dışarıya SMTP'yi (465/587) kapatıyor: varsayılan olarak mesaj yalnız yedeğe yazılır, e-postayı site (FormSubmit) gönderir.
  //   SMTP_ACIK=1 ile eski yol (doğrudan Gmail) yeniden açılır.
  if (process.env.SMTP_ACIK !== '1') { console.log('[iletisim] kayıt:', ad, eposta, konu); return cevap(200, { ok: true, yedek: true }); }
  const user = process.env.SMTP_USER, pass = process.env.SMTP_PASS;
  if (!user || !pass) { console.warn('[iletisim] SMTP ayarlı değil, mesaj yalnız yedeğe yazıldı'); return cevap(503, { ok: false, reason: 'Mesaj sistemi henüz hazır değil, lütfen daha sonra dene.' }); }
  try {
    await smtpGonder({
      host: process.env.SMTP_HOST || 'smtp.gmail.com', port: Number(process.env.SMTP_PORT) || 0, user, pass,
      from: user, to: ALICI(), replyTo: eposta, subject: `[EUROKO İletişim] ${konu} — ${ad}`,
      text: `Ad: ${ad}\nE-posta: ${eposta}\nKonu: ${konu}\nTarih: ${kayit.t}\nIP: ${ip}\n\n${metin}\n`,
    });
    return cevap(200, { ok: true });
  } catch (h) {
    console.warn('[iletisim] gönderilemedi:', h?.code || '', h?.message || String(h));
    return cevap(502, { ok: false, reason: 'Mesaj şu an gönderilemedi, lütfen daha sonra tekrar dene.' });
  }
}
