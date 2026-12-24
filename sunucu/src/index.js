// ASGARD oyun sunucusu — aşama 2a: konum aktarımı (çift gönderim modu).
// İstemci konum paketini hem Supabase Realtime'a hem buraya gönderir; bu sunucu paketi doğrular (hız tavanı) ve yalnız
// yakındaki oyunculara (alan filtresi) aynen iletir. Savaş/mob aşama 3'te. Canlı oyun bu sunucuya BAĞIMLI DEĞİLDİR.
import http from 'node:http';
import { monitorEventLoopDelay } from 'node:perf_hooks';
import { WebSocketServer } from 'ws';
import { Izgara } from './alan.js';
import { MobOnbellek } from './moblar.js';
import { MobMotoru } from './mob-motoru.js';
import { mobSnapshotYayin } from './mob-yayin.js';
import { mobGolgeIzinListesi, mobGolgeIzinli } from './mob-izin.js';
import { sicakTut } from './db.js';
import { mobVur, yetenekKullan, mobSaldir, savasHazir } from './savas.js';
import { BotMotoru, kapaliAyarla } from './botlar.js';
import { odemeIstek } from './odeme.js';
import { iletisimIstek } from './iletisim.js';

const PORT = Number(process.env.PORT || 8080);
const SUPABASE_URL = (process.env.SUPABASE_URL || '').replace(/\/$/, '');
const SUPABASE_ANON = process.env.SUPABASE_ANON_KEY || '';
const IZINLI_KOKEN = (process.env.IZINLI_KOKEN || 'https://euroko.pro,https://www.euroko.pro').split(',');
const MAX_HIZ = 5.25 * 3.2 + 3;       // birim/sn: GM hızı (%300) + pay

const RONARK_LAND_CLOSED = [
  [[2,2046],[998,2046],[998,1234],[864,1192],[754,1184],[683,1108],[579,1137],[463,1140],[369,1194],[180,1293],[2,1293]],
  [[998,728],[1132,768],[1240,810],[1375,888],[1457,892],[1522,857],[1606,891],[1732,833],[2046,772],[2046,0],[998,0]],
];
function ronarkLandKapali(x, z) {
  for (const poly of RONARK_LAND_CLOSED) {
    let inside = false;
    for (let i = 0, j = poly.length - 1; i < poly.length; j = i++) {
      const a = poly[i], b = poly[j];
      if ((a[1] > z) !== (b[1] > z) && x < (b[0] - a[0]) * (z - a[1]) / (b[1] - a[1]) + a[0]) inside = !inside;
    }
    if (inside) return true;
  }
  return false;
}
const IZIN_MESAFE = 60;               // sunucuya bildirilen konumdan bu kadar sapma varsa kabul edilmez
const baslangic = Date.now();
const YUK_TESTI = process.env.YUK_TESTI === '1';   // yalnız yük testi örneğinde (127.0.0.1, ayrı port) — canlı serviste KAPALI
const HOST = process.env.HOST || '0.0.0.0';
const gecikme = monitorEventLoopDelay({ resolution: 10 }); gecikme.enable();
let cpuSon = process.cpuUsage(), cpuT = Date.now(), cpuYuzde = 0;
setInterval(() => { const c = process.cpuUsage(cpuSon), t = Date.now() - cpuT; cpuYuzde = Math.round(((c.user + c.system) / 1000) / t * 100); cpuSon = process.cpuUsage(); cpuT = Date.now(); gecikme.reset(); }, 5000).unref();

