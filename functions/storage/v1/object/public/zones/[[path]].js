// (k312) Harita / ses / tablo dosyaları için yedek yol: bazı ülkelerde internet sağlayıcıları *.supabase.co alan adını engelliyor
//   (2026: Hindistan, BAE, Yemen …). İstemci doğrudan erişemezse dosyaları buradan (euroko.pro) alır; Cloudflare dosyayı Supabase'ten çekip kenarda önbelleğe koyar.
const KAYNAK = 'https://vjduauwcxpnlxztvjdin.supabase.co/storage/v1/object/public/zones/';
export async function onRequest({ request, params, waitUntil }) {
  if (request.method === 'OPTIONS') return new Response(null, { headers: { 'access-control-allow-origin': '*', 'access-control-allow-headers': '*', 'access-control-allow-methods': 'GET, HEAD, OPTIONS' } });
  if (request.method !== 'GET' && request.method !== 'HEAD') return new Response('yalnız GET', { status: 405 });
  const yol = (Array.isArray(params.path) ? params.path : [params.path]).filter(Boolean).map(encodeURIComponent).join('/');
  if (!yol) return new Response('yol yok', { status: 400 });
  const u = new URL(request.url), hedef = KAYNAK + yol + u.search;
  const aralik = request.headers.get('range');
  const cache = caches.default, anahtar = new Request(hedef, { method: 'GET' });
  if (!aralik) { const hit = await cache.match(anahtar); if (hit) return hit; }
  const h = new Headers(); if (aralik) h.set('range', aralik);
  const r = await fetch(hedef, { headers: h, cf: { cacheEverything: true, cacheTtl: /\.json$/i.test(yol) ? 60 : 86400 } });
  const out = new Response(request.method === 'HEAD' ? null : r.body, r);
  out.headers.set('access-control-allow-origin', '*');
  out.headers.set('access-control-expose-headers', 'content-length, content-range, last-modified, etag');
  if (r.status === 200 && !aralik && request.method === 'GET') { out.headers.set('cache-control', /\.json$/i.test(yol) ? 'public, max-age=60' : 'public, max-age=86400'); waitUntil(cache.put(anahtar, out.clone())); }
  return out;
}
