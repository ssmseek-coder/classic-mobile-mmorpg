import { createClient } from "@supabase/supabase-js";

type Bot = {
  id: string; name: string; zone: string; channel: number; role: string;
  nation: number; race: number; cls: number; level: number; face: number;
  hair: number; sr: number | null; gear: unknown[]; origin_x: number;
  origin_y: number; origin_z: number; radius: number; speed: number;
  phase: number; state: Record<string, unknown>; last_tick: string | null;
};

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type, x-asgard-worker-secret",
};

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status, headers: { ...cors, "Content-Type": "application/json" },
  });
}

function secretMatches(expected: string, supplied: string) {
  if (expected.length !== supplied.length) return false;
  let diff = 0;
  for (let i = 0; i < expected.length; i++) diff |= expected.charCodeAt(i) ^ supplied.charCodeAt(i);
  return diff === 0;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "POST required" }, 405);

  const supplied = req.headers.get("x-asgard-worker-secret") || "";
  if (supplied.length < 32) return json({ error: "Unauthorized" }, 401);

  const url = Deno.env.get("SUPABASE_URL");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !serviceKey) return json({ error: "Worker environment is incomplete" }, 503);

  const sb = createClient(url, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  // Worker secret: Edge Function secret (optional) or the Vault-held secret checked by bot_worker_secret_ok.
  const expected = Deno.env.get("ASGARD_BOT_WORKER_SECRET");
  let authorized = !!expected && secretMatches(expected, supplied);
  if (!authorized) {
    const { data: ok } = await sb.rpc("bot_worker_secret_ok", { p_secret: supplied });
    authorized = ok === true;
  }
  if (!authorized) return json({ error: "Unauthorized" }, 401);

  // First rollout is deliberately limited to Moradon town/patrol bots and ten
  // enabled identities. This intentionally stays on the single mainline worker. Combat roles stay disabled until server-authoritative
  // mob, damage, loot, XP, PvP and inventory APIs accept bot identities safely.
  const { data, error } = await sb.from("bot_registry")
    .select("id,name,zone,channel,role,nation,race,cls,level,face,hair,sr,gear,origin_x,origin_y,origin_z,radius,speed,phase,state,last_tick")
    .eq("enabled", true)
    .eq("zone", "moradon")
    .in("role", ["town", "patrol"])
    .order("id")
    .limit(10);

  if (error) return json({ error: "Could not load bot registry", detail: error.message }, 500);
  const bots = (data || []) as Bot[];
  if (!bots.length) return json({ ok: true, active: 0, groups: 0, published: 0 });

  const now = Date.now();
  const grouped = new Map<string, Bot[]>();
  for (const bot of bots) {
    const last = bot.last_tick ? Date.parse(bot.last_tick) : now - 10_000;
    const elapsed = Math.max(1, Math.min(20, Number.isFinite(last) ? (now - last) / 1000 : 10));
    const radius = Math.max(2, Number(bot.radius) || 12);
    const speed = Math.max(0.05, Math.min(1.5, Number(bot.speed) || 0.2));
    const oldPhase = Number(bot.phase) || 0;
    const oldX = Number(bot.state?.x ?? (Number(bot.origin_x) + Math.cos(oldPhase) * radius));
    const oldZ = Number(bot.state?.z ?? (Number(bot.origin_z) + Math.sin(oldPhase) * radius));
    const nextPhase = (oldPhase + speed * elapsed / radius) % (Math.PI * 2);
    const x = Number(bot.origin_x) + Math.cos(nextPhase) * radius;
    const z = Number(bot.origin_z) + Math.sin(nextPhase) * radius;
    const vx = bot.last_tick ? (x - oldX) / elapsed : 0;
    const vz = bot.last_tick ? (z - oldZ) / elapsed : 0;
    const yaw = Math.atan2(vx, vz);
    const firstMeta = !bot.state?.announced;
    const lastMetaAt = Date.parse(String(bot.state?.meta_at || ""));
    const metaDue = firstMeta || !Number.isFinite(lastMetaAt) || now - lastMetaAt >= 15_000;
    bot.phase = nextPhase;
    bot.state = {
      ...(bot.state || {}), x, y: Number(bot.origin_y) || 0, z, yaw, vx, vz,
      tick_at: new Date(now).toISOString(), announced: true,
      meta_due: metaDue, first_meta: firstMeta,
    };
    const key = `${bot.zone}:k${bot.channel}`;
    const group = grouped.get(key) || [];
    group.push(bot);
    grouped.set(key, group);
  }

  for (const bot of bots) {
    const { error: updateError } = await sb.from("bot_registry").update({
      phase: bot.phase, state: bot.state,
      last_tick: new Date(now).toISOString(), updated_at: new Date(now).toISOString(),
    }).eq("id", bot.id);
    if (updateError) return json({ error: "Could not persist bot state", detail: updateError.message }, 500);
  }

  let published = 0;
  for (const [topic, group] of grouped) {
    const channel = sb.channel(`bolge:${topic}`, { config: { broadcast: { self: false } } });
    channel.on("broadcast", { event: "kim" }, ({ payload }) => {
      const requested = group.find((bot) => bot.id === String(payload?.h || ""));
      if (!requested) return;
      const m = {
        name: requested.name, nation: requested.nation, race: requested.race,
        face: requested.face, hair: requested.hair, sr: requested.sr,
        cls: requested.cls, level: requested.level, gear: requested.gear || [], bot: 1,
      };
      void channel.send({ type: "broadcast", event: "meta", payload: { id: requested.id, m, ilk: 0 } });
    });

    const subscribed = await new Promise<boolean>((resolve) => {
      const timeout = setTimeout(() => resolve(false), 2_500);
      channel.subscribe((status) => {
        if (status === "SUBSCRIBED") { clearTimeout(timeout); resolve(true); }
        if (status === "CHANNEL_ERROR" || status === "TIMED_OUT" || status === "CLOSED") {
          clearTimeout(timeout); resolve(false);
        }
      });
    });
    if (!subscribed) { await sb.removeChannel(channel); continue; }

    for (const bot of group) {
      const m = {
        name: bot.name, nation: bot.nation, race: bot.race, face: bot.face,
        hair: bot.hair, sr: bot.sr, cls: bot.cls, level: bot.level,
        gear: bot.gear || [], bot: 1,
      };
      let metaResult: string | null = "ok";
      if (bot.state?.meta_due) {
        metaResult = await channel.send({
          type: "broadcast", event: "meta",
          payload: { id: bot.id, m, ilk: bot.state?.first_meta ? 1 : 0 },
        });
      }
      const s = bot.state || {};
      const posResult = await channel.send({
        type: "broadcast", event: "pos",
        payload: {
          id: bot.id, s: now, x: Number(s.x), y: Number(s.y), z: Number(s.z),
          yaw: Number(s.yaw), vx: Number(s.vx) || 0, vz: Number(s.vz) || 0,
          c: Math.hypot(Number(s.vx) || 0, Number(s.vz) || 0) > 0.02 ? "walk" : "breath",
        },
      });
      if (metaResult === "ok" && posResult === "ok") published++;
      if (bot.state?.meta_due && metaResult === "ok") {
        bot.state = { ...bot.state, meta_due: false, first_meta: false, meta_at: new Date(now).toISOString() };
        const { error: stateError } = await sb.from("bot_registry").update({ state: bot.state }).eq("id", bot.id);
        if (stateError) {
          await sb.removeChannel(channel);
          return json({ error: "Could not persist bot announcement state", detail: stateError.message }, 500);
        }
      }
    }
    await sb.removeChannel(channel);
  }

  return json({ ok: true, active: bots.length, groups: grouped.size, published });
});
