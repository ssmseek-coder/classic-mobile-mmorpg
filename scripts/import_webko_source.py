#!/usr/bin/env python3
"""Safely assemble the ASGARD WebKO client from its source and connection patch.

Run from the repository root in GitHub Codespaces:
  python scripts/import_webko_source.py \
    --base ASGARD_WEBKO_CACHE_FIX.zip \
    --patch ASGARD_WebKO_new_supabase_connection_patch.zip

The script does not deploy anything and never edits Supabase.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import shutil
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[1]
EXPECTED = ("index.html", "launcher.html", "oyun.html", "js/config.js", "ko-manifest.json")
PAGES_FILE_LIMIT = 25 * 1024 * 1024


def safe_extract(archive: Path, destination: Path) -> int:
    count = 0
    with zipfile.ZipFile(archive) as zf:
        bad = zf.testzip()
        if bad:
            raise RuntimeError(f"ZIP integrity check failed at: {bad}")
        for info in zf.infolist():
            if info.is_dir():
                continue
            raw = info.filename.replace("\\", "/")
            rel = PurePosixPath(raw)
            if rel.is_absolute() or not rel.parts or any(p in ("", ".", "..") for p in rel.parts):
                raise RuntimeError(f"Unsafe archive path: {info.filename}")
            target = destination.joinpath(*rel.parts)
            target.parent.mkdir(parents=True, exist_ok=True)
            with zf.open(info, "r") as src, target.open("wb") as dst:
                shutil.copyfileobj(src, dst)
            count += 1
    return count


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--base", required=True, help="Security/cache-patched WebKO client ZIP")
    ap.add_argument("--patch", required=True, help="ASGARD new-Supabase connection patch ZIP")
    ap.add_argument("--output", default="web", help="Output directory (default: web)")
    ap.add_argument("--replace-existing", action="store_true", help="Replace an existing output directory")
    args = ap.parse_args()

    base = (ROOT / args.base).resolve()
    patch = (ROOT / args.patch).resolve()
    output = (ROOT / args.output).resolve()
    for p in (base, patch):
        if not p.is_file():
            raise SystemExit(f"File not found: {p}")
    if output.exists() and not args.replace_existing:
        raise SystemExit(f"Output already exists: {output}. Use --replace-existing after checking it.")

    output.parent.mkdir(parents=True, exist_ok=True)
    temp = Path(tempfile.mkdtemp(prefix="asgard-web-import-", dir=output.parent))
    try:
        base_count = safe_extract(base, temp)
        patch_count = safe_extract(patch, temp)  # patch intentionally overlays base files
        missing = [name for name in EXPECTED if not (temp / name).is_file()]
        if missing:
            raise RuntimeError("Base + patch is missing required files: " + ", ".join(missing))

        files = [p for p in temp.rglob("*") if p.is_file()]
        oversized = [(p.relative_to(temp).as_posix(), p.stat().st_size)
                     for p in files if p.stat().st_size > PAGES_FILE_LIMIT]
        manifest = {
            "base_archive": base.name,
            "patch_archive": patch.name,
            "base_files_extracted": base_count,
            "patch_files_overlaid": patch_count,
            "total_files": len(files),
            "total_bytes": sum(p.stat().st_size for p in files),
            "pages_over_25_mib": [
                {"path": name, "size_bytes": size} for name, size in oversized
            ],
            "sha256": {
                name: hashlib.sha256((temp / name).read_bytes()).hexdigest()
                for name in EXPECTED
            },
            "note": "Import only; no Cloudflare deployment or Supabase mutation was performed."
        }
        (temp / "ASGARD_IMPORT_REPORT.json").write_text(
            json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
        )

        backup = None
        if output.exists():
            backup = output.with_name(output.name + ".before-import")
            if backup.exists():
                raise RuntimeError(f"Backup path already exists: {backup}")
            output.rename(backup)
        temp.rename(output)
        print(json.dumps(manifest, ensure_ascii=False, indent=2))
        if oversized:
            print("\nWARNING: At least one file exceeds Cloudflare Pages' 25 MiB per-file limit.")
            print("Do not run the deployment workflow until those assets are moved or handled.")
        if backup:
            print(f"Previous output preserved at: {backup}")
        return 0
    except Exception:
        shutil.rmtree(temp, ignore_errors=True)
        raise


if __name__ == "__main__":
    raise SystemExit(main())
