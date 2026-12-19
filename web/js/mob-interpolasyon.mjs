// VDS mob snapshot'ları için istemci tarafı ara-değerleme tamponu.
// Bu modül salt hesap yapar; Three.js sahnesine veya oyun durumuna dokunmaz.
const clamp = (v, lo, hi) => Math.max(lo, Math.min(hi, v));
const lerp = (a, b, t) => a + (b - a) * t;

export function aciAra(a, b, t) {
  const fark = ((b - a + Math.PI * 3) % (Math.PI * 2)) - Math.PI;
  return a + fark * t;
}

export class MobInterpolasyon {
  constructor({
    minDelayMs = 120,
    maxDelayMs = 360,
    baseDelayMs = 180,
    maxSamples = 10,
    maxAgeMs = 650,
    maxExtrapolationMs = 100,
  } = {}) {
    this.minDelayMs = minDelayMs;
    this.maxDelayMs = maxDelayMs;
    this.delayMs = clamp(baseDelayMs, minDelayMs, maxDelayMs);
    this.maxSamples = maxSamples;
    this.maxAgeMs = maxAgeMs;
    this.maxExtrapolationMs = maxExtrapolationMs;
    this.samples = new Map();
    this.epoch = null;
    this.zone = null;
    this.seq = 0;
    this.lastPacketAt = null;
    this.avgGapMs = 100;
    this.jitterMs = 15;
    this.paket = 0;
    this.mobKaydi = 0;
    this.eskiPaket = 0;
  }

  push(packet, receivedAt = performance.now()) {
    if (!packet || packet.t !== 'mb' || !Array.isArray(packet.l) || !Number.isFinite(receivedAt)) return false;
    const epoch = Number(packet.epoch) || 0;
    const zone = String(packet.zone || '');
    const seq = Number(packet.q) || 0;
    if (this.epoch !== epoch || this.zone !== zone) {
      this.samples.clear();
      this.epoch = epoch;
      this.zone = zone;
      this.seq = 0;
      this.lastPacketAt = null;
    }
    if (seq <= this.seq) { this.eskiPaket++; return false; }
    this.seq = seq;

    if (this.lastPacketAt != null) {
      const gap = clamp(receivedAt - this.lastPacketAt, 1, 2000);
      this.avgGapMs = this.avgGapMs * 0.85 + gap * 0.15;
      this.jitterMs = this.jitterMs * 0.85 + Math.abs(gap - this.avgGapMs) * 0.15;
      this.delayMs = clamp(this.avgGapMs + 2 * this.jitterMs + 30, this.minDelayMs, this.maxDelayMs);
    }
    this.lastPacketAt = receivedAt;
    this.paket++;

    for (const item of packet.l) {
      if (!Array.isArray(item) || item.length < 8) continue;
      const id = Number(item[0]), x = Number(item[1]), z = Number(item[2]), yaw = Number(item[3]);
      if (!Number.isFinite(id) || !Number.isFinite(x) || !Number.isFinite(z) || !Number.isFinite(yaw)) continue;
      const sample = {
        id, x, z, yaw,
        moving: !!item[4], aggro: !!item[5], returning: !!item[6], dead: !!item[7],
        time: receivedAt, seq,
      };
      let list = this.samples.get(id);
      if (!list) this.samples.set(id, (list = []));
      if (list.length && receivedAt <= list[list.length - 1].time) continue;
      list.push(sample);
      while (list.length > this.maxSamples) list.shift();
      this.mobKaydi++;
    }

    for (const [id, list] of this.samples) {
      if (!list.length || receivedAt - list[list.length - 1].time > this.maxAgeMs * 2) this.samples.delete(id);
    }
    return true;
  }

  al(id, now = performance.now()) {
    const list = this.samples.get(Number(id));
    if (!list?.length || !Number.isFinite(now)) return null;
    const last = list[list.length - 1];
    if (now - last.time > this.maxAgeMs) return null;
    const target = now - this.delayMs;
    let a = null, b = null;
    for (const s of list) {
      if (s.time <= target) a = s;
      if (s.time >= target) { b = s; break; }
    }
    if (!a && b) return { ...b, gecikme: this.delayMs };
    if (a && b) {
      if (a === b || b.time <= a.time) return { ...a, gecikme: this.delayMs };
      const t = clamp((target - a.time) / (b.time - a.time), 0, 1);
      return {
        id: a.id, x: lerp(a.x, b.x, t), z: lerp(a.z, b.z, t),
        yaw: aciAra(a.yaw, b.yaw, t),
        moving: t < 0.5 ? a.moving : b.moving,
        aggro: t < 0.5 ? a.aggro : b.aggro,
        returning: t < 0.5 ? a.returning : b.returning,
        dead: t < 0.5 ? a.dead : b.dead,
        time: target, gecikme: this.delayMs,
      };
    }
    if (a && !b) {
      const ahead = clamp(target - a.time, 0, this.maxExtrapolationMs);
      if (ahead > 0 && list.length > 1) {
        const prev = list[list.length - 2], dt = a.time - prev.time;
        if (dt > 0) {
          const factor = ahead / dt;
          return {
            ...a,
            x: a.x + (a.x - prev.x) * factor,
            z: a.z + (a.z - prev.z) * factor,
            gecikme: this.delayMs,
          };
        }
      }
      return { ...a, gecikme: this.delayMs };
    }
    return { ...last, gecikme: this.delayMs };
  }

  temizle() {
    this.samples.clear();
    this.epoch = null;
    this.zone = null;
    this.seq = 0;
    this.lastPacketAt = null;
  }

  ozet() {
    return {
      paket: this.paket, mobKaydi: this.mobKaydi, mob: this.samples.size,
      gecikmeMs: Math.round(this.delayMs), eskiPaket: this.eskiPaket,
      zone: this.zone, seq: this.seq,
    };
  }
}
