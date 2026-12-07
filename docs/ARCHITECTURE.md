# ASGARD architecture

## Target topology

```text
iPad / iPhone / Desktop browser
              |
              v
       Cloudflare Pages
       web client / launcher
              |
        HTTPS API calls
              |
              v
        Supabase services
   Auth / Postgres / Storage
```

## Responsibilities

### GitHub
- Canonical source history
- Reviewable changes and rollback points
- GitHub Actions preview deployment

### Cloudflare Pages
- Serves the static browser client
- Preview deployments are used for testing
- Production is promoted only after validation

### Supabase
- PostgreSQL is the persistent data store
- Auth handles supported authentication flows
- Storage holds large binary game assets and downloadable bundles

## Security boundaries

- Never ship a Postgres connection string or Supabase service-role key to the browser.
- Use the publishable/anon client key only with correctly configured Row Level Security.
- Validate game-critical actions on trusted server-side code: inventory ownership, trades, currency, upgrades, combat outcomes and rewards.
- Do not trust client-submitted movement, damage, drop or economy results.
- Keep secrets in provider secret stores / GitHub Actions secrets, not in source files.

## Asset delivery

Keep a versioned manifest that maps logical asset names to storage object paths, sizes and hashes. Download only required bundles and cache immutable versioned objects. Avoid committing the full asset archive to GitHub.

## Safe release path

1. Commit source to `asgard-cloud`.
2. GitHub Actions deploys a Cloudflare Pages preview.
3. Test the preview on desktop, iPad and phone.
4. Verify authentication, character creation, map rendering, asset downloads and touch controls.
5. Promote to production separately after explicit validation.