const moblar = new MobOnbellek({ url: SUPABASE_URL, anon: SUPABASE_ANON });
const mobMotoru = new MobMotoru();
// (k201) mob motoru artık varsayılan AÇIK ve herkes için: moblar sunucuda yürür, saldırır, 5 Hz yayınlanır. Kapatmak için ortam: MOB_MOTORU_GOLGE=0
const MOB_MOTORU_GOLGE = process.env.MOB_MOTORU_GOLGE !== '0';
const MOB_MOTORU_YAYIN = MOB_MOTORU_GOLGE && process.env.MOB_MOTORU_YAYIN !== '0';
const MOB_MOTORU_HERKES = process.env.MOB_MOTORU_HERKES !== '0';   // 0 → yalnız MOB_GOLGE_KARAKTERLERI listesi
const SIR_ANAHTAR = process.env.SUPABASE_SECRET || '';
// Canlı VDS'de gölge simülasyonuna yalnız açıkça izin verilen karakterler katılabilir.
// Boş liste güvenli varsayılandır: hiçbir istemci gölge motorunu tetikleyemez.
const MOB_GOLGE_KARAKTERLERI = mobGolgeIzinListesi(process.env.MOB_GOLGE_KARAKTERLERI);
const haritalar = new Map();           // anahtar (zone|kanal) → { izgara, oyuncular: Map(id → o) }
const son = [];                       // son şüpheli sıçramalar (inceleme için)
let svMobYok = 0;   // (k262/k266) sv_mob_strike yoksa 2 dk'da bir yeniden denenir
const ist = { ping: 0, baglanti: 0, giris: 0, yetkisiz: 0, pos: 0, iletilen: 0, reddedilen: 0, toplu: 0, mob_yayin: 0, mob_paket: 0, mob_kayit: 0, mob_atlanan: 0, vur: 0, vur_hata: 0, vur_ms_toplam: 0, vur_ms_adet: 0, vur_ms_max: 0, yet: 0, yet_hata: 0, yet_ms_toplam: 0, mob_vur: 0, mob_vur_hata: 0, mob_vur_ms_toplam: 0, mob_vur_ms_adet: 0, mob_vur_ms_max: 0 };

function harita(a) {
  let h = haritalar.get(a);
  if (!h) haritalar.set(a, (h = { izgara: new Izgara(), oyuncular: new Map(), bekle: new Map(), hayalet: new Map() }));   // hayalet (k216): bağlantısı kopan oyuncu bir süre haritada kalır
  return h;
}

// Kimlik + sahiplik: istemcinin Supabase jetonuyla karakter satırı okunur (RLS yalnız kendi karakterini verir).
async function dogrula(jeton, char, m = {}) {
  if (YUK_TESTI && jeton === 'yuk') return { id: String(char), zone: String(m.zone || 'yuk'), x: Number(m.x) || 0, z: Number(m.z) || 0, nation: 0 };
  if (!SUPABASE_URL || !jeton || !/^\d+$/.test(String(char))) return null;
  try {
    const r = await fetch(`${SUPABASE_URL}/rest/v1/characters?id=eq.${char}&select=id,zone,x,z,nation,name&limit=1`, {
      headers: { apikey: SUPABASE_ANON, Authorization: 'Bearer ' + jeton, 'Accept-Profile': 'ko98' },
    });
    if (!r.ok) return null;
    const a = await r.json(); return a?.[0] || null;
  } catch { return null; }
}

if (savasHazir() && !YUK_TESTI) sicakTut(SUPABASE_URL, process.env.SUPABASE_SECRET);
kapaliAyarla(ronarkLandKapali);
const botMotoru = YUK_TESTI ? null : new BotMotoru({ url: SUPABASE_URL, harita, ist });
if (botMotoru) botMotoru.onMobOldu = (zone, id) => moblar.botOldurdu(zone, id);
if (botMotoru) botMotoru.mobKonum = (zone, id) => { const s = moblar.bolgeler.get(zone)?.mob.get(Number(id))?.sim; return s && Number.isFinite(s.x) ? { x: s.x, z: s.z } : null; };   // (k202)   // (k201) mob motoru bot öldürmelerini hemen görür

