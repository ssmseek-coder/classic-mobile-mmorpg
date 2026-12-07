# ASGARD — Cloud Development Workspace

ASGARD is a browser-based, mobile-friendly MMORPG project. This repository's `asgard-cloud` branch is the isolated cloud workspace. The existing `main` branch is preserved and has not been modified.

## Project status

- The ASGARD WebKO source archive has been inspected: 7,668 files, approximately 283 MB uncompressed.
- The Supabase ASGARD project is active and healthy.
- The public Storage bucket `zones` currently contains 5,512 objects totaling approximately 1.54 GB.
- The actual client source has not yet been imported into this repository. The `web/` directory is not yet a deployable game build.
- Deployment is intentionally manual until the full client and asset routing are verified.

## Architecture

| Layer | Service | Responsibility |
|---|---|---|
| Source control | GitHub | Source history and cloud development |
| Web client | Cloudflare Pages | Launcher and browser client |
| Database / API | Supabase | Auth, PostgreSQL and application API |
| Large game assets | Supabase Storage | Zone, NPC, item and other binary assets |

## Repository layout

- `web/` — target location for the browser client
- `docs/` — architecture, setup and source import notes
- `.github/workflows/` — controlled deployment workflow

## Safety rules

1. Keep production Cloudflare deployment and Supabase data unchanged while importing and validating source.
2. Keep privileged credentials out of browser code and Git history.
3. Keep large binary assets in object storage; do not deploy files exceeding Cloudflare Pages per-file limits.
4. Verify launcher, login, character creation, zone loading, NPC/item assets and touch controls before production release.
5. Use the project's existing KO-inspired design decisions as the game rules baseline.

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md), [docs/SETUP.md](docs/SETUP.md), and [docs/SOURCE_IMPORT.md](docs/SOURCE_IMPORT.md).
