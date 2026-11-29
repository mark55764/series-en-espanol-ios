#!/usr/bin/env python3
"""Arma la fuente de SideStore/AltStore (apps.json) para la versión recién compilada."""
import json
import os
import sys
from datetime import datetime, timezone

ipa_path, out_path = sys.argv[1], sys.argv[2]
repo = os.environ.get("GITHUB_REPOSITORY", "mark55764/series-en-espanol-ios")
version = os.environ["VERSION"]
build = os.environ["BUILD"]
base = f"https://github.com/{repo}"
icon = f"https://raw.githubusercontent.com/{repo}/main/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png"

descripcion = (
    "Subtítulos y doblaje en español para los episodios de DramaBox en chino o en inglés. "
    "Escucha por el micrófono, reconoce la voz y traduce dentro del iPhone, sin grabar ni compartir la pantalla. "
    "Los subtítulos aparecen en una ventanita flotante encima de DramaBox."
)

source = {
    "name": "Series en español",
    "identifier": "io.github.mark55764.fuente",
    "subtitle": "Apps de Marcos",
    "description": descripcion,
    "sourceURL": f"{base}/releases/latest/download/apps.json",
    "website": base,
    "iconURL": icon,
    "tintColor": "#F8856E",
    "apps": [
        {
            "name": "Series en español",
            "bundleIdentifier": "io.github.mark55764.seriesenespanol",
            "developerName": "Marcos Levi",
            "subtitle": "Subtítulos y doblaje para DramaBox",
            "localizedDescription": descripcion,
            "iconURL": icon,
            "tintColor": "#F8856E",
            "category": "entertainment",
            "screenshots": [],
            "versions": [
                {
                    "version": version,
                    "buildVersion": build,
                    "date": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
                    "localizedDescription": f"Versión {version}.",
                    "downloadURL": f"{base}/releases/download/v{version}/SeriesEnEspanol.ipa",
                    "size": os.path.getsize(ipa_path),
                    "minOSVersion": "26.0",
                }
            ],
            "appPermissions": {
                "entitlements": [],
                "privacy": {
                    "NSMicrophoneUsageDescription": "Escucha el diálogo del episodio para escribir los subtítulos en español.",
                    "NSSpeechRecognitionUsageDescription": "Convierte el diálogo en texto dentro del iPhone.",
                },
            },
        }
    ],
    "news": [],
}

with open(out_path, "w", encoding="utf-8") as handle:
    json.dump(source, handle, ensure_ascii=False, indent=2)
print(json.dumps(source["apps"][0]["versions"][0], ensure_ascii=False, indent=2))
