// ASGARD — Knight Cash satın alma: iyzico Checkout Form (k185).
//   POST /odeme/baslat  { paket, char }  (Authorization: Bearer <oyuncunun Supabase jetonu>)
//        → kc_siparis_olustur (oyuncunun kendi oturumuyla; karakter ona mı ait, paket var mı) → iyzico ödeme formu → { url }
//   POST /odeme/donus   (iyzico, oyuncunun tarayıcısı üzerinden: token)
//        → iyzico'dan sonuç sorgulanır (paymentStatus SUCCESS, sepet = sipariş, tutar, para birimi) → kc_siparis_onayla → siteye yönlendir
// Anahtarlar yalnız bu sunucunun ortam dosyasında: IYZICO_API_KEY, IYZICO_SECRET_KEY, IYZICO_URL (sandbox: https://sandbox-api.iyzipay.com)
import crypto from 'node:crypto';
import { postJson } from './db.js';

const API = process.env.IYZICO_API_KEY || '', GIZLI = process.env.IYZICO_SECRET_KEY || '';
const IYZ = (process.env.IYZICO_URL || 'https://api.iyzipay.com').replace(/\/$/, '');
const SITE = (process.env.SITE_URL || 'https://www.euroko.pro').replace(/\/$/, '');
const DONUS = (process.env.ODEME_DONUS_URL || 'https://ws.euroko.pro/odeme/donus');
const SIR = process.env.SUPABASE_SECRET || '';
export const odemeHazir = () => !!(API && GIZLI && SIR);

function iyzicoImza(yol, govde) {
  const rnd = Date.now() + '' + crypto.randomInt(100000000, 999999999);
  const imza = crypto.createHmac('sha256', GIZLI).update(rnd + yol + govde).digest('hex');
  return { Authorization: 'IYZWSv2 ' + Buffer.from(`apiKey:${API}&randomKey:${rnd}&signature:${imza}`).toString('base64'), 'x-iyzi-rnd': rnd };
}
async function iyzico(yol, govde) {
  const ham = JSON.stringify(govde);
  const r = await fetch(IYZ + yol, { method: 'POST', headers: { 'content-type': 'application/json', accept: 'application/json', ...iyzicoImza(yol, ham) }, body: ham, signal: AbortSignal.timeout(15000) });
  return r.json();
}
const para = (n) => Number(n).toFixed(2);

function govdeOku(q, sinir = 8192) {
  return new Promise((coz, red) => {
    let v = ''; q.on('data', (c) => { v += c; if (v.length > sinir) { red(new Error('büyük')); q.destroy(); } });
    q.on('end', () => coz(v)); q.on('error', red);
  });
}
function json(s, kod, o, koken) {
  s.writeHead(kod, { 'content-type': 'application/json', ...(koken ? { 'access-control-allow-origin': koken, vary: 'origin' } : {}) });
  s.end(JSON.stringify(o));
}

