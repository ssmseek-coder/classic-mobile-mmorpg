# Cloud workspace setup

## 1. Repository

Use the `asgard-cloud` branch for ASGARD work. The original `main` branch is preserved as-is.

## 2. Cloudflare Pages

The existing Pages project is named `asgard`. The workflow deploys the `web/` directory as a preview for branch `asgard-cloud`.

Create a Cloudflare API token restricted to the required Pages deployment permissions and add it to GitHub:

- Repository Settings → Secrets and variables → Actions → New repository secret
- `CLOUDFLARE_API_TOKEN`
- `CLOUDFLARE_ACCOUNT_ID`

Do not paste token values into chat or commit them to the repository.

## 3. Supabase

Use the existing ASGARD Supabase project for database and Storage services. Keep the project URL and publishable key in the web client's public runtime configuration only where needed. Never expose the service-role key or database password.

Database changes should be committed as ordered SQL migrations under a dedicated migrations directory once the current schema has been inspected and reconciled.

## 4. Importing the actual client

The current `web/README.md` is only a placeholder. Import the verified ASGARD browser client source into `web/`, preserving relative asset paths and entry points. Keep large assets in Storage and reference them through a manifest.

## 5. Verification checklist

- [ ] Preview deployment completes successfully
- [ ] Launcher opens on desktop and mobile Safari
- [ ] Authentication works
- [ ] Character creation works
- [ ] Map and character assets load
- [ ] Touch joystick and gestures work
- [ ] No secrets appear in downloaded browser assets
- [ ] Production remains unchanged until preview passes
