#!/bin/bash
# 静态检查与双架构 typecheck：TASKS 中 AC1/AC2 的可执行验收入口。
# 与 CI 的 lint/typecheck 步骤保持一致；不构建 App、不触碰运行中的进程。
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

echo "→ 脚本与资源语法检查"
bash -n build.sh
bash -n scripts/make_dmg.sh
perl -c Resources/mediaremote-mini.pl >/dev/null
plutil -lint Resources/Info.plist >/dev/null

echo "→ Swift typecheck (arm64 + x86_64, -swift-version 5)"
for arch in arm64 x86_64; do
    xcrun swiftc -swift-version 5 -typecheck \
        -target "$arch-apple-macosx14.0" \
        -framework AppKit -framework SwiftUI -framework IOBluetooth \
        -framework ServiceManagement -framework Network -framework IOKit \
        -framework CryptoKit \
        Sources/*.swift
done

echo "→ 单元测试 (IslandCore)"
bash scripts/test.sh

echo "✓ check 通过"