const sunucu = http.createServer((q, s) => {
  if (q.url === '/saglik') {
    const oyuncu = [...haritalar.values()].reduce((a, h) => a + h.oyuncular.size, 0);
    s.writeHead(200, { 'content-type': 'application/json' });
    return s.end(JSON.stringify({ ok: true, calisma_sn: Math.round((Date.now() - baslangic) / 1000), oyuncu, harita: haritalar.size, ...ist, yet_ms_ort: ist.yet ? Math.round(ist.yet_ms_toplam / ist.yet) : null, vur_ms_ort: ist.vur_ms_adet ? Math.round(ist.vur_ms_toplam / ist.vur_ms_adet) : null, moblar: moblar.ozet(), mob_motoru: mobMotoru.ozet(), mob_yayin: { acik: MOB_MOTORU_YAYIN, izinListesiHazir: MOB_GOLGE_KARAKTERLERI.size > 0, paket: ist.mob_paket, mob: ist.mob_kayit, atlanan: ist.mob_atlanan }, mob_vurus: { adet: ist.mob_vur, hata: ist.mob_vur_hata, ort_ms: ist.mob_vur_ms_adet ? Math.round(ist.mob_vur_ms_toplam / ist.mob_vur_ms_adet) : null, max_ms: ist.mob_vur_ms_max }, gizli_anahtar: !!process.env.SUPABASE_SECRET, son_supheli: son,
      botlar: botMotoru?.durum?.(), olcum: { cpu_yuzde: cpuYuzde, dongu_gecikme_ort_ms: +(gecikme.mean / 1e6).toFixed(2), dongu_gecikme_p99_ms: +(gecikme.percentile(99) / 1e6).toFixed(2), dongu_gecikme_max_ms: +(gecikme.max / 1e6).toFixed(2), bellek_mb: Math.round(process.memoryUsage().rss / 1048576) } }));
  }
  if (q.url === '/odeme/baslat' || q.url === '/odeme/donus' || q.url === '/odeme/paytr') {   // (k185) Knight Cash satın alma (iyzico)
    return void odemeIstek(q, s, { url: SUPABASE_URL, anon: SUPABASE_ANON, izinli: IZINLI_KOKEN }).then((r) => { if (r === false && !s.headersSent) { s.writeHead(404); s.end(); } });
  }
  if (q.url === '/iletisim') return void iletisimIstek(q, s, IZINLI_KOKEN).catch(() => { if (!s.headersSent) { s.writeHead(500); s.end(); } });   // (k212) site iletişim formu → e-posta
  if (q.url === '/sayi') {   // (k181) site paneli: sunucu botlarının ulusa göre sayısı (oyundakiler sayısına eklenir)
    const say = { 1: 0, 2: 0 }; for (const b of botMotoru?.botlar || []) if (b.hazir) say[b.ulus] = (say[b.ulus] || 0) + 1;
    const koken = q.headers.origin && IZINLI_KOKEN.includes(q.headers.origin) ? q.headers.origin : IZINLI_KOKEN[0];
    s.writeHead(200, { 'content-type': 'application/json', 'access-control-allow-origin': koken, 'cache-control': 'max-age=20' });
    return s.end(JSON.stringify({ karus: say[1], elmo: say[2] }));
  }
  s.writeHead(404); s.end();
});

const wss = new WebSocketServer({
  server: sunucu, path: '/oyun', maxPayload: 2048,
  verifyClient: ({ origin }) => !origin || IZINLI_KOKEN.includes(origin),
});

