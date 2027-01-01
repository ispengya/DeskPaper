#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)
if [[ ${GITHUB_REF_TYPE:-} == tag && $GITHUB_REF_NAME != "v$version" ]]; then
    echo "Tag must match application version v$version" >&2
    exit 1
fi
work=$(mktemp -d)
mounted=false
cleanup() {
    if $mounted; then hdiutil detach "$work/mounted" || return 1; fi
    rm -rf "$work"
}
trap cleanup EXIT
mkdir -p dist "$work/source"
ARCHS="arm64 x86_64" BUILD_DIR="$work/source" ./build.sh
ln -s /Applications "$work/source/Applications"
name="DeskPaper-$version-universal.dmg"
hdiutil create -fs HFS+ -volname DeskPaper -srcfolder "$work/source" -format UDZO "$work/$name"
hdiutil verify "$work/$name"
hdiutil attach -readonly -nobrowse -mountpoint "$work/mounted" "$work/$name"
mounted=true
app="$work/mounted/DeskPaper.app"
test "$(readlink "$work/mounted/Applications")" = /Applications
codesign --verify --strict --deep "$app"
for binary in "$app/Contents/MacOS/DeskPaper" "$app/Contents/PlugIns/DeskPaperFinder.appex/Contents/MacOS/DeskPaperFinder"; do
    architectures=" $(lipo -archs "$binary") "
    [[ "$architectures" == *" arm64 "* && "$architectures" == *" x86_64 "* ]] || exit 1
done
hdiutil detach "$work/mounted"
mounted=false
mv "$work/$name" dist/
(cd dist && shasum -a 256 "$name" > "$name.sha256")
