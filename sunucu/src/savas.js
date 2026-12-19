// Savaş çağrıları (aşama 3, bayrak arkasında): oyuncunun vuruşu bu sunucudan veritabanına gider.
// Konum olarak istemcinin bildirdiği değil, sunucunun bildiği (konum paketinden gelen) değer kullanılır.
// Veritabanı fonksiyonu (sv_mob_attack) yalnızca service_role'a açıktır; anahtar yalnız bu sunucuda durur.
import { postJson } from './db.js';
const SIR = process.env.SUPABASE_SECRET || '';
const ARALIK_MS = 300;      // oyuncu başına en sık vuruş isteği (SQL kendi 550 ms / 1,25 sn sınırını ayrıca uygular)

export const savasHazir = () => !!SIR;

export async function mobVur(url, o, m) {
  const simdi = Date.now();
  if (o.vurVar) return { ok: false, reason: 'bekle' };
  if (simdi - (o.sonVur || 0) < ARALIK_MS) return { ok: false, reason: 'bekle' };
  const mob = Number(m.mob); if (!Number.isInteger(mob) || mob <= 0) return { ok: false, reason: 'yok' };
  o.vurVar = true; o.sonVur = simdi;
  try {
    const mx = Number.isFinite(Number(m.mx)) ? Number(m.mx) : null, mz = Number.isFinite(Number(m.mz)) ? Number(m.mz) : null;
    const r = await postJson(`${url}/rest/v1/rpc/sv_mob_attack`, { apikey: SIR, 'Content-Profile': 'ko98' },
      { p_char: Number(o.id), p_mob: mob, p_x: o.x, p_z: o.z, p_mx: mx, p_mz: mz });
    if (r.durum < 200 || r.durum >= 300) return { hata: String(r.json?.message || r.durum).slice(0, 200) };
    return r.json;
  } catch (e) { return { hata: String(e?.message || e).slice(0, 120) }; }
  finally { o.vurVar = false; }
}

// Mob saldırısı: hedef kararı VDS AI'den gelir; DB oyuncu, mob, menzil ve bekleme süresini doğrular.
export async function mobSaldir(url, oyuncu, atak) {
  if (!SIR || !oyuncu || !atak) return { hata: 'savas kapali' };
  const mob = Number(atak.mob), mx = Number(atak.mx), mz = Number(atak.mz);
  if (!Number.isInteger(mob) || mob <= 0 || !Number.isFinite(mx) || !Number.isFinite(mz)) return { ok: false, reason: 'hedef' };
  const simdi = Date.now();
  oyuncu.mobVuruslari ||= new Map();
  if (simdi < (oyuncu.mobVuruslari.get(mob) || 0)) return { ok: false, reason: 'bekle' };
  oyuncu.mobVuruslari.set(mob, simdi + 1200);
  try {
    const r = await postJson(`${url}/rest/v1/rpc/sv_mob_strike`, { apikey: SIR, 'Content-Profile': 'ko98' },
      { p_char: Number(oyuncu.id), p_mob: mob, p_x: Number(oyuncu.x), p_z: Number(oyuncu.z), p_mx: mx, p_mz: mz });
    if (r.durum < 200 || r.durum >= 300) return { hata: String(r.json?.message || r.durum).slice(0, 200) };
    return r.json;
  } catch (e) { return { hata: String(e?.message || e).slice(0, 120) }; }
}

// Yetenek kullanımı: sv_skill_use (sınıf / bekleme / mana / menzil kontrolleri veritabanı fonksiyonunda; konum sunucudan)
export async function yetenekKullan(url, o, m) {
  const simdi = Date.now();
  if (simdi - (o.sonYet || 0) < 80) return { ok: false, reason: 'bekle' };
  const skill = Number(m.skill); if (!Number.isInteger(skill) || skill <= 0) return { ok: false, reason: 'yok' };
  const mob = m.mob == null ? null : Number(m.mob); if (mob !== null && !Number.isInteger(mob)) return { ok: false, reason: 'yok' };
  o.sonYet = simdi;
  const sayi = (v) => (v == null || !Number.isFinite(Number(v)) ? null : Number(v));
  try {
    const r = await postJson(`${url}/rest/v1/rpc/sv_skill_use`, { apikey: SIR, 'Content-Profile': 'ko98' },
      { p_char: Number(o.id), p_skill: skill, p_mob: mob, p_x: o.x, p_z: o.z, p_mx: sayi(m.mx), p_mz: sayi(m.mz) });
    if (r.durum < 200 || r.durum >= 300) return { hata: String(r.json?.message || r.durum).slice(0, 200) };
    return r.json;
  } catch (e) { return { hata: String(e?.message || e).slice(0, 120) }; }
}
