#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build
cp Resources/{Paper,PushPin,PaperClip}.png .build/
swiftc -whole-module-optimization -enable-bare-slash-regex Sources/{Model,Doodles,Surface,Board,Workspace,Paper,Inspector}.swift Tests/Checks.swift -o .build/Checks
.build/Checks
