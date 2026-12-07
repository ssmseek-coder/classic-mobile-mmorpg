import { createClient } from "https://esm.sh/@supabase/supabase-js@2.89.0";

type Bot = {
  id: string; name: string; zone: string; channel: number; role: string;
  nation: number; race: number; cls: number; level: number; face: number;
  hair: number; sr: number | null; gear: unknown[]; origin_x: number;
  origin_z: number; radius: number; speed: number; phase: number;
  state: Record<string, unknown>;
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

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "POST required" }, 405);

  const expected = Deno.env.get("ASGARD_BOT_WORKER_SECRET");
  const supplied = req.headers.get("x-asgard-worker-secret");
  if (!expected || !supplied || supplied !== expected) return json({ error: "Unauthorized" }, 401);

  const url = Deno.env.get("SUPABASE_URL");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !serviceKey) return json({ error: "Worker environment is incomplete" }, 503);

  const sb = createClient(url, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  const { data, error } = await sb.from("bot_registry")
    .select("id,name,zone,channel,role,nation,race,cls,level,face,hair,sr,gear,origin_x,origin_z,radius,speed,phase,state")
    .eq("enabled", true)
    .limit(100);

  if (error) return json({ error: "Could not load bot registry", detail: error.message }, 500);
  const bots = (data || []) as Bot[];
  if (!bots.length) return json({ ok: true, active: 0, groups: 0 });

  // A short server tick advances durable bot state even when no player or GM is online.
  const now = Date.now();
  const elapsed = 5; // cron cadence is configured for every five seconds
  const grouped = new Map<string, Bot[]>();
  for (const bot of bots) {
    // This first server phase is visual population only. Combat roles remain parked
    // until server-authoritative monster, damage, loot and XP APIs are integrated.
    const nextPhase = (Number(bot.phase) + (Number(bot.speed) * elapsed) / Math.max(4, Number(bot.radius))) % (Math.PI * 2);
    bot.phase = nextPhase;
    const x = Number(bot.origin_x) + Math.cos(nextPhase) * Number(bot.radius);
    const z = Number(bot.origin_z) + Math.sin(nextPhase) * Number(bot.radius);
    const shouldAnnounce = !bot.state?.announced;\n    const shouldRefreshMeta = shouldAnnounce || (now - Date.parse(String(bot.state?.meta_at || 0))) >= 15000;\n    bot.state = { ...(bot.state || {}), x, z, yaw: Math.atan2(-Math.sin(nextPhase), Math.cos(nextPhase)), tick_at: new Date(now).toISOString(), announced: true, ...(shouldRefreshMeta ? { meta_at: new Date(now).toISOString() } : {}) };
    const key = `${bot.zone}:k${bot.channel}`;
    const group = grouped.get(key) || [];
    group.push(bot);
    grouped.set(key, group);
  }

  const updates = bots.map((bot) => ({
    id: bot.id, phase: bot.phase, state: bot.state, last_tick: new Date(now).toISOString(),
    updated_at: new Date(now).toISOString(),
  }));
  for (const row of updates) {
    const { error: updateError } = await sb.from("bot_registry").update(row).eq("id", row.id);
    if (updateError) return json({ error: "Could not persist bot state", detail: updateError.message }, 500);
  }

  let published = 0;
  for (const [topic, group] of grouped) {
    const channel = sb.channel(`bolge:${topic}`, { config: { broadcast: { self: false } } });
    const subscribed = await new Promise<boolean>((resolve) => {
      const timeout = setTimeout(() => resolve(false), 8000);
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
      const metaResult = await channel.send({
        type: "broadcast", event: "meta", payload: { id: bot.id, m, ilk: bot.state?.announced ? 0 : 1 },
      });
      const s = bot.state || {};
      const posResult = await channel.send({
        type: "broadcast", event: "pos",
        payload: {
          id: bot.id, s: now, x: Number(s.x), y: 0, z: Number(s.z),
          yaw: Number(s.yaw), vx: 0, vz: 0, c: "walk",
        },
      });
      if (metaResult === "ok" && posResult === "ok") published++;
      if (!s.announced) {
        await sb.from("bot_registry").update({ state: { ...s, announced: true } }).eq("id", bot.id);
        bot.state = { ...s, announced: true };
      }
    }
    await sb.removeChannel(channel);
  }

  return json({ ok: true, active: bots.length, groups: grouped.size, published });
});
