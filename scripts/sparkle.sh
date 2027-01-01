#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
version=2.11.2
sha=5bf1bedbee125ed4de7fa2499969976ba5bd8e2a5bd0c2e3a6ad8757178ac528
archive="Sparkle-$version.tar.xz"
mkdir -p .build/updater
cd .build/updater
if [[ ! -f "$archive" ]] || ! echo "$sha  $archive" | shasum -a 256 -c - >/dev/null; then
    curl -fsSL --retry 3 --proto '=https' --proto-redir '=https' \
        "https://github.com/sparkle-project/Sparkle/releases/download/$version/$archive" -o "$archive.tmp"
    echo "$sha  $archive.tmp" | shasum -a 256 -c -
    mv "$archive.tmp" "$archive"
fi
tar xf "$archive" Sparkle.framework LICENSE bin/sign_update bin/generate_keys
