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
// (k186) PayTR iFrame API: PAYTR_MERCHANT_ID, PAYTR_MERCHANT_KEY, PAYTR_MERCHANT_SALT, PAYTR_TEST (1 = deneme). PayTR anahtarı varsa PayTR kullanılır.
const P_ID = process.env.PAYTR_MERCHANT_ID || '', P_KEY = process.env.PAYTR_MERCHANT_KEY || '', P_SALT = process.env.PAYTR_MERCHANT_SALT || '';
const P_TEST = process.env.PAYTR_TEST === '1' ? '1' : '0';
const paytrHazir = () => !!(P_ID && P_KEY && P_SALT && SIR);
export const odemeHazir = () => paytrHazir() || !!(API && GIZLI && SIR);
const paytrImza = (str) => crypto.createHmac('sha256', P_KEY).update(str).digest('base64');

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
      if (paytrHazir()) {   // PayTR: sipariş numarası "KC<id>", tutar kuruş; ödeme sayfası sitede iframe içinde açılır
        const oid = 'KC' + sp.id, tutar = String(Math.round(Number(sp.tutar) * 100)), eposta = sp.eposta || 'oyuncu@euroko.pro';
        const sepet = Buffer.from(JSON.stringify([[`${sp.kc} Knight Cash`, para(sp.tutar), 1]])).toString('base64');
        const ni = '1', mi = '0', pb = 'TL';
        const alan = { merchant_id: P_ID, user_ip: ip, merchant_oid: oid, email: eposta, payment_amount: tutar, user_basket: sepet, no_installment: ni, max_installment: mi, currency: pb, test_mode: P_TEST,
          paytr_token: paytrImza(P_ID + ip + oid + eposta + tutar + sepet + ni + mi + pb + P_TEST + P_SALT), debug_on: '0', timeout_limit: '30', lang: 'tr',
          user_name: ad + ' EuroKo', user_address: 'Turkiye', user_phone: '05000000000',
          merchant_ok_url: `${SITE}/magaza.html?kc=1&odeme=bekle&s=${sp.id}`, merchant_fail_url: `${SITE}/magaza.html?kc=1&odeme=hata&s=${sp.id}` };
        const r2 = await fetch('https://www.paytr.com/odeme/api/get-token', { method: 'POST', headers: { 'content-type': 'application/x-www-form-urlencoded' }, body: new URLSearchParams(alan).toString(), signal: AbortSignal.timeout(15000) });
        const c2 = await r2.json().catch(() => null);
        if (c2?.status !== 'success' || !c2.token) {
          await postJson(`${SB}/rest/v1/rpc/kc_siparis_isle`, { apikey: SIR, 'Content-Profile': 'ko98' }, { p_id: sp.id, p_token: null, p_hata: String(c2?.reason || 'başlatılamadı').slice(0, 200) }).catch(() => {});
          return json(s, 502, { ok: false, reason: 'Ödeme sayfası açılamadı: ' + (c2?.reason || 'bilinmeyen hata') }, koken);
        }
        await postJson(`${SB}/rest/v1/rpc/kc_siparis_isle`, { apikey: SIR, 'Content-Profile': 'ko98' }, { p_id: sp.id, p_token: oid, p_hata: null });
        return json(s, 200, { ok: true, iframe: 'https://www.paytr.com/odeme/guvenli/' + c2.token, siparis: sp.id }, koken);
      }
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
  if (q.method === 'POST' && q.url === '/odeme/paytr') {   // PayTR bildirim adresi (PayTR paneline girilir): imza doğrulanır, "OK" dönülür
    try {
      const f = new URLSearchParams(await govdeOku(q));
      const oid = f.get('merchant_oid') || '', st = f.get('status') || '', tt = f.get('total_amount') || '';
      if (!paytrHazir() || paytrImza(oid + P_SALT + st + tt) !== f.get('hash')) { s.writeHead(400); return s.end('PAYTR notification failed: bad hash'); }
      const id = Number(oid.replace(/^KC/, ''));
      if (Number.isInteger(id) && id > 0) {
        if (st === 'success') {
          const r = await postJson(`${SB}/rest/v1/rpc/kc_siparis_onayla`, { apikey: SIR, 'Content-Profile': 'ko98' }, { p_id: id, p_token: oid, p_odeme_id: oid, p_odenen: Number(tt) / 100 });
          if (r.durum !== 200) { s.writeHead(500); return s.end('db'); }   // PayTR tekrar dener
          if (!r.json?.ok) console.warn('paytr onay', id, JSON.stringify(r.json).slice(0, 200));
        } else await postJson(`${SB}/rest/v1/rpc/kc_siparis_isle`, { apikey: SIR, 'Content-Profile': 'ko98' }, { p_id: id, p_token: null, p_hata: String(f.get('failed_reason_msg') || 'ödeme başarısız').slice(0, 200) }).catch(() => {});
      }
      s.writeHead(200, { 'content-type': 'text/plain' }); return s.end('OK');
    } catch (e) { console.warn('paytr bildirim', e?.message || e); s.writeHead(500); return s.end('hata'); }
  }
  return false;
}
