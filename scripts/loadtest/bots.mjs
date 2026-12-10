// ASGARD yük testi: N sahte oyuncu.
//   MODE=moradon (varsayılan): kayıt → karakter → Moradon'da mob kesme + konum yayını.
//   MODE=rlb: kayıt → karakter (yarısı Karus, yarısı El Morad) → hepsi kaydolunca yönetici tarafı karakterleri RLB'ye taşır
//             (bot bunu karakter satırından görür) → iki ulus birbirine pvp_attack ile saldırır + herkes konum yayınlar.
// Ortam: BOT_COUNT, DURATION_SEC, RUN_ID, SB_URL, SB_KEY, MODE, SIGNUP_GAP_MS
import { createClient } from '@supabase/supabase-js';
import { randomBytes } from 'node:crypto';

const URL_ = process.env.SB_URL, KEY = process.env.SB_KEY;
const MODE = process.env.MODE === 'rlb' ? 'rlb' : 'moradon';
const N = Math.min(50, Number(process.env.BOT_COUNT || 20));
const DUR = Math.min(900, Number(process.env.DURATION_SEC || 300)) * 1000;
const GAP = Math.max(0, Number(process.env.SIGNUP_GAP_MS || (MODE === 'rlb' ? 12000 : 400)));
const RUN = (process.env.RUN_ID || String(Date.now() % 1e6)).replace(/\W/g, '').slice(0, 8);
const ZONE = MODE === 'rlb' ? 'freezone_c' : 'moradon';
const KANAL = `bolge:${ZONE}:k1`;
if (!URL_ || !KEY) { console.error('SB_URL / SB_KEY gerekli'); process.exit(1); }

const sure = { rpc: [], ping: [], lat: [], hata: 0, hataOrnek: {}, tamam: 0, vurus: 0, oldu: 0, bekle: 0, kayit: [], yayin: 0, alinan: 0, pvp: { ok: 0, red: {} }, revive: 0 };
const bekle = (ms) => new Promise((r) => setTimeout(r, ms));
const hataSay = (e) => { sure.hata++; const k = String(e?.message || e).slice(0, 80); sure.hataOrnek[k] = (sure.hataOrnek[k] || 0) + 1; };
const olc = async (dizi, f) => { const t = performance.now(); let r; try { r = await f(); if (r?.error) hataSay(r.error); } catch (e) { hataSay(e); r = { error: e }; } dizi.push(performance.now() - t); return r; };
const pct = (a, p) => { if (!a.length) return 0; const s = [...a].sort((x, y) => x - y); return Math.round(s[Math.min(s.length - 1, Math.floor(s.length * p))]); };

// bot kimliği: moradon modunda hepsi El Morad okçu; rlb'de çift = El Morad savaşçı (ırk 11), tek = Karus savaşçı (ırk 1)
function kimlik(i) {
  if (MODE === 'moradon') return { race: 12, cls: 2, nation: 2, st: [60, 60, 70, 60, 50] };
  return i % 2 === 0 ? { race: 11, cls: 1, nation: 2, st: [75, 65, 60, 50, 50] } : { race: 1, cls: 1, nation: 1, st: [75, 65, 60, 50, 50] };
}

