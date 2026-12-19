#!/usr/bin/env python3
"""Обновляет sidestore.json (AltStore / SideStore v2 source) новой версией IPA."""

from __future__ import annotations

import argparse
import json
from datetime import datetime, timezone
from pathlib import Path

REPO = "oshinono/my-best-godot-game"
RAW_BASE = f"https://raw.githubusercontent.com/{REPO}/main"
BUNDLE_ID = "com.oshinoko.mygame"
MAX_VERSIONS = 10


def _default_source() -> dict:
    return {
        "name": "Sweetie Cat's Cafe",
        "identifier": "com.oshinoko.mygame.source",
        "subtitle": "Cozy cat café merge game — direct iOS builds",
        "description": "Automatic iOS builds of Sweetie Cat's Cafe published from GitHub Releases for SideStore / AltStore.",
        "iconURL": f"{RAW_BASE}/assets/icons/icon_1024.png",
        "headerURL": f"{RAW_BASE}/assets/backgrounds/loading_bg.png",
        "website": f"https://github.com/{REPO}",
        "tintColor": "#E8A838",
        "featuredApps": [BUNDLE_ID],
        "apps": [
            {
                "name": "Cat's Cafe",
                "bundleIdentifier": BUNDLE_ID,
                "developerName": "oshinono",
                "subtitle": "Cozy cat café merge game",
                "localizedDescription": (
                    "Merge coffee, pastries, and flowers, serve cat guests, "
                    "decorate your isometric café, and hang out with 13 AI-driven cats."
                ),
                "iconURL": f"{RAW_BASE}/assets/icons/icon_1024.png",
                "tintColor": "#E8A838",
                "category": "games",
                "screenshotURLs": [
                    f"{RAW_BASE}/assets/backgrounds/main_cafe_scene.png",
                ],
                "appPermissions": {
                    "entitlements": [],
                    "privacy": {},
                },
                "versions": [],
            }
        ],
        "news": [],
    }


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--source", default="sidestore.json")
    parser.add_argument("--version", required=True)
    parser.add_argument("--build-version", required=True)
    parser.add_argument("--download-url", required=True)
    parser.add_argument("--size", type=int, required=True)
    parser.add_argument("--date", default="")
    parser.add_argument("--notes", default="")
    parser.add_argument("--min-os", default="15.0")
    args = parser.parse_args()

    path = Path(args.source)
    if path.exists():
        data = json.loads(path.read_text(encoding="utf-8"))
    else:
        data = _default_source()

    iso_date = args.date or datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    notes = args.notes.strip() or f"iOS build {args.version} ({args.build_version})"

    app = None
    for candidate in data.get("apps", []):
        if candidate.get("bundleIdentifier") == BUNDLE_ID:
            app = candidate
            break
    if app is None:
        app = _default_source()["apps"][0]
        data.setdefault("apps", []).insert(0, app)

    entry = {
        "version": args.version,
        "buildVersion": str(args.build_version),
        "date": iso_date,
        "localizedDescription": notes,
        "downloadURL": args.download_url,
        "size": args.size,
        "minOSVersion": args.min_os,
    }

    existing = [
        v for v in app.get("versions", [])
        if not (
            v.get("version") == entry["version"]
            and str(v.get("buildVersion", "")) == entry["buildVersion"]
        )
    ]
    app["versions"] = [entry, *existing][:MAX_VERSIONS]

    # Дублируем поля на корне app для совместимости со старыми версиями SideStore/AltStore.
    app["version"] = entry["version"]
    app["versionDate"] = entry["date"]
    app["versionDescription"] = entry["localizedDescription"]
    app["downloadURL"] = entry["downloadURL"]
    app["size"] = entry["size"]

    path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"[sidestore] updated {path}: v{entry['version']} (build {entry['buildVersion']}), {entry['size']} bytes")


if __name__ == "__main__":
    main()
