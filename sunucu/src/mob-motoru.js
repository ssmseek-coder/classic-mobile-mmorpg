// ASGARD VDS mob motoru: dolaşma, aggro, takip, dönüş ve sunucu taraflı saldırı zamanlaması.
export const MOB_AI_MESAFE = 70; // combat.js içindeki MOB_GORUS ile aynı: uzak boşta mobun AI'si çalışmaz.

const HASH01 = (a, b) => {
  let h = Math.imul(a | 0, 374761393) ^ Math.imul(b | 0, 668265263);
  h = Math.imul(h ^ (h >>> 13), 1274126177);
  return ((h ^ (h >>> 16)) >>> 0) / 4294967296;
};

function template(m) {
  if (!m) return null;
  const attack = Number(m.damage) > 0 || Number(m.atk) > 0;
  const sid = Number(m.sid ?? 0);
  return {
    aggressive: Number(m.search_range || 0) >= 5 && attack,
    passive: !attack,
    fixed: (sid >= 19067 && sid <= 19069) || (sid >= 7032 && sid <= 7034),
    scarecrow: sid >= 19067 && sid <= 19072,
    walk: 1.2 + Math.min(2, (Number(m.speed1) || 1) * 0.35),
    run: 3.4 + Math.min(3, (Number(m.speed2) || 3) * 0.3),
    attackRange: Math.max(2, Math.min(12, (Number(m.attack_range) || 20) / 10)),
  };
}

export function gezinmeNoktasi(mob, timeSeconds) {
  const id = Number(mob.id);
  const t = template(mob.monsters);
  const home = mob.home || { x: Number(mob.x) || 0, z: Number(mob.z) || 0, radius: 3 };
  const spot = mob.spawn || { x: Number(mob.x) || 0, z: Number(mob.z) || 0 };
  const fixed = !!t?.fixed;
  const yaw = Number(mob.sim?.yaw) || 0;
  if (fixed) return { x: spot.x, z: spot.z, yaw, moving: false };
  const period = 9 + (id % 4);
  const phase = HASH01(id, 7) * period;
  const absolute = timeSeconds + phase;
  const segment = Math.floor(absolute / period);
  const elapsed = absolute - segment * period;
  const radius = Math.max(1.5, Number(home.radius) || 3);
  const point = (i) => {
    const angle = HASH01(id, i * 2 + 1) * Math.PI * 2;
    const distance = Math.sqrt(HASH01(id, i * 2 + 2)) * radius;
    return [home.x + Math.cos(angle) * distance, home.z + Math.sin(angle) * distance];
  };
  const a = point(segment - 1), b = point(segment);
  const distance = Math.hypot(b[0] - a[0], b[1] - a[1]);
  const walkTime = Math.min(period * 0.7, distance / Math.max(0.5, t?.walk || 1.5));
  const direction = Math.atan2(b[0] - a[0], b[1] - a[1]);
  if (elapsed < walkTime && walkTime > 0) {
    const f = elapsed / walkTime;
    return { x: a[0] + (b[0] - a[0]) * f, z: a[1] + (b[1] - a[1]) * f, yaw: direction, moving: true };
  }
  return { x: b[0], z: b[1], yaw: direction, moving: false };
}

function turn(current, target, step) {
  const diff = ((target - current + Math.PI * 3) % (Math.PI * 2)) - Math.PI;
  return current + Math.max(-step, Math.min(step, diff));
}