async function bot(i, hepsiHazir) {
  const sb = createClient(URL_, KEY, { auth: { persistSession: false, autoRefreshToken: false } });
  const account = `lt${RUN}${String(i).padStart(2, '0')}`;
  const email = `${account}@loadtest.example.com`;
  const password = randomBytes(12).toString('base64url') + 'Aa1';
  const kim = kimlik(i);
  const b = { i, account, user: null, char: null, hata: null };
  const t0 = performance.now();
  try {
    const ok = await sb.rpc('account_available', { p_account: account });
    if (ok.error || !ok.data) throw new Error('hesap adı: ' + (ok.error?.message || 'dolu'));
    const su = await sb.auth.signUp({ email, password, options: { data: { account } } });
    if (su.error) throw su.error;
    let ses = su.data.session;
    if (!ses) { const g = await sb.auth.signInWithPassword({ email, password }); if (g.error) throw g.error; ses = g.data.session; }
    b.user = ses.user.id;
    const [s, t, d, n, c] = kim.st;
    const cr = await sb.rpc('create_character', { p_server: 1, p_slot: 0, p_name: `LT${RUN}${i}`.slice(0, 14), p_race: kim.race, p_class: kim.cls, p_face: 0, p_hair: 0, p_str: s, p_sta: t, p_dex: d, p_int: n, p_cha: c });
    if (cr.error) throw cr.error;
    b.char = cr.data;
    sure.kayit.push(performance.now() - t0);
  } catch (e) { b.hata = String(e.message || e); console.error(`bot ${i} kayıt hatası: ${b.hata}`); hepsiHazir.say(); return b; }
  hepsiHazir.say(true);

  const benim = String(b.char);
  const ch = sb.channel(KANAL, { config: { broadcast: { self: false } } });
  const konum = new Map();   // başkalarının son konumu: id → {x,z,n,t}
  ch.on('broadcast', { event: 'pos' }, ({ payload: p }) => {
    sure.alinan++;
    if (p?.t) sure.lat.push(Date.now() - p.t);
    if (p?.id && p.id !== benim) konum.set(p.id, { x: p.x, z: p.z, n: p.n, t: Date.now() });
  });
  let abone = false;
  ch.subscribe((s) => { if (s === 'SUBSCRIBED') abone = true; });
  const gen = sb.channel('oyun:genel', { config: { presence: { key: benim } } });
  gen.subscribe((s) => { if (s === 'SUBSCRIBED') gen.track({ name: `LT${i}`, zone: ZONE, nation: kim.nation }); });

  let x, z;
  let moblar = [];
  if (MODE === 'rlb') {
    // yönetici karakteri RLB'ye taşıyana kadar bekle (en çok 15 dk)
    const son = performance.now() + 15 * 60000;
    for (;;) {
      const { data } = await sb.from('characters').select('x,z,zone,level').eq('id', b.char).single();
      if (data?.zone === ZONE && data.level >= 50) { x = data.x; z = data.z; break; }
      if (performance.now() > son) { b.hata = 'RLB taşıma gelmedi'; console.error(`bot ${i}: ${b.hata}`); return b; }
      await bekle(3000);
    }
    await hepsiHazir.tasindi;
  } else {
    const { data: ch0 } = await sb.from('characters').select('x,z').eq('id', b.char).single();
    x = ch0?.x ?? 779; z = ch0?.z ?? 450;
    const { data: ml } = await sb.from('mob_instances').select('id,x,z,hp,dead_until').eq('zone', ZONE).limit(400);
    moblar = (ml || []).map((m) => ({ ...m, d: Math.hypot(m.x - x, m.z - z) })).sort((a, c) => a.d - c.d).slice(0, 15);
  }
  const bitis = performance.now() + DUR;
  let sonKaydet = 0, seq = 0;
  const yayinT = setInterval(() => { if (!abone) return; ch.send({ type: 'broadcast', event: 'pos', payload: { id: benim, n: kim.nation, s: ++seq, x: +x.toFixed(2), y: 0, z: +z.toFixed(2), yaw: 0, t: Date.now() } }); sure.yayin++; }, MODE === 'rlb' ? 100 : 150);
  const pingT = setInterval(() => olc(sure.ping, () => sb.rpc('baglanti_ping')), 2000);
  const kaydet = () => { if (performance.now() - sonKaydet > 5000) { sonKaydet = performance.now(); olc(sure.rpc, () => sb.from('characters').update({ x, y: 0, z, yaw: 0 }).eq('id', b.char)); } };
  await bekle(Math.random() * 3000);

  if (MODE === 'rlb') {
    while (performance.now() < bitis) {
      const dusman = [...konum.entries()].filter(([, v]) => v.n && v.n !== kim.nation && Date.now() - v.t < 3000);
      if (!dusman.length) { await bekle(500); continue; }
      const [hid, h] = dusman[Math.floor(Math.random() * dusman.length)];
      x = h.x - 2; z = h.z; kaydet();
      const a = await olc(sure.rpc, () => sb.rpc('pvp_attack', { p_char: b.char, p_hedef: Number(hid), p_x: x, p_z: z, p_hx: h.x, p_hz: h.z }));
      const d = a?.data;
      if (d?.ok) { sure.pvp.ok++; if (d.dead) sure.oldu++; }
      else if (d) { const r = String(d.reason || 'bilinmiyor').slice(0, 40); sure.pvp.red[r] = (sure.pvp.red[r] || 0) + 1; if (d.reason === 'You are dead.') { await bekle(5200); await olc(sure.rpc, () => sb.rpc('revive', { p_char: b.char })); sure.revive++; } }
      await bekle(600 + Math.random() * 150);
    }
  } else {
    while (performance.now() < bitis) {
      const m = moblar[Math.floor(Math.random() * moblar.length)];
      if (!m) { await bekle(1000); continue; }
      x = m.x + (Math.random() - 0.5) * 2; z = m.z + (Math.random() - 0.5) * 2; kaydet();
      const a = await olc(sure.rpc, () => sb.rpc('mob_attack', { p_char: b.char, p_mob: m.id, p_x: x, p_z: z, p_mx: m.x, p_mz: m.z }));
      if (a?.error) { await bekle(1500); continue; }
      sure.tamam++;
      for (let k = 0; k < 6 && performance.now() < bitis; k++) {
        await bekle(1450 + Math.random() * 200);
        const s = await olc(sure.rpc, () => sb.rpc('mob_strike', { p_char: b.char, p_mob: m.id }));
        const d = s?.data;
        if (d?.reason === 'bekle') sure.bekle++; else if (d?.ok) sure.vurus++;
        if (d?.dead || (d?.ok === false && d?.reason !== 'bekle')) { if (d?.dead) sure.oldu++; break; }
      }
    }
  }
  clearInterval(yayinT); clearInterval(pingT);
  await sb.removeAllChannels();
  return b;
}

