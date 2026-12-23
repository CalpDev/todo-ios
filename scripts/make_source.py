#!/usr/bin/env python3
"""Write altstore.json (AltStore/SideStore source) from the values inside a built IPA."""

from datetime import datetime, timezone
import json
from pathlib import Path
import plistlib
import sys
import zipfile

RAW = "https://raw.githubusercontent.com/CalpDev/todo-ios/main"
SITE = "https://github.com/CalpDev/todo-ios"
ICON = f"{RAW}/altstore/icon.png"


def main() -> None:
    ipa, url = Path(sys.argv[1]), sys.argv[2]
    with zipfile.ZipFile(ipa) as z:
        info = plistlib.loads(z.read("Payload/Plan.app/Info.plist"))

    source = {
        "name": "Plan",
        "subtitle": "Görev ve takvim uygulaması",
        "iconURL": ICON,
        "website": SITE,
        "tintColor": "#1D69E6",
        "featuredApps": [info["CFBundleIdentifier"]],
        "apps": [
            {
                "name": "Plan",
                "bundleIdentifier": info["CFBundleIdentifier"],
                "developerName": "CalpDev",
                "subtitle": "Görev, takvim ve widget'lar",
                "localizedDescription": "Kendi sunucuna bağlanan görev ve takvim uygulaması. "
                "Widget'lar: Sıradaki Görev, Bugün, Geri Sayım. "
                "Kurarken uygulama eklentilerini (app extensions) koru.",
                "iconURL": ICON,
                "tintColor": "#1D69E6",
                "category": "utilities",
                "versions": [
                    {
                        "version": info["CFBundleShortVersionString"],
                        "buildVersion": info["CFBundleVersion"],
                        "date": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
                        "downloadURL": url,
                        "size": ipa.stat().st_size,
                        "minOSVersion": info["MinimumOSVersion"],
                    }
                ],
                # AltStore refuses the install when these differ from the IPA.
                "appPermissions": {
                    "entitlements": [],
                    "privacy": {k: v for k, v in info.items() if k.endswith("UsageDescription")},
                },
            }
        ],
        "news": [],
    }
    out = Path(__file__).resolve().parent.parent / "altstore.json"
    out.write_text(json.dumps(source, ensure_ascii=False, indent=2) + "\n", encoding="utf-8", newline="\n")
    print(out.read_text(encoding="utf-8"))


if __name__ == "__main__":
    main()
