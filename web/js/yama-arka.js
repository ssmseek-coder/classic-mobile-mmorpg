// oyun.html giriş ekranında arka planda oyun dosyası yaması (launcher-sayfa.js ile aynı önbellek / mantık, ekransız).
// Ana sayfadaki "Oyuna giriş" doğrudan oyun.html'e gelir; dosyalar burada giriş ekranının altında küçük bir çubukla güncellenir.
import { SUPABASE_URL, SUPABASE_KEY, DEPO_URL } from './config.js';

const CACHE = 'ko-dosyalar-v3';
const DEPO = DEPO_URL + '/storage/v1/object/public/zones/';
const SURUM_KEY = 'ko-yama-surum';
const AYAR_KEY = 'ko-launcher-ayar';
let ayar = { modeller: true, muzik: true }; try { Object.assign(ayar, JSON.parse(localStorage.getItem(AYAR_KEY) || '{}')); } catch {}
const MB = (b) => (b / 1048576).toLocaleString('tr-TR', { minimumFractionDigits: 0, maximumFractionDigits: 0 }) + ' MB';

function rozet() {
  const el = document.createElement('div');
  el.id = 'yama-rozet';
  el.style.cssText = 'position:fixed;left:50%;bottom:calc(14px + env(safe-area-inset-bottom));transform:translateX(-50%);z-index:99999;min-width:230px;max-width:86vw;padding:8px 12px;background:rgba(8,10,16,.82);border:1px solid rgba(200,150,58,.55);border-radius:4px;color:#e8d8b0;font:12px/1.3 system-ui,sans-serif;text-align:center;pointer-events:none;display:none';
  el.innerHTML = '<div class="y-yazi">Oyun dosyaları kontrol ediliyor…</div><div style="height:4px;margin-top:6px;background:rgba(255,255,255,.12);border-radius:2px;overflow:hidden"><i class="y-cubuk" style="display:block;height:100%;width:0;background:linear-gradient(90deg,#7a5820,#f0c860)"></i></div>';
  document.body.append(el);
  return { goster: () => { el.style.display = 'block'; }, gizle: () => { el.style.display = 'none'; }, yaz: (t, o) => { el.querySelector('.y-yazi').textContent = t; if (o != null) el.querySelector('.y-cubuk').style.width = Math.round(o * 100) + '%'; } };
}

export async function yamaBaslat(sb) {
  if (!('caches' in window) || !('serviceWorker' in navigator)) return;
  try {
    await navigator.serviceWorker.register('sw.js').catch(() => {});
    const [man, depo] = await Promise.all([
      fetch('ko-manifest.json', { cache: 'no-store' }).then((r) => r.json()),
      sb ? Promise.resolve(sb.rpc('launcher_dosyalar')).then(({ data, error }) => { if (error) throw error; return Array.isArray(data) ? data : []; }) : [],
    ]);
    // hızlı çıkış: manifest ve depo imzası geçen sefer tamamlananla aynıysa hiçbir şey yapma
    const imza = `${man.v || ''}|${ayar.modeller ? 1 : 0}${ayar.muzik ? 1 : 0}|${depo.length}|${depo.reduce((a, d) => a + Number(d[1] || 0) + (Number(d[2]) || 0) % 1000003, 0)}`;
    try { if (localStorage.getItem(SURUM_KEY) === imza) return; } catch {}
    const kok = new URL('./', location.href).href, origin = location.origin;
    const liste = Object.entries(man.files).map(([p, [s, h]]) => ({ url: new URL(p, kok).href, anahtar: origin + new URL(p, kok).pathname, s, h }));
    const depoSurum = new Map();
    for (const [p, s, u] of depo) {
      const url = DEPO + p; depoSurum.set(url, String(u));
      if (/\.json$/i.test(p)) continue;
      const ust = p.split('/')[0];
      if ((ust === 'npc' || ust === 'esya') && ayar.modeller) liste.push({ url, anahtar: url, s, h: String(u), depo: true });
      else if (ust === 'muzik' && ayar.muzik) liste.push({ url, anahtar: url, s, h: String(u), depo: true });
    }
    const toplam = liste.reduce((a, f) => a + f.s, 0);
    const c = await caches.open(CACHE);
    const kayitli = new Map(); const keys = await c.keys();
    for (let i = 0; i < keys.length; i += 64) await Promise.all(keys.slice(i, i + 64).map(async (k) => { const r = await c.match(k); kayitli.set(k.url, { h: r?.headers.get('x-ko-h') || '' }); }));
    const siteSet = new Set(liste.filter((f) => !f.depo).map((f) => f.anahtar));
    const sil = [];
    for (const [url, k] of kayitli) {
      if (url.startsWith(DEPO)) { const u = depoSurum.get(url); if (!u || (k.h && k.h !== u && Math.abs(Number(k.h) - Number(u)) > 2)) sil.push(url); }
      else if (url.startsWith(origin) && !siteSet.has(url)) sil.push(url);
    }
    await Promise.all(sil.map((u) => c.delete(u)));
    const silSet = new Set(sil);
    const ayni = (f) => { const k = kayitli.get(f.anahtar); if (!k || silSet.has(f.anahtar)) return false; return f.depo ? !k.h || k.h === f.h || Math.abs(Number(k.h) - Number(f.h)) <= 2 : k.h === f.h; };
    const gerek = liste.filter((f) => !ayni(f));
    if (!gerek.length) { try { localStorage.setItem(SURUM_KEY, imza); } catch {} return; }
    const gerekBoyut = gerek.reduce((a, f) => a + f.s, 0), r = rozet(); r.goster();
    let inen = 0, hata = 0, sira = 0;
    const tik = setInterval(() => r.yaz(`Oyun dosyaları güncelleniyor · ${MB(Math.min(inen, gerekBoyut))} / ${MB(gerekBoyut)}`, inen / Math.max(1, gerekBoyut)), 300);
    const isci = async () => {
      while (sira < gerek.length) {
        const f = gerek[sira++]; let alinan = 0;
        try {
          const resp = await fetch(f.url, { cache: 'no-store', mode: 'cors', credentials: 'omit' });
          if (!resp.ok) throw new Error(resp.status);
          const okuyucu = resp.body.getReader(), parcalar = [];
          for (;;) { const { done, value } = await okuyucu.read(); if (done) break; parcalar.push(value); alinan += value.length; inen += value.length; }
          const h = new Headers(resp.headers); h.set('x-ko-h', f.h); h.set('content-length', String(alinan));
          await c.put(f.anahtar, new Response(new Blob(parcalar, { type: resp.headers.get('content-type') || 'application/octet-stream' }), { status: 200, headers: h }));
          if (alinan !== f.s) inen += f.s - alinan;
        } catch (e) { hata++; inen += Math.max(0, f.s - alinan); }
      }
    };
    await Promise.all(Array.from({ length: 6 }, isci));
    clearInterval(tik);
    r.yaz('Oyun dosyaları hazır', 1);
    if (!hata) { try { localStorage.setItem(SURUM_KEY, imza); } catch {} }
    setTimeout(r.gizle, 1500);
  } catch (e) { console.warn('yama', e); }
}
