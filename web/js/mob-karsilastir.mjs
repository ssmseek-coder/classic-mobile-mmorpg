// VDS mob snapshot'larını mevcut istemci simülasyonuyla karşılaştırır.
// Bu modül hiçbir mob konumunu değiştirmez; yalnızca sınırlı süreli ölçüm tutar.
function angleDiff(a, b) {
  return Math.abs(((a - b + Math.PI * 3) % (Math.PI * 2)) - Math.PI);
}

function percentile(values, p) {
  if (!values.length) return null;
  const sorted = [...values].sort((a, b) => a - b);
  return +sorted[Math.min(sorted.length - 1, Math.floor((sorted.length - 1) * p))].toFixed(3);
}

export class MobKarsilastirma {
  constructor({ windowMs = 15000, maxSamples = 1200 } = {}) {
    this.windowMs = Math.max(1000, Number(windowMs) || 15000);
    this.maxSamples = Math.max(20, Number(maxSamples) || 1200);
    this.samples = [];
    this.paket = 0;
    this.kayit = 0;
    this.eslesen = 0;
    this.eksik = 0;
    this.durumFarki = 0;
    this.zone = null;
    this.epoch = null;
    this.sonAlim = null;
  }

  ekle(packet, localMobs, receivedAt = 0) {
    if (!packet || packet.t !== 'mb' || !Array.isArray(packet.l) || !(localMobs instanceof Map)) return false;
    const zone = String(packet.zone || '');
    const epoch = Number(packet.epoch) || 0;
    if (this.zone !== zone || this.epoch !== epoch) {
      this.samples.length = 0;
      this.zone = zone;
      this.epoch = epoch;
    }

    this.paket++;
    this.sonAlim = Number(receivedAt) || 0;
    for (const row of packet.l) {
      if (!Array.isArray(row) || row.length < 8) continue;
      const id = Number(row[0]), sx = Number(row[1]), sz = Number(row[2]), syaw = Number(row[3]);
      if (!Number.isFinite(id) || !Number.isFinite(sx) || !Number.isFinite(sz) || !Number.isFinite(syaw)) continue;
      this.kayit++;
      const mob = localMobs.get(id) ?? localMobs.get(String(row[0]));
      if (!mob?.pos || !Number.isFinite(Number(mob.pos.x)) || !Number.isFinite(Number(mob.pos.z))) {
        this.eksik++;
        continue;
      }

      const dx = Number(mob.pos.x) - sx, dz = Number(mob.pos.z) - sz;
      const distance = Math.hypot(dx, dz);
      const yaw = Number(mob.yaw) || 0;
      const localAggro = !!mob.aggro, localReturning = !!mob.returning;
      const serverAggro = !!row[5], serverReturning = !!row[6];
      const localDead = !!mob.dead || !!mob.dead_until && new Date(mob.dead_until).getTime() > Date.now();
      const serverDead = !!row[7];
      const stateMismatch = localAggro !== serverAggro || localReturning !== serverReturning || localDead !== serverDead;

      this.samples.push({
        at: this.sonAlim, distance, yaw: angleDiff(yaw, syaw),
        durumFarki: stateMismatch ? 1 : 0,
      });
      this.eslesen++;
      if (stateMismatch) this.durumFarki++;
    }

    const cutoff = this.sonAlim - this.windowMs;
    while (this.samples.length && (this.samples[0].at < cutoff || this.samples.length > this.maxSamples)) this.samples.shift();
    return this.ozet();
  }

  ozet() {
    const s = this.samples;
    const errors = s.map((x) => x.distance), yaw = s.map((x) => x.yaw);
    const avg = (a) => a.length ? +(a.reduce((sum, v) => sum + v, 0) / a.length).toFixed(3) : null;
    return {
      pencereMs: this.windowMs, bolge: this.zone, epoch: this.epoch,
      paket: this.paket, mobKaydi: this.kayit, eslesen: this.eslesen, eksik: this.eksik,
      ornek: s.length,
      ortHataM: avg(errors), p50HataM: percentile(errors, 0.5), p95HataM: percentile(errors, 0.95),
      maxHataM: errors.length ? +Math.max(...errors).toFixed(3) : null,
      ortYawHataDerece: yaw.length ? +(avg(yaw) * 180 / Math.PI).toFixed(2) : null,
      durumFarki: s.reduce((sum, x) => sum + x.durumFarki, 0),
      sonAlim: this.sonAlim,
    };
  }
}
