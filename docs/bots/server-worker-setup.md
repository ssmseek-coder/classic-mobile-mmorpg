# ASGARD server bot worker — staged rollout

## What this adds

- A private `bot_registry` table for bot identities, zone/channel, appearance and durable patrol state.
- A server-only Supabase Edge Function (`asgard-bot-tick`) that advances bot patrol state and broadcasts compatible `meta` / `pos` messages.
- The worker is invoked by a scheduler, not by a GM browser. It therefore continues ticking when all game clients are offline.
- The first phase deliberately supports visual town/patrol bots only. The `farm`, `pk`, and `priest` roles are registry values but do not perform combat until the server-authoritative combat, monster, loot, XP and inventory contracts are integrated.

## Safety

- No bot rows are inserted into `characters`; no fake Auth users are created.
- The registry has RLS enabled and denies `anon` and `authenticated`; only the server service role can access it.
- The worker requires a separate `ASGARD_BOT_WORKER_SECRET` request header.
- Never put the service-role key or worker secret in `web/`.
- Keep this on a feature branch and apply the migration to a dedicated test project first. Do not apply it to the live ASGARD database without explicit production rollout approval.

## Deploy and schedule in a test project

1. Apply `supabase/migrations/20261208000100_create_bot_registry.sql` to the dedicated test database.
2. Deploy `supabase/functions/asgard-bot-tick/index.ts` with JWT verification enabled or disabled only after configuring the function's own secret check. For the Vault/pg_net scheduler below, set function JWT verification to false and rely on the high-entropy `ASGARD_BOT_WORKER_SECRET` header check. Do not expose that secret.
3. Set the Edge Function secret `ASGARD_BOT_WORKER_SECRET` to a long random value.
4. Store the same secret in Supabase Vault, together with the project URL:
   ```sql
   select vault.create_secret('https://YOUR-TEST-PROJECT.supabase.co', 'asgard_bot_project_url');
   select vault.create_secret('YOUR_LONG_RANDOM_SECRET', 'asgard_bot_worker_secret');
   ```
5. Enable `pg_net` if it is not already enabled. Schedule a ten-second tick:
   ```sql
   select cron.schedule(
     'asgard-bot-tick',
     '10 seconds',
     $$
     select net.http_post(
       url := (select decrypted_secret from vault.decrypted_secrets where name = 'asgard_bot_project_url')
         || '/functions/v1/asgard-bot-tick',
       headers := jsonb_build_object(
         'Content-Type', 'application/json',
         'x-asgard-worker-secret',
         (select decrypted_secret from vault.decrypted_secrets where name = 'asgard_bot_worker_secret')
       ),
       body := '{}'::jsonb,
       timeout_milliseconds := 10000
     );
     $$
   );
   ```
6. Add a small set of `enabled = true` Moradon bot rows to the test registry. Start with 5, one channel, and verified map-safe coordinates.
7. Confirm `cron.job_run_details`, Edge Function logs, Realtime delivery on two clients, and client frame time before increasing population.

## Current limitations / verification gates

- This commit only stages source and migration files. It does not deploy the function, alter any Supabase project, create bot rows, or schedule a live job.
- The worker broadcasts the existing player protocol but must be verified against the actual Realtime channel authorization configuration in the test project.
- The current worker uses a simple circular patrol and flat Y=0. Terrain-aware pathing and collision avoidance are a later refinement.
- No combat, drops, XP, item movement, merchant behavior or PK damage is enabled.
- The ten-second schedule is a target cadence; actual scheduling latency and function execution limits must be measured in the test project.
