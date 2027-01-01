#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build
cp Resources/{Paper,PaperClip}.png .build/
./scripts/sparkle.sh
swiftc -whole-module-optimization -enable-bare-slash-regex -F .build/updater -framework Sparkle \
    -Xlinker -rpath -Xlinker @executable_path/updater Sources/{Model,Doodles,Stationery,Surface,Workspace,Paper,Inspector,Updates}.swift Tests/Checks.swift -o .build/Checks
.build/Checks "$@"
