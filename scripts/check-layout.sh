#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/layout
swiftc Sources/MouseSleepGuard/SettingsView.swift Tests/PopoverLayout/main.swift -o .build/layout/check
.build/layout/check
