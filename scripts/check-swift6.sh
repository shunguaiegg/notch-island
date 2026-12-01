#!/bin/bash
# Swift 6 迁移验收（T003）：双架构 -swift-version 6 严格并发 typecheck。
# 迁移完成前本脚本预期失败——这是红灯，不是故障。
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

echo "→ Swift typecheck (arm64 + x86_64, -swift-version 6)"
for arch in arm64 x86_64; do
    xcrun swiftc -swift-version 6 -typecheck \
        -target "$arch-apple-macosx14.0" \
        -framework AppKit -framework SwiftUI -framework IOBluetooth \
        -framework ServiceManagement -framework Network -framework IOKit \
        -framework CryptoKit \
        Sources/*.swift
done

echo "✓ Swift 6 typecheck 通过"
