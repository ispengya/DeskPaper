#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
read_info() { plutil -extract "$1" raw Resources/Info.plist; }
version=$(read_info CFBundleShortVersionString)
build=$(read_info CFBundleVersion)
bundle=$(read_info CFBundleIdentifier)
package="DeskPaper-$version-arm64.dmg"
signer=.build/updater/bin/sign_update
if [[ -n ${SPARKLE_PRIVATE_KEY:-} ]]; then
    private_key=$SPARKLE_PRIVATE_KEY
    unset SPARKLE_PRIVATE_KEY
    sign() { printf '%s' "$private_key" | "$signer" --ed-key-file - "$@"; }
elif [[ ${GITHUB_ACTIONS:-} == true ]]; then
    echo 'Set the SPARKLE_PRIVATE_KEY Actions secret before tagging a release.' >&2
    exit 1
else
    sign() { "$signer" --account "$bundle" "$@"; }
fi
signature=$(sign -p "dist/$package")
# Verify against the key embedded in the app, not just the signing key.
swift scripts/verify-update.swift "dist/$package" "$signature" "$(read_info SUPublicEDKey)"
cat > dist/appcast.xml <<EOF
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>DeskPaper</title>
    <sparkle:bundleIdentifier>$bundle</sparkle:bundleIdentifier>
    <item>
      <title>DeskPaper $version</title>
      <sparkle:version>$build</sparkle:version>
      <sparkle:shortVersionString>$version</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>$(read_info LSMinimumSystemVersion)</sparkle:minimumSystemVersion>
      <description><![CDATA[$(cat Resources/ReleaseNotes.txt)]]></description>
      <enclosure url="https://github.com/ispengya/DeskPaper/releases/download/v$version/$package"
        length="$(stat -f%z "dist/$package")" type="application/octet-stream" sparkle:edSignature="$signature"/>
    </item>
  </channel>
</rss>
EOF
sign dist/appcast.xml
sign --verify dist/appcast.xml