wss.on('connection', (ws) => {
  ist.baglanti++;
  let o = null;
  const sure = setTimeout(() => { if (!o) ws.close(4001, 'kimlik'); }, 6000);
  ws.on('message', async (ham) => {
    let m; try { m = JSON.parse(ham); } catch { return; }
    if (m && m.t === 'ping') { ist.ping++; try { ws.send(JSON.stringify({ t: 'pong', n: m.n })); } catch {} return; }   // (18.12) RTT ölçümü: istemci ?perf=1 iken 2 sn'de bir; hiçbir oyun durumuna dokunmaz
    if (!o) {                                          // ilk mesaj: { t:'giris', jeton, char, kanal }
      if (m.t !== 'giris' || o === false) return;
      o = false;                                       // doğrulama sürerken ikinci giriş denemesini engelle
      const k = await dogrula(m.jeton, m.char, m);
      if (ws.readyState !== 1) return; // Kimlik sorgusu sürerken bağlantı kapandıysa oyuncuyu haritaya ekleme.
      if (!k) { ist.yetkisiz++; ws.close(4003, 'yetkisiz'); return; }
      const anahtar = `${k.zone}|${Math.max(1, Number(m.kanal) || 1)}`;
      const mobGolge = MOB_MOTORU_GOLGE && m.mobws === 1 && (MOB_MOTORU_HERKES || mobGolgeIzinli(k.id, MOB_GOLGE_KARAKTERLERI));
      o = { id: String(k.id), zone: String(k.zone || ''), anahtar, x: Number(k.x) || 0, z: Number(k.z) || 0, nation: Number(k.nation) || 0, ad: String(k.name || '').slice(0, 24), t: Date.now(), mobGolge, mobws: mobGolge && MOB_MOTORU_YAYIN, mobJeton: mobGolge ? m.jeton : null, ws };
      clearTimeout(sure); ist.giris++;
      for (const hh of haritalar.values()) { const g = hh.hayalet.get(o.id); if (g) { hh.hayalet.delete(o.id); if (hh !== harita(anahtar)) hh.izgara.sil(o.id); } }   // (k216) geri döndü: hayaleti kalkar
      { const eski = harita(anahtar).oyuncular.get(o.id); if (eski && eski !== o) { eski.yerini = true; try { eski.ws.close(4000, 'yeni oturum'); } catch {} } }
      const h = harita(anahtar); h.oyuncular.set(o.id, o); h.izgara.koy(o.id, o.x, o.z);
      if (mobGolge && !YUK_TESTI && moblar.eskiMi(k.zone)) moblar.yukle(k.zone, m.jeton);
      ws.send(JSON.stringify({ t: 'hazir' }));
      if (botMotoru) { const l = botMotoru.meta(anahtar); if (l.length) try { ws.send(JSON.stringify({ t: 'bm', l })); } catch {} }   // (k179) bölgedeki botların bilgisi
      { const l = []; for (const d of h.oyuncular.values()) if (d !== o && d.meta) l.push({ id: d.id, m: d.meta }); if (l.length) try { ws.send(JSON.stringify({ t: 'ml', l })); } catch {} }   // (k213) haritadaki gerçek oyuncuların bilgisi
      return;
    }
    // (k213) oyuncu bilgisi (ad, ulus, donanım…) oyun sunucusu üzerinden de yayılır: Supabase Realtime kanalı bozuk olan oyuncu da görünür
    if (o && m.t === 'm' && m.m && typeof m.m === 'object') {
      const js = JSON.stringify(m.m); if (js.length > 6000) return; const simdi = Date.now(); if (simdi - (o.metaT || 0) < 250) return; o.metaT = simdi;
      o.meta = m.m; const p = `{"t":"m","id":${JSON.stringify(o.id)},"m":${js}}`;
      for (const d of harita(o.anahtar).oyuncular.values()) if (d !== o && d.ws?.readyState === 1) try { d.ws.send(p); } catch {}
      return;
    }
    if (o && m.t === 'kim') { const d = harita(o.anahtar).oyuncular.get(String(m.h)); if (d?.meta) try { ws.send(JSON.stringify({ t: 'm', id: d.id, m: d.meta })); } catch {} return; }
    if (o && m.t === 'cikis') { o.cikis = true; return; }   // (k216) oyuncu kendi isteğiyle çıkıyor: hayalet bırakılmaz
    if (o && m.t === 'bp') {                           // (k193) { t:'bp', b } → bota parti daveti: bot otomatik kabul eder
      const b = String(m.b || '').slice(0, 64), r = botMotoru ? botMotoru.partiKatil(o, b) : { ok: false, reason: 'Bots are not available.' };
      try { ws.send(JSON.stringify({ t: 'bpk', b, ...r })); } catch {}
      return;
    }
    if (o && m.t === 'bk') { botMotoru?.botVuruldu?.(String(m.b || ''), o); return; }   // (k286) oyuncu bota vurdu (öldürme duyurusu için)
    if (o && m.t === 'bpc') { botMotoru?.partiBirak(o, m.b ? String(m.b) : null); return; }   // botu partiden çıkar (b yoksa hepsi)
    if (o && m.t === 'bh') { o.hm = Number.isFinite(Number(m.mob)) && m.mob !== null ? Number(m.mob) : null; o.hmT = Date.now(); return; }   // oyuncunun hedef mobu
    // (k201) istemci vuruşu doğrudan veritabanına yaptığında motora bildirir: mh → mob saldırana döner, mk → mob öldü (doğuş yeri tazelenir)
    // (k208) sohbet oyun sunucusu üzerinden: { t:'c', text, b } → aynı harita / kanaldaki herkese (bölge ızgarası ve bağırma menzili istemcide süzülür)
    if (o && m.t === 'c') {
      const text = String(m.text || '').trim().slice(0, 200), simdi = Date.now(); if (!text || simdi - (o.sohbetT || 0) < 700) return; o.sohbetT = simdi;
      const p = JSON.stringify({ t: 'c', id: o.id, name: o.ad, nation: o.nation, text, x: +o.x.toFixed(1), z: +o.z.toFixed(1), ...(m.b ? { b: 1 } : {}) });
      for (const d of harita(o.anahtar).oyuncular.values()) if (d !== o && d.ws?.readyState === 1) try { d.ws.send(p); } catch {}
      return;
    }
    // (k211) özel mesaj anında teslim: gönderen pm_gonder ile kaydettikten sonra { t:'pm', to, metin, id, at } → alıcının tüm bağlantılarına (realtime yedek)
    if (o && m.t === 'pm') {
      const to = String(Number(m.to) || ''), metin = String(m.metin || '').slice(0, 200), simdi = Date.now(); if (!to || !metin || simdi - (o.pmT || 0) < 300) return; o.pmT = simdi;
      const p = JSON.stringify({ t: 'pm', id: Number(m.id) || null, from_char: Number(o.id), from_name: o.ad, to_char: Number(to), metin, created_at: m.at || new Date().toISOString() });
      for (const h of haritalar.values()) { const d = h.oyuncular.get(to) || h.oyuncular.get(Number(to)); if (d?.ws?.readyState === 1) try { d.ws.send(p); } catch {} }
      return;
    }
    if (o && m.t === 'mh') { const mob = Number(m.mob); if (Number.isInteger(mob) && mob > 0) mobMotoru.hedefle(o.zone, moblar.bolgeler.get(o.zone)?.mob, mob, o.id, Date.now()); return; }
    if (o && m.t === 'mk') {
      const mob = Number(m.mob); if (!(Number.isInteger(mob) && mob > 0)) return;
      moblar.sonucUygula(o.zone, mob, { killed: true, respawn_at: new Date(Date.now() + 8000).toISOString() });
      setTimeout(() => moblar.mobGuncelle(o.zone, mob, o.mobJeton || SIR_ANAHTAR).catch(() => {}), 400);
      return;
    }
    if (o && m.t === 'vur') {                          // { t:'vur', n, mob, mx, mz } → sv_mob_attack (yalnız bayraklı istemci gönderir)
      ist.vur++;
      if (!savasHazir()) { ws.send(JSON.stringify({ t: 'vur', n: m.n, hata: 'savas kapali' })); return; }
      const t0 = Date.now(), r = await mobVur(SUPABASE_URL, o, m); const ms = Date.now() - t0;
      if (r && r.reason !== 'bekle') { ist.vur_ms_toplam += ms; ist.vur_ms_adet++; ist.vur_ms_max = Math.max(ist.vur_ms_max, ms); }
      if (r?.hata) ist.vur_hata++;
      if (r && !r.hata && r.ok) {
        moblar.sonucUygula(o.zone, m.mob, r);
        mobMotoru.hedefle(o.zone, moblar.bolgeler.get(o.zone)?.mob, m.mob, o.id, Date.now());
        if (r.killed && o.mobJeton) moblar.mobGuncelle(o.zone, m.mob, o.mobJeton).catch(() => {});
      }
      try { ws.send(JSON.stringify({ t: 'vur', n: m.n, ...(r?.hata ? { hata: r.hata } : { r }) })); } catch {}
      return;
    }
    if (o && m.t === 'yet') {                          // { t:'yet', n, skill, mob, mx, mz } → sv_skill_use
      ist.yet++;
      if (!savasHazir()) { ws.send(JSON.stringify({ t: 'yet', n: m.n, hata: 'savas kapali' })); return; }
      const t0 = Date.now(), r = await yetenekKullan(SUPABASE_URL, o, m); ist.yet_ms_toplam += Date.now() - t0;
      if (r?.hata) ist.yet_hata++;
      if (r && !r.hata && r.ok && Array.isArray(r.sonuc)) {
        for (const v of r.sonuc) if (v?.mob != null && v.ok !== false) {
          moblar.sonucUygula(o.zone, v.mob, v);
          mobMotoru.hedefle(o.zone, moblar.bolgeler.get(o.zone)?.mob, v.mob, o.id, Date.now());
          if (v.killed && o.mobJeton) moblar.mobGuncelle(o.zone, v.mob, o.mobJeton).catch(() => {});
        }
      }
      try { ws.send(JSON.stringify({ t: 'yet', n: m.n, ...(r?.hata ? { hata: r.hata } : { r }) })); } catch {}
      return;
    }
    if (!o || m.t !== 'pos' || !m.p) return;           // { t:'pos', p:{ id, s, x, y, z, yaw, vx, vz, c, r, mv } }
    const p = m.p, x = Number(p.x), z = Number(p.z);
    if (!Number.isFinite(x) || !Number.isFinite(z) || String(p.id) !== o.id) return;
    ist.pos++;
    if (o.zone === 'freezone_b' && ronarkLandKapali(x, z)) {
      ist.reddedilen++; o.t = Date.now();
      son.push({ char: o.id, mesafe: null, sn: null, hiz: null, neden: 'Ronark Land kapalı bölge' });
      if (son.length > 12) son.shift();
      return; // kapalı poligondan gelen konum hiçbir oyuncuya yayınlanmaz
    }
    const dt = Math.max(0.05, (Date.now() - o.t) / 1000), d = Math.hypot(x - o.x, z - o.z);
    // aşama 2a: yalnız KAYIT (engelleme yok) — ışınlanma gibi meşru sıçramalar paketin iletilmesini bozmasın
    if (d > IZIN_MESAFE && d / dt > MAX_HIZ) { ist.reddedilen++; son.push({ char: o.id, mesafe: +d.toFixed(1), sn: +dt.toFixed(2), hiz: +(d / dt).toFixed(1) }); if (son.length > 12) son.shift(); }
    o.x = x; o.z = z; o.t = Date.now(); o.olu = !!p.o;   // (k276) ölü oyuncuya bot saldırmaz
    const h = harita(o.anahtar); h.izgara.koy(o.id, x, z);
    h.bekle.set(o.id, JSON.stringify(p));              // aynı tick içinde son paket kazanır; yayın tick'te toplu yapılır
  });
  ws.on('close', () => {
    clearTimeout(sure);
    if (o && typeof o === 'object') {
      o.kapali = true; o.mobJeton = null; const h = harita(o.anahtar);
      if (o.yerini || h.oyuncular.get(o.id) !== o) return;   // aynı karakter yeni bağlantıyla zaten girdi
      h.oyuncular.delete(o.id);
      // (k216) telefon arka plana alındı / ekran kilitlendi / ağ koptu: karakter HAYALET_SURE boyunca haritada kalır (diğerleri görmeye devam eder)
      if (o.cikis && o.zone.startsWith('freezone')) h.hayalet.set(o.id, { o, bitis: Date.now() + 10000 });   // PvP: çıkış yapan 10 sn sahada kalır (kaçamaz)
      else if (o.cikis) { botMotoru?.partiBirak(o); h.izgara.sil(o.id); const p = `{"t":"ayr","id":${JSON.stringify(o.id)}}`; for (const d of h.oyuncular.values()) if (d.ws?.readyState === 1) try { d.ws.send(p); } catch {} }
      else h.hayalet.set(o.id, { o, bitis: Date.now() + HAYALET_SURE });
    }
  });
  ws.on('error', () => {});
});

