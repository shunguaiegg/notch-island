#!/bin/bash
# 零依赖单元测试：编译 IslandCore + 测试入口并运行（不引入 XCTest/SwiftPM）。
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

BIN="$(mktemp "${TMPDIR:-/tmp}/island-tests.XXXXXX")"
trap 'rm -f "$BIN"' EXIT

xcrun swiftc -parse-as-library -O \
    Sources/IslandCore.swift \
    Sources/Tests/IslandCoreTests.swift \
    -o "$BIN"

"$BIN"
