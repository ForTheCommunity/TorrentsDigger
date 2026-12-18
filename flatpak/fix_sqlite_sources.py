#!/usr/bin/env python3
"""Sync sqlite3 >= 3.9.x native library entries in generated/sources/pubspec.json.

flatpak-flutter v0.15.0 emits an outdated sqlite3-3.3.1 binary and assets.dart patch.
sqlite3 >= 3.9.x uses a deterministic download-<sha8> folder and verifies SHA-256
against lib/src/hook/asset_hashes.dart, so this script replaces those entries with the
exact hashes matching the version locked in ../pubspec.lock.
"""

import glob
import json
import os
from pathlib import Path
import re
import shutil
import sys

ARCH_FILES = {
    "x86_64": "libsqlite3.x64.linux.so",
    "aarch64": "libsqlite3.arm64.linux.so",
}


def main() -> None:
    flatpak_dir = Path(__file__).resolve().parent
    lock_path = flatpak_dir.parent / "pubspec.lock"
    lock_text = lock_path.read_text(encoding="utf-8")

    match = re.search(
        r'(?m)^  sqlite3:\n(?:    .*\n)*?    version: "([^"]+)"', lock_text
    )
    if not match:
        print("sqlite3 not found in pubspec.lock; skipping.")
        return
    version = match.group(1)

    pub_cache = os.environ.get("PUB_CACHE", os.path.expanduser("~/.pub-cache"))
    candidates = [
        Path(pub_cache) / "hosted/pub.dev" / f"sqlite3-{version}" / "lib/src/hook/asset_hashes.dart",
        *(
            Path(p)
            for p in glob.glob(
                str(
                    flatpak_dir
                    / ".flatpak-builder/build/torrentsdigger-*/.pub-cache/hosted/pub.dev"
                    / f"sqlite3-{version}/lib/src/hook/asset_hashes.dart"
                )
            )
        ),
    ]
    hashes_file = next((p for p in candidates if p.is_file()), None)
    if not hashes_file:
        print(
            f"asset_hashes.dart not found for sqlite3-{version}; "
            "run 'flutter pub get' or skip if < 3.9."
        )
        return

    text = hashes_file.read_text(encoding="utf-8")
    tag_match = re.search(r"releaseTag\s*=\s*'([^']+)'", text)
    if not tag_match:
        sys.exit(f"Could not parse releaseTag from {hashes_file}")
    tag = tag_match.group(1)

    hashes: dict[str, tuple[str, str]] = {}
    for arch, fname in ARCH_FILES.items():
        hm = re.search(rf"'{re.escape(fname)}'\s*:\s*'([0-9a-f]{{64}})'", text)
        if not hm:
            sys.exit(f"Could not find sha256 for {fname} in {hashes_file}")
        hashes[arch] = (fname, hm.group(1))

    pubspec_path = flatpak_dir / "generated/sources/pubspec.json"
    entries = json.loads(pubspec_path.read_text(encoding="utf-8"))

    out = []
    updated = 0
    for entry in entries:
        if (
            entry.get("type") == "patch"
            and "generated/patches/sqlite3" in entry.get("path", "")
        ):
            continue
        url = entry.get("url", "")
        arches = entry.get("only-arches", [])
        if (
            entry.get("type") == "file"
            and "simolus3/sqlite3.dart/releases/download/" in url
            and len(arches) == 1
            and arches[0] in hashes
        ):
            fname, sha = hashes[arches[0]]
            entry["url"] = (
                f"https://github.com/simolus3/sqlite3.dart/releases/download/{tag}/{fname}"
            )
            entry["sha256"] = sha
            entry["dest"] = (
                f"./.dart_tool/hooks_runner/shared/sqlite3/build/download-{sha[:8]}"
            )
            entry["dest-filename"] = "libsqlite3.so"
            updated += 1
        out.append(entry)

    pubspec_path.write_text(json.dumps(out, indent=4) + "\n", encoding="utf-8")
    shutil.rmtree(flatpak_dir / "generated/patches/sqlite3", ignore_errors=True)
    print(f"Synced {updated} sqlite3 entries in {pubspec_path.name} to {tag}.")


if __name__ == "__main__":
    main()
