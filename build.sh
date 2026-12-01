#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_NAME="${APP_NAME:-灵动岛}"
EXECUTABLE="DynamicIsland"
BUNDLE_ID="com.local.dynamicisland"
DIST="$ROOT/dist"
APP="$DIST/$APP_NAME.app"
ARCH="${ARCH:-$(uname -m)}"
TARGET="$ARCH-apple-macosx14.0"

case "$ARCH" in
    arm64|x86_64) ;;
    *)
        echo "错误：ARCH 必须是 arm64 或 x86_64（当前: $ARCH）" >&2
        exit 1
        ;;
esac
# BSD mktemp 只会替换末尾的 X，因此这里创建随机临时目录，而不是带后缀的文件名。
TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/dynamic-island-sdk.XXXXXX")"
TMP_CHECK="$TMP_DIR/probe.swift"
trap 'rm -rf "$TMP_DIR"' EXIT

printf 'import AppKit\n' > "$TMP_CHECK"

find_sdk() {
    local sdk
    local candidates=()

    if [[ -n "${SDKROOT:-}" ]]; then
        candidates+=("$SDKROOT")
    fi

    if command -v xcrun >/dev/null 2>&1; then
        sdk="$(xcrun --sdk macosx --show-sdk-path 2>/dev/null || true)"
        [[ -n "$sdk" ]] && candidates+=("$sdk")
    fi

    if [[ -d /Library/Developer/CommandLineTools/SDKs ]]; then
        while IFS= read -r sdk; do
            candidates+=("$sdk")
        done < <(find /Library/Developer/CommandLineTools/SDKs -maxdepth 1 -name 'MacOSX*.sdk' -print | sort -rV)
    fi

    for sdk in "${candidates[@]}"; do
        [[ -d "$sdk" ]] || continue
        # CLT 的默认 SDK 可能比 Swift 编译器更新（例如 SDK 27 + Swift 6.3），
        # 此时需要回退到与编译器兼容的旧 SDK。
        if swiftc -sdk "$sdk" -typecheck "$TMP_CHECK" >/dev/null 2>&1; then
            printf '%s\n' "$sdk"
            return 0
        fi
    done

    return 1
}

SDK="$(find_sdk || true)"
if [[ -z "$SDK" ]]; then
    echo "错误：找不到与当前 Swift 编译器兼容的 macOS SDK。" >&2
    echo "请安装匹配版本的 Xcode Command Line Tools，或设置 SDKROOT。" >&2
    exit 1
fi

echo "→ SDK: $SDK"
echo "→ Target: $TARGET"

if pgrep -f "Contents/MacOS/$EXECUTABLE" >/dev/null 2>&1; then
    echo "→ 退出正在运行的旧版本…"
    pkill -f "Contents/MacOS/$EXECUTABLE" >/dev/null 2>&1 || true
    sleep 0.8
fi

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$DIST"

swiftc \
    -sdk "$SDK" \
    -target "$TARGET" \
    -swift-version 5 \
    -module-name DynamicIsland \
    -O \
    -whole-module-optimization \
    -framework AppKit \
    -framework SwiftUI \
    -framework IOBluetooth \
    -framework ServiceManagement \
    -framework Network \
    -framework IOKit \
    -framework CryptoKit \
    "$ROOT"/Sources/*.swift \
    -o "$APP/Contents/MacOS/$EXECUTABLE"

install -m 644 "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
if [[ -f "$ROOT/Resources/AppIcon.icns" ]]; then
    install -m 644 "$ROOT/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
fi
install -m 644 "$ROOT/Resources/MediaRemoteMini.dylib" "$APP/Contents/Resources/MediaRemoteMini.dylib"
install -m 644 "$ROOT/Resources/mediaremote-mini.pl" "$APP/Contents/Resources/mediaremote-mini.pl"
if [[ -f "$ROOT/ThirdParty/MediaRemoteAdapter.LICENSE" ]]; then
    install -m 644 "$ROOT/ThirdParty/MediaRemoteAdapter.LICENSE" "$APP/Contents/Resources/MediaRemoteAdapter.LICENSE"
fi
install -m 644 "$ROOT/LICENSE" "$APP/Contents/Resources/LICENSE"

chmod 755 "$APP/Contents/MacOS/$EXECUTABLE"
xattr -cr "$APP" 2>/dev/null || true

plutil -lint "$APP/Contents/Info.plist" >/dev/null
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier $BUNDLE_ID" "$APP/Contents/Info.plist"

# 链接完成、签名之前裁剪本地符号；失败不致命，但要明确警告（不静默）。
if ! strip -x "$APP/Contents/MacOS/$EXECUTABLE" 2>/dev/null; then
    echo "警告：strip 失败（不影响签名）" >&2
fi

# Nested helper must be signed before sealing the app bundle.
codesign --force --sign - --timestamp=none "$APP/Contents/Resources/MediaRemoteMini.dylib"

# 记录（重签后）随包 helper 的 SHA-256，运行时据此校验，防止包内文件被替换。
SCRIPT_HASH=$(/usr/bin/shasum -a 256 "$APP/Contents/Resources/mediaremote-mini.pl" | awk '{print $1}')
DYLIB_HASH=$(/usr/bin/shasum -a 256 "$APP/Contents/Resources/MediaRemoteMini.dylib" | awk '{print $1}')
/usr/libexec/PlistBuddy -c "Add :MediaRemoteScriptSHA256 string $SCRIPT_HASH" "$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Add :MediaRemoteDylibSHA256 string $DYLIB_HASH" "$APP/Contents/Info.plist"
plutil -lint "$APP/Contents/Info.plist" >/dev/null

codesign --force --sign - --timestamp=none "$APP" >/dev/null

echo "✓ 构建完成: $APP"
echo "  运行: open \"$APP\""
