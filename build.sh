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

# Local development builds only need the host architecture.
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
read -ra archs <<< "${ARCHS:-$(uname -m)}"
for arch in "${archs[@]}"; do
    target="$arch-apple-macosx$MACOSX_DEPLOYMENT_TARGET"
    swiftc -target "$target" -application-extension -parse-as-library -Xlinker -e -Xlinker _NSExtensionMain FinderExtension/Finder.swift -o "$work/finder-$arch"
    swiftc -target "$target" -O -whole-module-optimization -enable-bare-slash-regex Sources/*.swift -o "$work/app-$arch"
done
lipo -create "$work"/finder-* -output "$ext/Contents/MacOS/DeskPaperFinder"
lipo -create "$work"/app-* -output "$app/Contents/MacOS/DeskPaper"
codesign --force --sign - --entitlements FinderExtension/Finder.entitlements "$ext"
codesign --force --sign - "$app"
codesign --verify --strict --deep "$app"
echo "Built $app"
