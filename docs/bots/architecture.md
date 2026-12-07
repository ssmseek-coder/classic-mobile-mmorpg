# ASGARD Player Bot Architecture

## Goal

Add server-operated, player-shaped NPCs to ASGARD for world population and controlled load testing. Bots must be visible to every client in the same zone/channel and must not be represented as ordinary authenticated human accounts.

## Findings from the current client

- `web/js/boot.js` creates the Supabase client, resolves an authenticated session, loads a row from `characters`, and hands the selected character to `main.js`.
- `web/js/main.js` creates the local avatar and remote-avatar map. Remote avatars are built by `makeAvatar()` and animated from position snapshots.
- `web/js/net.js` uses the Realtime broadcast topic `bolge:<zone>:k<channel>`. It currently exchanges:
  - `meta`: name, nation, race, class, level, gear and appearance metadata
  - `pos`: position, yaw, velocity and movement animation
  - `anim`, `hp`, `chat`, `fx` and other gameplay events
- The client publishes position snapshots at up to 10 Hz while moving and 1 Hz while idle. Remote players are interpolated from a short snapshot buffer.
- The source comment in `net.js` explicitly says position is currently client-announced; server-side anti-cheat/authority is a later stage.
- `web/js/npcs.js` loads placed NPCs from `npc_placements` and creates static world NPCs. It is not a player AI or a player-session system.
- Player visuals use the same character rig pipeline (`loadCharacterMeta()`, `createCharacter()`) as ordinary characters.

## Design constraints

1. Bots are controlled by a server-side worker/service, not by a player's browser tab.
2. Never create fake human accounts or write bot rows into the live `characters` table.
3. Never expose a Supabase service-role key in `web/` or any client bundle.
4. Do not change production Supabase data, SQL schema, or deploy a worker as part of the client-only implementation.
5. Bot IDs must be a distinct string namespace (for example `bot:<stable-id>`) so they cannot collide with numeric character IDs.
6. Bot movement must be rate-limited and zone/channel scoped. Idle bots should not broadcast at movement frequency.
7. The first load test must be opt-in, bounded, and isolated to a dedicated test zone/channel or a non-production Supabase project.
8. Until server-authoritative combat exists, bots may simulate walking/idle/turning and broadcast player-like animation/metadata, but must not claim to perform authoritative PvE/PvP damage, loot, XP, or item transactions.

## Current prototype status

A limited GM-hosted visual demo now exists in `web/js/bot-demo.js`:
- It activates only in Moradon for a GM when the URL includes `?botdemo=1` through `?botdemo=10`.
- The GM's browser publishes synthetic `meta`, `pos`, and `bye` broadcasts through the existing zone/channel Realtime topic.
- IDs use the `bot:<host-character-id>:<index>` namespace; no bot account or `characters` row is created.
- Bots patrol a small radius around the GM's current spawn position and reuse the existing remote-player rendering/interpolation.
- They are visual-only. Clicking a bot selects its target panel but does not invoke combat, trade, or player RPC actions.
- If the GM host disconnects unexpectedly, other clients stop receiving bot snapshots and the existing quiet-player timeout removes the visible actors.

This is a controlled visual prototype, not production population. The separate server-worker foundation is now staged in `supabase/functions/asgard-bot-tick/` and `supabase/migrations/20261208000100_create_bot_registry.sql`; it is not deployed or scheduled yet.

## Proposed phases

### Phase 0 — safe foundation
- Keep bot implementation on the `asgard-player-bots` feature branch.
- Keep the GM-hosted visual demo opt-in and isolated to Moradon.
- Add a bot protocol and configuration document.
- Inventory existing Realtime payload expectations and all code paths that assume remote IDs are numeric.
- Do not touch production database or deploy anything.

### Phase 1 — visible population prototype
- [Staged] Add a server-only Edge Function publisher for the existing zone/channel broadcast topic.
- [Staged] Add a private bot registry with stable `bot:` IDs and durable patrol state.
- [Staged] Publish compatible `meta` and `pos` events; the worker advances state on a scheduler tick even when no clients are online.
- [Pending test] Verify broadcast delivery, interpolation, map-safe spawn points and worker cadence in a dedicated test project.
- [Pending] Add deterministic waypoint navigation, zone allowlists, admin controls and bot chat rate limits.

### Phase 2 — load-test controls
- Add configurable bot counts (start with 5, 10, 25; increase only after measuring).
- Add staggered joins, randomized movement cadence, and bounded patrol routes.
- Record active bots, broadcasts/sec, worker CPU/memory, Realtime errors, client FPS and frame-time percentiles.
- Compare baseline with each bot-count step; stop automatically on configured error/latency thresholds.

### Phase 3 — gameplay AI
- Integrate with existing monster spawn/AI and combat RPCs only after their server-side contracts and authorization rules are inspected.
- Add class-specific skills, pot use, aggro/retreat, group behavior, Priest support and PvP decisions.
- Validate damage, death, drops, XP and inventory changes on the server. Do not implement these as client-trusted broadcasts.

## Open implementation checks

- Inspect `web/js/net.js` remote metadata validation and every consumer of remote IDs before emitting synthetic IDs.
- Inspect the database migrations/functions for combat, monster state, drops, character sessions and zone access before implementing gameplay.
- Verify whether Realtime broadcast topics accept a server worker using the project's supported server credentials and what channel authorization applies.
- Confirm a dedicated non-production test environment and its secrets before running load tests.

## Acceptance criteria

- A bot appears consistently on multiple clients in the same zone/channel.
- Movement is smooth through the existing interpolation path and stops cleanly when the worker shuts down.
- Bots never appear as authenticated human accounts or modify human character rows.
- Production data and production deployment remain untouched.
- Load tests report client FPS/frame time and server/Realtime resource metrics for each bot-count step.