// kayıt bariyeri: tüm botlar kayıt olunca (ya da hata alınca) "hepsi hazır" çözülür; sonra taşıma beklenir
let bitenSay = 0, basariSay = 0, cozHazir; const hazirP = new Promise((r) => (cozHazir = r));
const hepsiHazir = {
  say: (basari) => { bitenSay++; if (basari) basariSay++; if (bitenSay === N) { console.log(`KAYIT_TAMAM ${basariSay}/${N} run=${RUN}`); cozHazir(); } },
  get tasindi() { return hazirP; },
};

console.log(`Yük testi başlıyor: mod=${MODE}, ${N} bot, ${DUR / 1000} sn, kayıt aralığı ${GAP} ms, çalışma ${RUN}`);
const sonuc = [];
await Promise.all(Array.from({ length: N }, async (_, i) => { await bekle(i * GAP); sonuc.push(await bot(i, hepsiHazir)); }));

const hesap = sonuc.filter((r) => r.char).length;
console.log(JSON.stringify({
  run: RUN, mod: MODE, bot_istenen: N, bot_basarili: hesap, kayit_ms_p50: pct(sure.kayit, 0.5), kayit_ms_p95: pct(sure.kayit, 0.95),
  rpc_istek: sure.rpc.length, rpc_ms_p50: pct(sure.rpc, 0.5), rpc_ms_p95: pct(sure.rpc, 0.95), rpc_ms_max: pct(sure.rpc, 1),
  ping_ms_p50: pct(sure.ping, 0.5), ping_ms_p95: pct(sure.ping, 0.95), ping_ms_max: pct(sure.ping, 1),
  hata: sure.hata, hata_ornekleri: sure.hataOrnek,
  mob_saldiri: sure.tamam, vurus: sure.vurus, vurus_bekle: sure.bekle, mob_oldu: sure.oldu,
  pvp_basarili: sure.pvp.ok, pvp_reddedilen: sure.pvp.red, pvp_oldurme: sure.oldu, revive: sure.revive,
  yayin_gonderilen: sure.yayin, yayin_alinan: sure.alinan, realtime_gecikme_ms_p50: pct(sure.lat, 0.5), realtime_gecikme_ms_p95: pct(sure.lat, 0.95), realtime_gecikme_ms_max: pct(sure.lat, 1),
}, null, 2));
console.log(`TEMIZLIK: hesap öneki lt${RUN}, karakter öneki LT${RUN}`);
process.exit(0);
