#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build
cp Resources/{Paper,PaperClip}.png .build/
swiftc -whole-module-optimization -enable-bare-slash-regex Sources/{Model,Doodles,Stationery,Surface,Workspace,Paper,Inspector}.swift Tests/Checks.swift -o .build/Checks
.build/Checks "$@"
