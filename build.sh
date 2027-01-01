#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
export MACOSX_DEPLOYMENT_TARGET=14.0
out=${BUILD_DIR:-dist}
app="$out/DeskPaper.app"
ext="$app/Contents/PlugIns/DeskPaperFinder.appex"
mkdir -p "$app/Contents/"{Resources,MacOS} "$ext/Contents/MacOS"
cp Resources/{Paper,PaperClip}.png "$app/Contents/Resources/"
cp Resources/Info.plist "$app/Contents/"
cp design/icon/DeskPaper-Tulip.icns "$app/Contents/Resources/DeskPaper.icns"
cp FinderExtension/Info.plist "$ext/Contents/"
./scripts/sparkle.sh
mkdir -p "$app/Contents/Frameworks"
ditto --arch arm64 .build/updater/Sparkle.framework "$app/Contents/Frameworks/Sparkle.framework"
cp .build/updater/LICENSE "$app/Contents/Resources/Sparkle-LICENSE.txt"

target="arm64-apple-macosx$MACOSX_DEPLOYMENT_TARGET"
swiftc -target "$target" -application-extension -parse-as-library -Xlinker -e -Xlinker _NSExtensionMain FinderExtension/Finder.swift -o "$ext/Contents/MacOS/DeskPaperFinder"
swiftc -target "$target" -O -whole-module-optimization -enable-bare-slash-regex -F .build/updater -framework Sparkle \
    -Xlinker -rpath -Xlinker @executable_path/../Frameworks Sources/*.swift -o "$app/Contents/MacOS/DeskPaper"
codesign --force --sign - --entitlements FinderExtension/Finder.entitlements "$ext"
codesign --force --sign - "$app"
codesign --verify --strict --deep "$app"
echo "Built $app"
