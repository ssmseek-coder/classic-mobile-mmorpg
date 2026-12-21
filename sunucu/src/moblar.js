// Mob durumu önbelleği (aşama 3): bölgedeki canlı mobları ve doğurucuları Supabase'ten okur.
// Gölge motoru yalnız bellekte hesap yapar; bu modül DB'ye yazmaz.
const SAYFA = 1000;

async function tumSatirlar(url, headers) {
  const out = [];
  for (let offset = 0; ; offset += SAYFA) {
    const u = new URL(url);
    u.searchParams.set('limit', String(SAYFA));
    u.searchParams.set('offset', String(offset));
    const r = await fetch(u, { headers });
    if (!r.ok) throw new Error('Supabase mob sorgusu: HTTP ' + r.status);
    const rows = await r.json();
    if (!Array.isArray(rows)) throw new Error('Supabase mob sorgusu beklenmeyen yanıt döndürdü');
    out.push(...rows);
    if (rows.length < SAYFA) return out;
  }
}

export class MobOnbellek {
  constructor({ url, anon }) { this.url = url; this.anon = anon; this.bolgeler = new Map(); this.yuklemeler = new Map(); this.sonDeneme = new Map(); this.hata = 0; }

  yukle(zone, jeton) {
    if (!this.url || !jeton || !/^[\w-]+$/.test(zone)) return Promise.resolve(false);
    if (this.yuklemeler.has(zone)) return this.yuklemeler.get(zone);
    const now = Date.now();
    if ((this.sonDeneme.get(zone) || 0) > now) return Promise.resolve(false);
    this.sonDeneme.set(zone, now + 5000); // Hata durumunda 5 sn bekle; 10 Hz döngüde Supabase'e yük bindirme.
    const istek = this._yukle(zone, jeton).finally(() => this.yuklemeler.delete(zone));
    this.yuklemeler.set(zone, istek);
    return istek;
  }

  async _yukle(zone, jeton) {
    try {
      const onceki = this.bolgeler.get(zone);
      const headers = {
        apikey: this.anon,
        Authorization: 'Bearer ' + jeton,
        'Accept-Profile': 'ko98',
      };
      const [instances, spawners] = await Promise.all([
        tumSatirlar(`${this.url}/rest/v1/mob_instances?zone=eq.${encodeURIComponent(zone)}&select=id,sid,spawner_id,hp,dead_until,last_hit_at,x,z,zone,monsters(*)&order=id`, headers),
        tumSatirlar(`${this.url}/rest/v1/spawners?zone=eq.${encodeURIComponent(zone)}&select=id,x,z,radius,regen_sec,enabled&order=id`, headers),
      ]);
      const sp = new Map(spawners.map((s) => [s.id, s]));
      const mob = new Map();
      for (const row of instances) {
        const home = sp.get(row.spawner_id);
        const x = Number(row.x) || 0, z = Number(row.z) || 0;
        mob.set(row.id, {
          ...row,
          spawn: { x, z },
          home: {
            x: Number(home?.x ?? x),
            z: Number(home?.z ?? z),
            radius: Math.max(1.5, Number(home?.radius) || 3),
          },
          sim: onceki?.mob.get(row.id)?.sim || null,
        });
      }
      this.bolgeler.set(zone, { mob, spawners: sp, zaman: Date.now() });
      return true;
    } catch {
      this.hata++;
      return false;
    }
  }

  sonucUygula(zone, mobId, sonuc) {
    const mob = this.bolgeler.get(zone)?.mob.get(Number(mobId));
    if (!mob || !sonuc || typeof sonuc !== 'object') return false;
    if (sonuc.mob_hp != null && Number.isFinite(Number(sonuc.mob_hp))) mob.hp = Number(sonuc.mob_hp);
    if (sonuc.killed) {
      mob.hp = 0;
      if (sonuc.respawn_at) mob.dead_until = sonuc.respawn_at;
      if (mob.sim) { mob.sim.aggro = false; mob.sim.returning = false; mob.sim.moving = false; mob.sim.targetId = null; }
    }
    return true;
  }

  async mobGuncelle(zone, mobId, jeton) {
    const mob = this.bolgeler.get(zone)?.mob.get(Number(mobId));
    if (!mob || !this.url || !jeton) return false;
    try {
      const u = new URL(`${this.url}/rest/v1/mob_instances`);
      u.searchParams.set('id', `eq.${Number(mobId)}`);
      u.searchParams.set('zone', `eq.${zone}`);
      u.searchParams.set('select', 'hp,dead_until,last_hit_at,x,z');
      const r = await fetch(u, { headers: { apikey: this.anon, Authorization: 'Bearer ' + jeton, 'Accept-Profile': 'ko98' } });
      if (!r.ok) return false;
      const rows = await r.json(), row = rows?.[0];
      if (!row) return false;
      Object.assign(mob, row);
      mob.spawn = { x: Number(row.x) || 0, z: Number(row.z) || 0 };
      if (mob.sim) { mob.sim.x = mob.spawn.x; mob.sim.z = mob.spawn.z; mob.sim.moving = false; mob.sim.aggro = false; mob.sim.returning = false; mob.sim.targetId = null; }
      return true;
    } catch { return false; }
  }

  eskiMi(zone, ms = 30000) { const b = this.bolgeler.get(zone); return !b || Date.now() - b.zaman > ms; }
  // (k201) bot öldürdü: sunucu içinden hemen işaretle (gerçek doğuş zamanı / yeri bir sonraki tazelemede gelir)
  botOldurdu(zone, mobId) { return this.sonucUygula(zone, mobId, { killed: true, respawn_at: new Date(Date.now() + 8000).toISOString() }); }
  ozet() {
    const o = {};
    for (const [z, b] of this.bolgeler) o[z] = { mob: b.mob.size, spawner: b.spawners?.size || 0, yas_sn: Math.round((Date.now() - b.zaman) / 1000) };
    return { hata: this.hata, bolgeler: o };
  }
}
