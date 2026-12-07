// ASGARD visible player-bot prototype.
// Opt-in only: GM + Moradon + ?botdemo=5. These are presentation/load-test actors,
// not authenticated accounts and not authoritative combatants.
const ADLAR = ['Arel','Liora','Kael','Mira','Thalen','Neris','Doran','Selin','Riven','Ayla','Eren','Lyra'];
const sinirla = (v, a, b) => Math.max(a, Math.min(b, v));

export function initBotDemo({ state, character, zone, player }) {
  const params = new URLSearchParams(location.search);
  const requested = Number(params.get('botdemo') || 0);
  if (!state?.ghost || zone !== 'moradon' || !requested) return null;

  const count = sinirla(Math.floor(requested), 1, 10);
  const host = String(character.id);
  const bots = [];
  let timer = 0, seq = 0, stopped = false, metaAt = 0;

  const baseX = player.position.x, baseZ = player.position.z;
  for (let i = 0; i < count; i++) {
    const id = `bot:${host}:${i + 1}`;
    const angle = (Math.PI * 2 * i) / count;
    const radius = 7 + (i % 4) * 3.5;
    const speed = 0.65 + (i % 3) * 0.18;
    const phase = angle + (i % 2 ? Math.PI : 0);
    const nation = i % 2 ? Number(character.nation) : (Number(character.nation) === 1 ? 2 : 1);
    const meta = {
      name: ADLAR[(i + Number(host.slice(-2) || 0)) % ADLAR.length] + (i > 0 ? String(10 + i) : ''),
      nation,
      race: character.race,
      face: character.face ?? 0,
      hair: character.hair ?? 0,
      sr: character.sac_renk ?? null,
      cls: character.class,
      level: Math.max(1, Number(character.level) || 1),
      gear: [],
      bot: 1
    };
    const bot = { id, meta, angle: phase, radius, speed, x: baseX + Math.cos(phase) * radius, z: baseZ + Math.sin(phase) * radius, lastX: null, lastZ: null };
    bots.push(bot);
  }

  function konumYayinla(b, now) {
    const x = sinirla(baseX + Math.cos(b.angle) * b.radius, 2, Number(state.world || 1024) - 2);
    const z = sinirla(baseZ + Math.sin(b.angle) * b.radius, 2, Number(state.world || 1024) - 2);
    const y = Number(state.heightAt?.(x, z)) || 0;
    const dt = b.lastAt ? Math.max(0.05, (now - b.lastAt) / 1000) : 0.25;
    const vx = b.lastX == null ? 0 : (x - b.lastX) / dt;
    const vz = b.lastZ == null ? 0 : (z - b.lastZ) / dt;
    const yaw = Math.atan2(vx, vz);
    const p = { s: ++seq, x: +x.toFixed(2), y: +y.toFixed(2), z: +z.toFixed(2), yaw: +yaw.toFixed(3), vx: +vx.toFixed(2), vz: +vz.toFixed(2), c: 'walk' };
    state.net?.botPos?.(b.id, p);
    state.uzakKonum?.(b.id, p);
    b.lastX = x; b.lastZ = z; b.lastAt = now;
  }

  function tick() {
    if (stopped || !state.net?.bagli?.()) return;
    const now = performance.now();
    if (now - metaAt > 12000) {
      metaAt = now;
      for (const b of bots) state.net.botMeta(b.id, b.meta);
    }
    for (const b of bots) {
      b.angle += b.speed * 0.25 / Math.max(4, b.radius);
      konumYayinla(b, now);
    }
  }

  const baslat = () => {
    if (stopped || timer) return;
    for (const b of bots) {
      state.uzakKatil?.(b.id, b.meta);
      konumYayinla(b, performance.now());
      state.net?.botMeta?.(b.id, b.meta, true);
    }
    metaAt = performance.now();
    timer = setInterval(tick, 250);
    console.info(`[ASGARD bots] ${count} Moradon test botu başlatıldı.`);
  };
  const bekle = setInterval(() => {
    if (state.net?.bagli?.()) { clearInterval(bekle); baslat(); }
  }, 250);

  return {
    count,
    stop() {
      if (stopped) return;
      stopped = true;
      clearInterval(bekle);
      clearInterval(timer);
      for (const b of bots) {
        state.net?.botBye?.(b.id);
        state.uzakAyril?.(b.id, { sebep: 'bot_stop' });
      }
      console.info('[ASGARD bots] Test botları durduruldu.');
    }
  };
}
