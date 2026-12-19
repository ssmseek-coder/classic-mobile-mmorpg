// VDS mob snapshot üretimi. Saf fonksiyon: DB veya WebSocket'e erişmez.
export const MOB_GORUS_MESAFESI = 85;
export const MOB_PAKET_UST_SINIR = 600;

export function mobSnapshotUret(mobMap, player, { zone, seq, now = Date.now(), epoch, radius = MOB_GORUS_MESAFESI } = {}) {
  if (!(mobMap instanceof Map) || !player || !Number.isFinite(Number(player.x)) || !Number.isFinite(Number(player.z))) return null;
  const limit = Math.max(10, Math.min(150, Number(radius) || MOB_GORUS_MESAFESI));
  const r2 = limit * limit;
  const mobs = [];
  for (const mob of mobMap.values()) {
    if (!mob || !Number.isFinite(Number(mob.id))) continue;
    const sim = mob.sim;
    const x = Number(sim?.x ?? mob.x), z = Number(sim?.z ?? mob.z);
    if (!Number.isFinite(x) || !Number.isFinite(z)) continue;
    const dx = x - Number(player.x), dz = z - Number(player.z);
    if (dx * dx + dz * dz > r2) continue;
    const deadUntil = mob.dead_until ? Date.parse(mob.dead_until) : 0;
    mobs.push([
      Number(mob.id), +x.toFixed(2), +z.toFixed(2),
      +Number(sim?.yaw || 0).toFixed(3),
      sim?.moving ? 1 : 0,
      sim?.aggro ? 1 : 0,
      sim?.returning ? 1 : 0,
      deadUntil > now ? 1 : 0,
    ]);
    if (mobs.length >= MOB_PAKET_UST_SINIR) break;
  }
  return { t: 'mb', zone: String(zone || ''), q: Number(seq) || 0, at: now, epoch: Number(epoch) || 0, l: mobs };
}
