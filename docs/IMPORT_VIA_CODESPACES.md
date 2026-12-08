# Importing the WebKO client in GitHub Codespaces

The full client ZIP is too large to commit through the GitHub file editor. Use Codespaces to upload the two source archives and assemble them in the repository. This works from a browser, including iPad Safari.

## Files to upload

Upload these two files to the repository root in the `asgard-cloud` branch:

1. `ASGARD_WEBKO_CACHE_FIX.zip` — the latest full client package with the cache fix
2. `ASGARD_WebKO_new_supabase_connection_patch.zip` — the connection patch for the ASGARD Supabase project

The patch's own README says it must be overlaid on the security-patched WebKO package. Do not substitute the older raw `ko-web 2.zip` archive without reviewing the security changes first.

## Run the importer

Open the repository in GitHub Codespaces, then run:

```bash
python scripts/import_webko_source.py \
  --base ASGARD_WEBKO_CACHE_FIX.zip \
  --patch ASGARD_WebKO_new_supabase_connection_patch.zip \\
  --replace-existing
```

The script:
- validates both ZIP files before extraction;
- rejects unsafe paths and corrupt archives;
- overlays the new Supabase connection patch on the base client;
- checks for required web entry points;
- writes `web/ASGARD_IMPORT_REPORT.json` with file counts, sizes and SHA-256 hashes;
- preserves an existing `web/` directory as a backup if replacement is explicitly requested.

It does not deploy to Cloudflare and does not change Supabase.

## After import

Inspect `web/ASGARD_IMPORT_REPORT.json`. The original source contains a 27,164,156-byte `assets/esya/zirh.tsv`, which exceeds the 25 MiB Cloudflare Pages per-file limit. The deployment workflow is intentionally manual and must not be run until this file and any other oversized assets are handled.

Keep both uploaded ZIP archives out of Git history. They are ignored by `.gitignore`.
