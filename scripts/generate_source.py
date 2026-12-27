#!/usr/bin/env python3
"""Generate an AltStore / SideStore compatible source.json for OffTube."""
import datetime
import json
import os
import plistlib
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
IPA = ROOT / "Build" / "OffTube.ipa"
OUT = ROOT / "Build" / "source.json"

REPO = os.environ.get("GITHUB_REPOSITORY", "Mateooo93/offtube-ios-swift")
RUN_NUMBER = os.environ.get("GITHUB_RUN_NUMBER", "1")
COMMIT_MSG = os.environ.get("OFFTUBE_CHANGELOG", "Latest build").strip()

with zipfile.ZipFile(IPA) as zf:
    info = plistlib.loads(zf.read("Payload/OffTube.app/Info.plist"))

version = str(info.get("CFBundleShortVersionString") or "2.1.0")
bundle_id = str(info.get("CFBundleIdentifier") or "dev.mateo.offtube")
min_os = str(info.get("MinimumOSVersion") or "16.0")
size = IPA.stat().st_size
date_iso = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")

source = {
    "name": "OffTube",
    "subtitle": "Offline YouTube for iPhone",
    "description": "Personal auto-updated SideStore/AltStore feed for OffTube SwiftUI.",
    "identifier": f"{bundle_id}.source",
    "iconURL": f"https://raw.githubusercontent.com/{REPO}/main/App/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png",
    "apps": [
        {
            "name": "OffTube",
            "bundleIdentifier": bundle_id,
            "developerName": "Mateo",
            "subtitle": "Offline YouTube player & downloader",
            "localizedDescription": (
                "Native SwiftUI offline YouTube vault with playlists, background playback, "
                "audio language selector, and live in-app yt-dlp updates."
            ),
            "iconURL": f"https://raw.githubusercontent.com/{REPO}/main/App/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png",
            "tintColor": "FF0033",
            "category": "entertainment",
            "versions": [
                {
                    "version": version,
                    "buildVersion": str(RUN_NUMBER),
                    "date": date_iso,
                    "localizedDescription": COMMIT_MSG[:400],
                    "downloadURL": f"https://github.com/{REPO}/releases/download/latest/OffTube.ipa",
                    "size": size,
                    "minOSVersion": min_os,
                }
            ],
            "appPermissions": {},
        }
    ],
    "news": [],
}

OUT.write_text(json.dumps(source, indent=2) + "\n", encoding="utf-8")
print(f"Wrote {OUT} for v{version} (build {RUN_NUMBER}, {size:,} bytes)")
