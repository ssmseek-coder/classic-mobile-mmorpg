// Mob durumu önbelleği (aşama 3, GÖLGE MOD): bölgedeki canlı mobları Supabase'ten okuyup bellekte tutar.
// Henüz hasar/ölüm yetkisi YOKTUR; yalnız okunur ve doğruluğu ölçülür. Okuma, bölgedeki bir oyuncunun jetonuyla yapılır (RLS).
const YENILE_MS = 30000;

export class MobOnbellek {
  constructor({ url, anon }) { this.url = url; this.anon = anon; this.bolgeler = new Map(); this.hata = 0; }

  async yukle(zone, jeton) {
    if (!this.url || !jeton || !/^[\w-]+$/.test(zone)) return false;
    try {
      const r = await fetch(`${this.url}/rest/v1/mob_instances?zone=eq.${encodeURIComponent(zone)}&select=id,sid,spawner_id,hp,dead_until,x,z,monsters(name,hp,level)&limit=5000`, {
        headers: { apikey: this.anon, Authorization: 'Bearer ' + jeton, 'Accept-Profile': 'ko98' },
      });
      if (!r.ok) { this.hata++; return false; }
      const liste = await r.json(), m = new Map();
      for (const i of liste) m.set(i.id, { id: i.id, sid: i.sid, hp: i.hp, olu_bitis: i.dead_until ? Date.parse(i.dead_until) : 0, x: i.x, z: i.z, maxhp: i.monsters?.hp, ad: i.monsters?.name });
      this.bolgeler.set(zone, { mob: m, zaman: Date.now() });
      return true;
    } catch { this.hata++; return false; }
  }

  eskiMi(zone) { const b = this.bolgeler.get(zone); return !b || Date.now() - b.zaman > YENILE_MS; }
  ozet() { const o = {}; for (const [z, b] of this.bolgeler) o[z] = { mob: b.mob.size, yas_sn: Math.round((Date.now() - b.zaman) / 1000) }; return { hata: this.hata, bolgeler: o }; }
}
