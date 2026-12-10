// ASGARD yük testi: N sahte oyuncu (kayıt → karakter → Moradon'da mob kesme + konum yayını).
// Kullanım: node bots.mjs  (ortam: BOT_COUNT, DURATION_SEC, RUN_ID, SB_URL, SB_KEY)
import { createClient } from '@supabase/supabase-js';
import { randomBytes } from 'node:crypto';

const URL_ = process.env.SB_URL, KEY = process.env.SB_KEY;
const N = Math.min(50, Number(process.env.BOT_COUNT || 20));
const DUR = Math.min(900, Number(process.env.DURATION_SEC || 300)) * 1000;
const RUN = (process.env.RUN_ID || String(Date.now() % 1e6)).replace(/\W/g, '').slice(0, 8);
const ZONE = 'moradon';
if (!URL_ || !KEY) { console.error('SB_URL / SB_KEY gerekli'); process.exit(1); }

const sure = { rpc: [], ping: [], hata: 0, tamam: 0, vurus: 0, oldu: 0, bekle: 0, kayit: [], yayin: 0 };
const bekle = (ms) => new Promise((r) => setTimeout(r, ms));
const olc = async (dizi, f) => { const t = performance.now(); try { const r = await f(); dizi.push(performance.now() - t); return r; } catch (e) { sure.hata++; dizi.push(performance.now() - t); return { error: e }; } };
const pct = (a, p) => { if (!a.length) return 0; const s = [...a].sort((x, y) => x - y); return Math.round(s[Math.min(s.length - 1, Math.floor(s.length * p))]); };

async function bot(i) {
  const sb = createClient(URL_, KEY, { auth: { persistSession: false, autoRefreshToken: false } });
  const account = `lt${RUN}${String(i).padStart(2, '0')}`;
  const email = `${account}@loadtest.example.com`;
  const password = randomBytes(12).toString('base64url') + 'Aa1';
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
    const cr = await sb.rpc('create_character', { p_server: 1, p_slot: 0, p_name: `LT${RUN}${i}`.slice(0, 14), p_race: 12, p_class: 2, p_face: 0, p_hair: 0, p_str: 60, p_sta: 60, p_dex: 60, p_int: 60, p_cha: 50 });
    if (cr.error) throw cr.error;
    b.char = cr.data;
    sure.kayit.push(performance.now() - t0);
  } catch (e) { b.hata = String(e.message || e); console.error(`bot ${i} kayıt hatası: ${b.hata}`); return b; }

  const ch = sb.channel(`bolge:${ZONE}:k1`, { config: { broadcast: { self: false } } });
  ch.on('broadcast', { event: 'pos' }, () => {});
  ch.subscribe();
  const gen = sb.channel('oyun:genel', { config: { presence: { key: String(b.char) } } });
  gen.subscribe((s) => { if (s === 'SUBSCRIBED') gen.track({ name: `LT${i}`, zone: ZONE }); });

  const { data: ch0 } = await sb.from('characters').select('x,z').eq('id', b.char).single();
  let x = ch0?.x ?? 779, z = ch0?.z ?? 450;
  const { data: moblar } = await sb.from('mob_instances').select('id,x,z,hp,dead_until').eq('zone', ZONE).limit(400);
  const yakin = (moblar || []).map((m) => ({ ...m, d: Math.hypot(m.x - x, m.z - z) })).sort((a, c) => a.d - c.d).slice(0, 15);
  const bitis = performance.now() + DUR;
  let sonKaydet = 0, seq = 0;
  const yayinT = setInterval(() => { ch.send({ type: 'broadcast', event: 'pos', payload: { id: String(b.char), s: ++seq, x: +x.toFixed(2), y: 0, z: +z.toFixed(2), yaw: 0 } }); sure.yayin++; }, 150);
  const pingT = setInterval(() => olc(sure.ping, () => sb.rpc('baglanti_ping')), 2000);
  await bekle(Math.random() * 3000);
  while (performance.now() < bitis) {
    const m = yakin[Math.floor(Math.random() * yakin.length)];
    if (!m) { await bekle(1000); continue; }
    x = m.x + (Math.random() - 0.5) * 2; z = m.z + (Math.random() - 0.5) * 2;
    if (performance.now() - sonKaydet > 5000) { sonKaydet = performance.now(); olc(sure.rpc, () => sb.from('characters').update({ x, y: 0, z, yaw: 0 }).eq('id', b.char)); }
    const a = await olc(sure.rpc, () => sb.rpc('mob_attack', { p_char: b.char, p_mob: m.id, p_x: x, p_z: z, p_mx: m.x, p_mz: m.z }));
    if (a?.error) { await bekle(1500); continue; }
    sure.tamam++;
    for (let k = 0; k < 6 && performance.now() < bitis; k++) {
      await bekle(1450 + Math.random() * 200);
      const s = await olc(sure.rpc, () => sb.rpc('mob_strike', { p_char: b.char, p_mob: m.id }));
      const d = s?.data;
      if (d?.reason === 'bekle') sure.bekle++;
      else if (d?.ok) sure.vurus++;
      if (d?.dead || d?.ok === false && d?.reason !== 'bekle') { if (d?.dead) sure.oldu++; break; }
    }
  }
  clearInterval(yayinT); clearInterval(pingT);
  await sb.removeAllChannels();
  return b;
}

console.log(`Yük testi başlıyor: ${N} bot, ${DUR / 1000} sn, çalışma ${RUN}`);
const sonuc = [];
await Promise.all(Array.from({ length: N }, async (_, i) => { await bekle(i * 400); sonuc.push(await bot(i)); }));

const hesap = sonuc.filter((r) => r.user).length;
console.log(JSON.stringify({
  run: RUN, bot_istenen: N, bot_basarili: hesap, kayit_ms_p50: pct(sure.kayit, 0.5), kayit_ms_p95: pct(sure.kayit, 0.95),
  rpc_istek: sure.rpc.length, rpc_ms_p50: pct(sure.rpc, 0.5), rpc_ms_p95: pct(sure.rpc, 0.95), rpc_ms_max: pct(sure.rpc, 1),
  ping_ms_p50: pct(sure.ping, 0.5), ping_ms_p95: pct(sure.ping, 0.95), ping_ms_max: pct(sure.ping, 1),
  hata: sure.hata, mob_saldiri: sure.tamam, vurus: sure.vurus, vurus_bekle: sure.bekle, mob_oldu: sure.oldu, yayin: sure.yayin,
}, null, 2));
console.log(`TEMIZLIK: hesap öneki lt${RUN}, karakter öneki LT${RUN}`);
process.exit(0);