export async function odemeIstek(q, s, { url: SB, anon, izinli }) {
  const koken = q.headers.origin && izinli.includes(q.headers.origin) ? q.headers.origin : null;
  if (q.method === 'OPTIONS' && q.url === '/odeme/baslat') {
    s.writeHead(204, { 'access-control-allow-origin': koken || izinli[0], 'access-control-allow-methods': 'POST', 'access-control-allow-headers': 'authorization, content-type', 'access-control-max-age': '600', vary: 'origin' });
    return s.end();
  }
  if (q.method === 'POST' && q.url === '/odeme/baslat') {
    if (!koken) return json(s, 403, { ok: false, reason: 'izin yok' });
    if (!odemeHazir()) return json(s, 503, { ok: false, reason: 'Ödeme sistemi henüz açılmadı.' }, koken);
    try {
      const jeton = String(q.headers.authorization || '').replace(/^Bearer\s+/i, '');
      const g = JSON.parse(await govdeOku(q) || '{}');
      const paket = Number(g.paket), char = Number(g.char);
      if (!jeton || !Number.isInteger(paket) || !Number.isInteger(char)) return json(s, 400, { ok: false, reason: 'eksik bilgi' }, koken);
      // sipariş oyuncunun kendi oturumuyla açılır (karakter sahipliği veritabanında denetlenir)
      const r = await postJson(`${SB}/rest/v1/rpc/kc_siparis_olustur`, { apikey: anon, Authorization: 'Bearer ' + jeton, 'Content-Profile': 'ko98' }, { p_char: char, p_paket: paket });
      const sp = r.json;
      if (r.durum !== 200 || !sp?.ok) return json(s, 400, { ok: false, reason: sp?.reason || 'Sipariş açılamadı.' }, koken);
      const ip = String(q.headers['x-forwarded-for'] || q.socket.remoteAddress || '').split(',')[0].trim() || '85.34.78.112';
      const ad = String(sp.ad || 'Oyuncu').slice(0, 40);
      const cevap = await iyzico('/payment/iyzipos/checkoutform/initialize/auth/ecom', {
        locale: 'tr', conversationId: String(sp.id), price: para(sp.tutar), paidPrice: para(sp.tutar), currency: 'TRY', basketId: String(sp.id),
        paymentGroup: 'PRODUCT', callbackUrl: DONUS, enabledInstallments: [1],
        buyer: { id: String(char), name: ad, surname: 'EuroKo', email: sp.eposta || 'oyuncu@euroko.pro', identityNumber: '11111111111',
          registrationAddress: 'Turkiye', city: 'Istanbul', country: 'Turkey', ip },
        billingAddress: { contactName: ad + ' EuroKo', city: 'Istanbul', country: 'Turkey', address: 'Turkiye' },
        basketItems: [{ id: 'KC' + sp.kc, name: `${sp.kc} Knight Cash`, category1: 'Oyun', itemType: 'VIRTUAL', price: para(sp.tutar) }],
      });
      if (cevap?.status !== 'success' || !cevap.token || !cevap.paymentPageUrl) {
        await postJson(`${SB}/rest/v1/rpc/kc_siparis_isle`, { apikey: SIR, 'Content-Profile': 'ko98' }, { p_id: sp.id, p_token: null, p_hata: String(cevap?.errorMessage || 'başlatılamadı').slice(0, 200) }).catch(() => {});
        return json(s, 502, { ok: false, reason: 'Ödeme sayfası açılamadı: ' + (cevap?.errorMessage || 'bilinmeyen hata') }, koken);
      }
      await postJson(`${SB}/rest/v1/rpc/kc_siparis_isle`, { apikey: SIR, 'Content-Profile': 'ko98' }, { p_id: sp.id, p_token: cevap.token, p_hata: null });
      return json(s, 200, { ok: true, url: cevap.paymentPageUrl, siparis: sp.id }, koken);
    } catch (e) { console.warn('odeme baslat', e?.message || e); return json(s, 500, { ok: false, reason: 'Ödeme başlatılamadı.' }, koken); }
  }
  if (q.method === 'POST' && q.url === '/odeme/donus') {
    let hedef = `${SITE}/magaza.html?kc=1&odeme=hata`;
    try {
      const token = new URLSearchParams(await govdeOku(q)).get('token') || '';
      if (token && odemeHazir()) {
        const d = await iyzico('/payment/iyzipos/checkoutform/auth/ecom/detail', { locale: 'tr', token });
        const id = Number(d?.basketId);
        if (d?.status === 'success' && d.paymentStatus === 'SUCCESS' && d.currency === 'TRY' && Number.isInteger(id) && (d.fraudStatus == null || Number(d.fraudStatus) === 1)) {
          const r = await postJson(`${SB}/rest/v1/rpc/kc_siparis_onayla`, { apikey: SIR, 'Content-Profile': 'ko98' }, { p_id: id, p_token: token, p_odeme_id: String(d.paymentId || ''), p_odenen: Number(d.paidPrice) });
          if (r.durum === 200 && r.json?.ok) hedef = `${SITE}/magaza.html?kc=1&odeme=tamam&miktar=${r.json.kc}`;
          else console.warn('odeme onay', id, JSON.stringify(r.json).slice(0, 200));
        } else if (Number.isInteger(id)) {
          await postJson(`${SB}/rest/v1/rpc/kc_siparis_isle`, { apikey: SIR, 'Content-Profile': 'ko98' }, { p_id: id, p_token: null, p_hata: String(d?.errorMessage || d?.paymentStatus || 'ödeme başarısız').slice(0, 200) }).catch(() => {});
        }
      }
    } catch (e) { console.warn('odeme donus', e?.message || e); }
    s.writeHead(303, { location: hedef }); return s.end();
  }
  return false;
}
