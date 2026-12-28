#!/usr/bin/env bash
# 「[Opus 5.6] Builds main.swift with the widget's own files and runs it. No simulated phone is asked for.」
set -euo pipefail
cd "$(dirname "$0")"
made=$(mktemp -d)
trap 'rm -rf "$made"' EXIT
native=()
[ "$(sysctl -n hw.optional.arm64 2> /dev/null || echo 0)" != 1 ] || native=(arch -arm64)
# 「[Opus 5.6] UsageRead.swift imports SacredError, and what it uses of it is stood in for in main.swift.」
echo "public enum Nothing {}" > "$made/SacredError.swift"
${native[@]+"${native[@]}"} swiftc -emit-module -parse-as-library -module-name SacredError -o "$made/SacredError.swiftmodule" "$made/SacredError.swift"
${native[@]+"${native[@]}"} swiftc -swift-version 5 -I "$made" -module-name presses -o "$made/presses" \
  main.swift ../../usage-widget/UsageRead.swift ../../usage-widget/UsageDrawn.swift
"$made/presses"
