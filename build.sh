#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
export MACOSX_DEPLOYMENT_TARGET=14.0
app=dist/DeskPaper.app
ext="$app/Contents/PlugIns/DeskPaperFinder.appex"
mkdir -p "$app/Contents/"{Resources,MacOS} "$ext/Contents/MacOS"
cp Resources/{Paper,PushPin,PaperClip}.png "$app/Contents/Resources/"
cp Resources/Info.plist "$app/Contents/"
cp design/icon/DeskPaper-D-Joined.icns "$app/Contents/Resources/DeskPaper.icns"
cp FinderExtension/Info.plist "$ext/Contents/"
swiftc -application-extension -parse-as-library -Xlinker -e -Xlinker _NSExtensionMain FinderExtension/Finder.swift -o "$ext/Contents/MacOS/DeskPaperFinder"
swiftc -O -whole-module-optimization -enable-bare-slash-regex Sources/*.swift -o "$app/Contents/MacOS/DeskPaper"
codesign --force --sign - --entitlements FinderExtension/Finder.entitlements "$ext"
codesign --force --sign - "$app"
codesign --verify --strict --deep "$app"
echo "Built $app"