// (k216) canlılık yayını: saniyede bir her oyuncuya yakınındaki bağlı + hayalet oyuncuların kimlikleri ({t:'cv'}). İstemci bu listedekileri
// konum paketi gelmese de haritada tutar (duran, arka plandaki, kilit ekranındaki oyuncu kaybolmaz).
const HAYALET_SURE = Number(process.env.HAYALET_SURE_MS) || 10 * 60 * 1000;
setInterval(() => {
  const simdi = Date.now();
  for (const h of haritalar.values()) {
    for (const [id, g] of h.hayalet) if (g.bitis < simdi) { h.hayalet.delete(id); if (!h.oyuncular.has(id)) h.izgara.sil(id); botMotoru?.partiBirak(g.o); }
    if (!h.oyuncular.size) continue;
    for (const d of h.oyuncular.values()) {
      if (d.ws?.readyState !== 1 || d.ws.bufferedAmount > 262144) continue;
      const l = h.izgara.yakin(d.x, d.z).filter((id) => id !== d.id && (h.oyuncular.has(id) || h.hayalet.has(id)));
      if (l.length) try { d.ws.send(JSON.stringify({ t: 'cv', l })); } catch {}
    }
  }
}, 1000);

// (k234) anıt / Chaos Stone yeniden doğuşu ve süresi dolan Chaos bosslarının temizliği (dakikada bir; başka bir zamanlayıcı yoksa)
if (SUPABASE_URL && SIR_ANAHTAR && !YUK_TESTI) setInterval(() => {
  for (const fn of ['anit_dogur', 'chaos_temizle']) fetch(`${SUPABASE_URL}/rest/v1/rpc/${fn}`, { method: 'POST', headers: { apikey: SIR_ANAHTAR, 'Content-Type': 'application/json', 'Content-Profile': 'ko98' }, body: '{}' }).catch(() => {});
}, 60000);

