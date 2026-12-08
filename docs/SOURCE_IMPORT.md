# ASGARD source import assessment

## Verified source package

The uploaded `ko-web 2.zip` archive was opened and checked locally.

- 7,668 files
- 282,957,750 bytes uncompressed (about 270 MiB)
- Main entry files: `index.html`, `launcher.html`, `oyun.html`, `envanter.html`, `magaza.html`
- Main styles: `client.css`, `panel.css`
- JavaScript: 154 files under `js/`, plus root `panel.js` and service worker `sw.js`
- Runtime library: `vendor/three.module.min.js`
- Asset inventory: `ko-manifest.json`

## Cloudflare constraint

One source asset, `assets/esya/zirh.tsv`, is 27,164,156 bytes. It exceeds the 25 MiB per-file limit encountered in the existing Pages deployment. It must be moved to Storage or split and loaded deliberately before a Pages deployment is attempted. Do not simply upload the whole extracted directory to Pages.

## Supabase inventory observed

The ASGARD project is `vjduauwcxpnlxztvjdin`, region `eu-central-1`, PostgreSQL 17.12, status `ACTIVE_HEALTHY`.

The `zones` Storage bucket is public and currently has 5,512 objects totaling 1,538,997,387 bytes (about 1.43 GiB). Object paths include zone data, NPC files and item assets. This is an existing asset store; it must be reconciled against `ko-manifest.json` before changing client URL routing.

## Supabase connection patch

The separately uploaded `ASGARD_WebKO_new_supabase_connection_patch.zip` contains 11 files. It targets the ASGARD project URL and uses a publishable browser key, not a service-role key. Its README says the patch must be applied over the security-patched WebKO package and that the new Storage objects must exist before deployment.

The patch's files differ from the base archive in the entry pages, lobby script and manifest. Use the patch as the intended connection update; do not mix old and new files arbitrarily.

## Import sequence

1. Import the patched web source to this branch without touching `main`.
2. Reconcile every manifest path against the existing `zones` bucket and identify missing objects.
3. Ensure oversized data files are served from Storage or transformed in a way the client loader supports.
4. Configure and test preview deployment manually.
5. Validate login, character creation, map rendering, NPC/item loading and mobile touch controls.
6. Only then promote a tested build to production.

## Current limitation

This repository currently contains the cloud workspace documentation and workflow only. The 7,668-file client archive has been inspected but has not been committed here; the Storage bucket is not modified by this assessment.