function nextMobState(mob, players, dt, now) {
  const t = template(mob.monsters);
  if (!t) return null;
  const sim = mob.sim || (mob.sim = {
    x: Number(mob.x) || 0, z: Number(mob.z) || 0,
    yaw: HASH01(Number(mob.id), 91) * Math.PI * 2,
    moving: false, aggro: false, returning: false, triggerAt: 0, aggroAt: 0, targetId: null,
  });
  const home = mob.home || { x: Number(mob.x) || 0, z: Number(mob.z) || 0, radius: 3 };
  const spawn = mob.spawn || { x: Number(mob.x) || 0, z: Number(mob.z) || 0 };
  const deadUntil = mob.dead_until ? Date.parse(mob.dead_until) : 0;
  if (deadUntil && deadUntil > now) {
    sim.x = spawn.x; sim.z = spawn.z; sim.moving = false; sim.aggro = false; sim.returning = false;
    return sim;
  }

  let nearest = null, nearestDistance = Infinity;
  for (const p of players) {
    if (!p || now - Number(p.t || 0) > 10000) continue;
    const d = Math.hypot(Number(p.x) - sim.x, Number(p.z) - sim.z);
    if (d < nearestDistance) { nearest = p; nearestDistance = d; }
  }

  if (!sim.aggro && !sim.returning && t.aggressive && nearest && nearestDistance < 5) {
    if (!sim.triggerAt) sim.triggerAt = now;
    if (now - sim.triggerAt >= 3000) {
      sim.aggro = true; sim.aggroAt = now; sim.targetId = String(nearest.id); sim.triggerAt = 0;
    }
  } else if (!sim.aggro) sim.triggerAt = 0;

  const fromHome = Math.hypot(sim.x - home.x, sim.z - home.z);
  const target = sim.targetId == null ? null : players.find((p) => String(p.id) === String(sim.targetId) && now - Number(p.t || 0) <= 10000);
  if (sim.aggro && (!target || fromHome > (Number(home.radius) || 3) + 50 || now - sim.aggroAt > 30000)) {
    sim.aggro = false; sim.returning = true; sim.targetId = null;
  }

  let tx, tz, speed = t.walk;
  if (sim.aggro && target && !t.passive) {
    const distance = Math.hypot(target.x - sim.x, target.z - sim.z);
    if (distance > t.attackRange * 0.8) { tx = target.x; tz = target.z; speed = t.run; }
    if (!tx) sim.yaw = turn(sim.yaw, Math.atan2(target.x - sim.x, target.z - sim.z), dt * 10);
  } else if (sim.returning) {
    const point = gezinmeNoktasi(mob, now / 1000);
    tx = point.x; tz = point.z; speed = t.run;
    if (Math.hypot(tx - sim.x, tz - sim.z) < 0.6) {
      sim.returning = false; sim.aggro = false; sim.targetId = null;
    }
  } else if (t.scarecrow && !t.fixed) {
    const radius = Math.max(1, Number(home.radius) || 1);
    const period = 4 * radius / 1.6;
    const u = ((now / 1000 / period) + HASH01(Number(mob.id), 5)) % 1;
    const triangle = u < 0.5 ? 4 * u - 1 : 3 - 4 * u;
    sim.z = home.z; sim.x = home.x + radius * triangle; sim.moving = true;
  } else {
    const point = gezinmeNoktasi(mob, now / 1000);
    const distance = Math.hypot(point.x - sim.x, point.z - sim.z);
    if (distance > 0.6) { tx = point.x; tz = point.z; speed = Math.max(t.run, t.walk); }
    else { sim.x = point.x; sim.z = point.z; if (point.moving) sim.yaw = turn(sim.yaw, point.yaw, dt * 8); }
  }

  if (tx != null && tz != null) {
    const dx = tx - sim.x, dz = tz - sim.z, distance = Math.hypot(dx, dz);
    if (distance > 0.05) {
      const step = Math.min(distance, speed * dt);
      sim.x += dx / distance * step; sim.z += dz / distance * step;
      sim.yaw = turn(sim.yaw, Math.atan2(dx, dz), dt * 8);
      sim.moving = step > 0.3 * dt;
    } else sim.moving = false;
  } else if (!t.scarecrow) sim.moving = false;
  return sim;
}

export class MobMotoru {
  constructor() { this.bolgeler = new Map(); this.sonAdim = new Map(); this.adimSayisi = 0; this.hata = 0; }