// canlı olmayan bağlantıları temizle
setInterval(() => { for (const c of wss.clients) { if (c.canli === false) { c.terminate(); continue; } c.canli = false; try { c.ping(); } catch {} } }, 30000);
wss.on('connection', (ws) => { ws.canli = true; ws.on('pong', () => { ws.canli = true; }); });

// Toplu yayın (20 Hz tick): her alıcıya tek mesajda yakınındaki herkesin son konumu. Mesaj sayısı oyuncu×komşu yerine oyuncu×10/sn.
setInterval(() => {
  for (const h of haritalar.values()) {
    if (!h.bekle.size) continue;
    const hucre = new Map();                            // hücre anahtarı → { s: 'p1,p2', n }
    for (const [id, str] of h.bekle) {
      const k = h.izgara.yer.get(id); if (!k) continue;
      const c = hucre.get(k); if (c) { c.s += ',' + str; c.n++; } else hucre.set(k, { s: str, n: 1 });
    }
    h.bekle.clear();
    for (const [id, d] of h.oyuncular) {
      if (d.ws.readyState !== 1 || d.ws.bufferedAmount > 262144) continue;
      const k = h.izgara.yer.get(id); if (!k) continue;
      let parca = '', n = 0;
      for (const kk of h.izgara.komsu(k)) { const c = hucre.get(kk); if (c) { parca += (n ? ',' : '') + c.s; n += c.n; } }
      if (n) { d.ws.send('{"t":"pb","l":[' + parca + ']}'); ist.toplu++; ist.iletilen += n; }
    }
  }
}, 50);

