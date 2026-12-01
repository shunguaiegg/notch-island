#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_PATH="${APP_PATH:-$ROOT/dist/灵动岛.app}"
ARCH_LABEL="${ARCH_LABEL:-arm64}"
ARCH_DISPLAY="${ARCH_DISPLAY:-Apple Silicon}"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP_PATH/Contents/Info.plist")"
DMG="$ROOT/dist/NotchIsland-$VERSION-$ARCH_LABEL.dmg"
RW_DMG="$ROOT/dist/.NotchIsland-$VERSION-$ARCH_LABEL-rw.dmg"
VOLUME_NAME="灵动岛 $VERSION $ARCH_DISPLAY"
STAGING="$(mktemp -d /tmp/dynamic-island-dmg.XXXXXX)"
MOUNT=""
trap 'if [[ -n "$MOUNT" ]]; then hdiutil detach -force "$MOUNT" >/dev/null 2>&1 || true; fi; rm -rf "$STAGING"; rm -f "$RW_DMG"' EXIT

if [[ ! -d "$APP_PATH" ]]; then
    echo "错误：找不到 $APP_PATH，请先运行 ./build.sh" >&2
    exit 1
fi

mkdir -p "$STAGING/.background"
ditto "$APP_PATH" "$STAGING/灵动岛.app"
ln -s /Applications "$STAGING/Applications"
cp "$ROOT/Resources/dmg-background.png" "$STAGING/.background/background.png"

cat > "$STAGING/安装说明.txt" <<TXT
灵动岛 $VERSION ($ARCH_DISPLAY / $ARCH_LABEL)

安装步骤
1. 将「灵动岛.app」拖入右侧的 Applications（应用程序）文件夹。
2. 打开「应用程序」中的灵动岛。
3. 首次打开若提示无法验证开发者：
   右键点按 App → 打开 → 打开；
   或前往 系统设置 → 隐私与安全性，点击“仍要打开”。
4. 首次使用蓝牙时，请在系统提示中点“允许”。
5. 如果需要开机自启：打开 灵动岛设置 → 开机启动 → 开机时自动启动。
   应用必须放在“应用程序”文件夹中，且可能需要在
   系统设置 → 通用 → 登录项 中允许灵动岛。

架构说明
本安装包适用于：$ARCH_DISPLAY ($ARCH_LABEL)。
Apple Silicon 与 Intel 版本请分别下载对应的 DMG。

说明
本应用使用 ad-hoc 签名，未经过 Apple 公证。DMG 仅负责安装，
首次运行的安全确认由 macOS 负责。
TXT

rm -f "$DMG" "$RW_DMG"
hdiutil create \
    -quiet \
    -volname "$VOLUME_NAME" \
    -srcfolder "$STAGING" \
    -fs HFS+ \
    -format UDRW \
    "$RW_DMG"

ATTACH_OUTPUT="$(hdiutil attach "$RW_DMG" -readwrite)"
MOUNT="$(printf '%s\n' "$ATTACH_OUTPUT" | awk -F'\t' '/\/Volumes\// {print $NF; exit}')"
VOLUME_NAME="$(basename "$MOUNT")"
echo "→ 设置安装窗口布局: $MOUNT"

if osascript <<APPLESCRIPT
tell application "Finder"
    tell disk "$VOLUME_NAME"
        open
        set current view of container window to icon view
        set toolbar visible of container window to false
        set statusbar visible of container window to false
        set the bounds of container window to {200, 160, 820, 590}
        set viewOptions to the icon view options of container window
        set arrangement of viewOptions to not arranged
        set icon size of viewOptions to 96
        set text size of viewOptions to 12
        set background picture of viewOptions to file ".background:background.png"
        set position of item "灵动岛.app" of container window to {140, 170}
        set position of item "Applications" of container window to {480, 170}
        set position of item "安装说明.txt" of container window to {560, 330}
        update without registering applications
        delay 1
        close
    end tell
end tell
APPLESCRIPT
then
    echo "→ 安装箭头与图标位置已写入"
else
    echo "警告：Finder 布局设置失败；DMG 仍会生成，但背景箭头可能不显示。" >&2
fi

sync
sleep 0.5
DETACHED=0
for attempt in 1 2 3; do
    if [[ "$attempt" -eq 1 ]]; then
        if hdiutil detach "$MOUNT" >/dev/null 2>&1; then
            DETACHED=1
        fi
    else
        # 卷可能仍在后台收尾，重试时强制卸载。
        if hdiutil detach -force "$MOUNT" >/dev/null 2>&1; then
            DETACHED=1
        fi
    fi
    if [[ "$DETACHED" -eq 1 ]]; then
        break
    fi
    if [[ "$attempt" -lt 3 ]]; then
        echo "→ 卸载 $MOUNT 失败（第 $attempt 次），1 秒后重试…" >&2
        sleep 1
    fi
done
if [[ "$DETACHED" -eq 1 ]]; then
    MOUNT=""
else
    echo "警告：无法卸载 $MOUNT；DMG 仍会继续生成，卷可能稍后自行卸载。" >&2
fi

hdiutil convert "$RW_DMG" -format UDZO -imagekey zlib-level=9 -o "$DMG" >/dev/null
rm -f "$RW_DMG"

echo "✓ 安装镜像 ($ARCH_DISPLAY): $DMG"
echo "  校验: hdiutil verify \"$DMG\""