  hedefle(zone, mobMap, mobId, charId, now = Date.now()) {
    const mob = mobMap?.get(Number(mobId));
    if (!mob?.monsters || !(Number(mob.monsters.damage) > 0 || Number(mob.monsters.atk) > 0) || (mob.dead_until && Date.parse(mob.dead_until) > now)) return false;
    const sim = mob.sim || (mob.sim = {
      x: Number(mob.x) || 0, z: Number(mob.z) || 0,
      yaw: HASH01(Number(mob.id), 91) * Math.PI * 2,
      moving: false, aggro: false, returning: false, triggerAt: 0, aggroAt: 0, targetId: null,
    });
    sim.aggro = true; sim.returning = false; sim.triggerAt = 0;
    sim.aggroAt = now; sim.targetId = String(charId);
    return true;
  }

  hedefiBirak(zone, mobMap, mobId, charId) {
    const sim = mobMap?.get(Number(mobId))?.sim;
    if (!sim || (charId != null && String(sim.targetId) !== String(charId))) return false;
    sim.aggro = false; sim.returning = true; sim.targetId = null; sim.sonSaldiri = 0;
    return true;
  }

  adim(zone, mobMap, players, now = Date.now()) {
    if (!(mobMap instanceof Map)) return { mob: 0, aktif: 0, aggro: 0, donen: 0 };
    const oncekiAdim = this.sonAdim.get(zone);
    const dt = oncekiAdim == null ? 0.1 : Math.min(0.25, Math.max(0.01, (now - oncekiAdim) / 1000));
    this.sonAdim.set(zone, now);
    let tracked = 0, active = 0, aggro = 0, returning = 0;
    const ataklar = [];
    for (const mob of mobMap.values()) {
      if (!mob?.monsters) continue;
      // İstemci combat.js: 70 m dışındaki boşta mobun AI'si güncellenmez.
      // Uzakta takip hâlindeki mob ise aggro durumu bitene kadar çalışmayı sürdürür.
      const x = Number(mob.sim?.x ?? mob.x), z = Number(mob.sim?.z ?? mob.z);
      const yakinOyuncu = players.some((p) => {
        if (!p || now - Number(p.t || 0) > 10000) return false;
        const px = Number(p.x), pz = Number(p.z);
        return Number.isFinite(px) && Number.isFinite(pz) && Math.hypot(px - x, pz - z) <= MOB_AI_MESAFE;
      });
      const olu = mob.dead_until && Date.parse(mob.dead_until) > now;
      if (!yakinOyuncu && !mob.sim?.aggro && !olu) continue;
      try {
        const sim = nextMobState(mob, players, dt, now);
        if (!sim) continue;
        tracked++;
        const moved = Math.hypot(sim.x - Number(sim.lastX ?? sim.x), sim.z - Number(sim.lastZ ?? sim.z)) > 0.02;
        if (moved || sim.aggro || sim.returning) active++;
        if (sim.aggro) aggro++;
        if (sim.returning) returning++;
        const target = sim.targetId == null ? null : players.find((p) => String(p.id) === String(sim.targetId) && now - Number(p.t || 0) <= 10000);
        if (sim.aggro && target && !sim.returning && !template(mob.monsters)?.passive) {
          const distance = Math.hypot(Number(target.x) - sim.x, Number(target.z) - sim.z);
          const reach = template(mob.monsters)?.attackRange || 2;
          if (distance <= reach + 1 && now >= Number(sim.sonSaldiri || 0)) {
            sim.sonSaldiri = now + 1500;
            sim.aggroAt = now;
            ataklar.push({ mob: Number(mob.id), char: String(target.id), mx: sim.x, mz: sim.z });
          }
        }
        sim.lastX = sim.x; sim.lastZ = sim.z;
      } catch { this.hata++; }
    }
    const report = { mob: tracked, aktif: active, aggro, donen: returning, oyuncu: players.length, zaman: now };
    this.bolgeler.set(zone, report); this.adimSayisi++;
    return { ...report, ataklar };
  }

  ozet() {
    return { adim: this.adimSayisi, hata: this.hata, bolgeler: Object.fromEntries(this.bolgeler) };
  }
}