// VDS mob motoru — GÖLGE MODU. Mevcut istemci AI'sine, Realtime'a ve DB'ye dokunmaz.
// Yalnız MOB_GOLGE_KARAKTERLERI listesindeki ve mobws=1 ile bağlanan oturumların bölgelerini simüle eder.
// Sağlık raporundaki mob_motoru alanı ile takip edilir; yayın/DB yazımı sonraki aşamadır.
const mobYayinSira = new Map();
const mobVuruslari = new Set();
setInterval(() => {
  if (!MOB_MOTORU_GOLGE) return;
  const now = Date.now();
  for (const [zone, cached] of moblar.bolgeler) {
    const players = [];
    let refreshToken = null;
    for (const h of haritalar.values()) {
      for (const p of h.oyuncular.values()) {
        if (p.zone === zone && p.mobGolge && now - p.t < 10000) {
          players.push(p);
          if (!refreshToken && p.mobJeton) refreshToken = p.mobJeton;
        }
      }
    }
    if (!players.length) continue;
    // Aktif oyuncunun oturum jetonuyla önbelleği taze tut; başarısız istekler moblar.js içinde 5 sn kısıtlanır.
    if (moblar.eskiMi(zone, 5000)) moblar.yukle(zone, SIR_ANAHTAR || refreshToken);   // (k201) 5 sn'de bir tazelenir (başka oyuncu / bot öldürmeleri, doğuşlar)
    const adim = mobMotoru.adim(zone, cached.mob, players, now);
    if (savasHazir() && !YUK_TESTI && Date.now() > svMobYok) for (const atak of adim.ataklar || []) {   // (k262) sv_mob_strike veritabanında yoksa denenmez (mob vuruşları istemcide: mob_strike)
      const hedef = players.find((p) => String(p.id) === String(atak.char));
      const kilit = `${zone}:${atak.mob}:${atak.char}`;
      if (!hedef || hedef.ws?.readyState !== 1 || mobVuruslari.has(kilit)) continue;
      mobVuruslari.add(kilit);
      const t0 = Date.now();
      mobSaldir(SUPABASE_URL, hedef, atak).then((r) => {
        const ms = Date.now() - t0;
        if (!r?.hata && r?.reason !== 'bekle') {
          ist.mob_vur_ms_toplam += ms; ist.mob_vur_ms_adet++;
          ist.mob_vur_ms_max = Math.max(ist.mob_vur_ms_max, ms);
        }
        if (r?.hata) { ist.mob_vur_hata++; ist.mob_vur_son_hata = String(r.hata).slice(0, 200); if (/Could not find the function|PGRST202/i.test(r.hata)) { svMobYok = Date.now() + 120000; ist.sv_mob_kapali = true; } }   // (k262)
        if (r?.ok) {
          ist.mob_vur++;
          moblar.sonucUygula(zone, atak.mob, r);
          try { if (hedef.ws.readyState === 1) hedef.ws.send(JSON.stringify({ t: 'ms', mob: atak.mob, r })); } catch {}
        } else if (r?.reason === 'olu' || r?.reason === 'koruma' || r?.reason === 'gm') {
          mobMotoru.hedefiBirak(zone, cached.mob, atak.mob, hedef.id);
        }
      }).catch((e) => { ist.mob_vur_hata++; ist.mob_vur_son_hata = 'catch: ' + String(e?.message || e).slice(0, 160); }).finally(() => mobVuruslari.delete(kilit));
    }
    if (!MOB_MOTORU_YAYIN) continue;

    if ((cached.tik = (cached.tik || 0) + 1) % 2) continue;   // (k201) yayın 5 Hz (motor 10 Hz): mobil veri yarıya
    const seq = (mobYayinSira.get(zone) || 0) + 1;
    mobYayinSira.set(zone, seq);
    const yayin = mobSnapshotYayin({ mobMap: cached.mob, players, zone, seq, now, epoch: baslangic });
    ist.mob_paket += yayin.paket;
    ist.mob_yayin += yayin.paket;
    ist.mob_kayit += yayin.mobKaydi;
    ist.mob_atlanan += yayin.atlanan;
  }
}, 100);

sunucu.listen(PORT, HOST, () => console.log('oyun sunucusu dinliyor', PORT));
// (k214) kapanış: açık WS / keep-alive bağlantıları beklenmez (systemd 90 sn bekleyip öldürüyordu → yeniden başlatma sırasında site formu ve oyun bağlantısı düşüyordu)
process.on('SIGTERM', () => { for (const c of wss.clients) try { c.terminate(); } catch {} wss.close(); sunucu.close(() => process.exit(0)); sunucu.closeAllConnections?.(); setTimeout(() => process.exit(0), 2000).unref(); });
