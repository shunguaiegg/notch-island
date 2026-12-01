<div align="center">

# 灵动岛 · Notch Island

**把 MacBook 的摄像头区域，变成一条真正有用的黑色灵动岛。**  
**Turn the MacBook camera housing into a genuinely useful black island.**

[![Release](https://img.shields.io/github/v/release/shunguaiegg/notch-island?color=2dd4bf&label=release)](https://github.com/shunguaiegg/notch-island/releases/latest)
[![macOS](https://img.shields.io/badge/macOS-14%2B-black?logo=apple&logoColor=white)](https://www.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-5-orange?logo=swift&logoColor=white)](https://swift.org/)
[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)
[![Stars](https://img.shields.io/github/stars/shunguaiegg/notch-island?style=flat&color=facc15)](https://github.com/shunguaiegg/notch-island/stargazers)

[下载 / Download](https://github.com/shunguaiegg/notch-island/releases/latest) ·
[问题反馈 / Issues](https://github.com/shunguaiegg/notch-island/issues) ·
[贡献 / Contributing](CONTRIBUTING.md)

<sub>非 Apple 官方项目 · Unofficial project · macOS 14+</sub>

</div>

---

<p align="center">
  <img src="docs/preview.png" width="100%" alt="灵动岛：CPU、内存、摄像头连接与悬停展开">
</p>

## 这是什么 / What is it

**中文：**  
一个原生 macOS 顶部悬浮小工具。它把摄像头黑色区域横向延伸成一条连续的黑色岛，左右两侧分别显示系统状态、正在播放的音乐或连接提示；鼠标移入时黑色岛原地放大，移出后缩回。

**English:**  
A native macOS floating utility that extends the camera housing into a continuous black island. The left and right sides show system stats, now-playing information, or connection events. Hovering zooms the island in place; leaving collapses it.

它不是 Apple 官方功能，也不修改系统文件。  
It is not an Apple feature, and it does not modify system files.

---

## 功能 / Features

| 中文 | English |
| --- | --- |
| CPU 在左、内存在右，与摄像头同高连成一条黑色岛 | CPU on the left, memory on the right, aligned with the camera housing |
| 靠近摄像头的一侧为黑色渐变，外侧保留各界面自己的强调色 | A black gradient near the camera, with each surface keeping its own accent color outside |
| 鼠标移到任意位置（包括摄像头区域）原地放大，移出缩小 | Hover anywhere — including the camera area — to zoom in place; leave to collapse |
| CPU / 内存详情同时展开，包含百分比、趋势图、峰值 / 内存明细 | CPU and memory details expand together with percentages, sparklines, peak/memory breakdown |
| 音乐收起：旋转封面 + 歌名 / 当前歌词 | Compact music: rotating artwork + title / current lyric |
| 音乐展开：顶部歌名和歌词、中间封面、可拖动进度条、上一首 / 暂停 / 下一首 | Expanded music: title and lyric on top, artwork in the middle, draggable progress, previous / play-pause / next |
| 蓝牙连接提示：设备图标 + 电量从 0 增长到当前值 | Bluetooth toast: device icon + battery animating from 0 to current level |
| 接通电源、连上网络也有 5 秒提示 | 5-second toasts for power and network connection |
| 右键锁定自动 / 系统 / 音乐样式 | Right-click to lock auto / system / music style |
| 设置刷新频率、歌词开关、蓝牙提示、开机自启 | Configure refresh interval, lyrics, Bluetooth toast, and launch at login |
| 支持多屏，菜单栏可显示 / 隐藏 | Multi-display support; show/hide from the menu bar |
| 免费、开源、无广告、无内购、无统计埋点 | Free, open source, no ads, no IAP, no analytics |

---

## 截图 / Screenshots

<p align="center">
  <img src="docs/system-compact.png" width="700" alt="系统监测收起状态：左侧 CPU，右侧内存">
  <br>
  <sub>收起 / Compact — CPU 在左，内存在右，与摄像头连成一条。</sub>
</p>

<p align="center">
  <img src="docs/system-expanded.png" width="1040" alt="CPU 和内存悬停展开状态">
  <br>
  <sub>悬停展开 / Hover expanded — CPU 和内存详情同时展开。</sub>
</p>

<p align="center">
  <img src="docs/install.png" width="520" alt="DMG 安装界面：将 App 拖入 Applications">
  <br>
  <sub>DMG 内有安装箭头：把 App 拖进 Applications 即可。</sub>
</p>

---

## 环境要求 / Requirements

| 项目 | 要求 / Requirement |
| --- | --- |
| 系统 / OS | macOS 14 Sonoma 或更高 / macOS 14 Sonoma or later |
| 推荐设备 / Recommended | 带摄像头刘海的 MacBook / Notched MacBook |
| 发布包架构 / Release architecture | Apple Silicon（arm64）+ Intel（x86_64） |
| 从源码构建 / Build from source | Xcode Command Line Tools + Swift 5（可交叉编译 Intel） |
| 磁盘 / Disk | 约 2 MB / about 2 MB |
| 权限 / Permission | 蓝牙（首次启动时可能请求授权）/ Bluetooth (authorization may be requested on first launch) |

> 非刘海屏也能运行，但中间会使用一个模拟的摄像头间隔。  
> It also runs on non-notched displays, using a synthetic camera gap in the center.

---

## 安装 / Install

### 方式一：DMG / Option 1: DMG

1. 打开 [Releases](https://github.com/shunguaiegg/notch-island/releases/latest)，根据芯片下载对应的 DMG：  
   Open [Releases](https://github.com/shunguaiegg/notch-island/releases/latest) and download the matching DMG:
   - Apple Silicon：`NotchIsland-1.4.1-arm64.dmg`
   - Intel：`NotchIsland-1.4.1-x86_64.dmg`
2. 双击 DMG，把「灵动岛.app」拖进 Applications 文件夹。  
   Open the DMG and drag `灵动岛.app` into Applications.
3. 从「应用程序」打开。  
   Launch it from Applications.

首次打开如果提示“无法验证开发者”：  
If macOS says the developer cannot be verified:

- 右键点按 App → 打开 → 再次点“打开”；  
  Right-click the app → Open → Open again.
- 或前往 系统设置 → 隐私与安全性，点击“仍要打开”。  
  Or go to System Settings → Privacy & Security and click “Open Anyway”.

### 方式二：从源码构建 / Option 2: Build from source

```bash
git clone https://github.com/shunguaiegg/notch-island.git
cd notch-island

# Apple Silicon
ARCH=arm64 ./build.sh

# Intel（在 Apple Silicon 上交叉编译）
ARCH=x86_64 APP_NAME=灵动岛-Intel ./build.sh
```

生成应用 / Build the app:

```text
dist/灵动岛.app
```

一次生成 Apple Silicon + Intel 两个 DMG 和 ZIP / Build both architectures:

```bash
make dmg
```

| 产物 / Artifact | 架构 / Architecture |
| --- | --- |
| `dist/NotchIsland-1.4.1-arm64.dmg` | Apple Silicon |
| `dist/NotchIsland-1.4.1-x86_64.dmg` | Intel |
| `dist/NotchIsland-1.4.1-arm64.zip` | Apple Silicon |
| `dist/NotchIsland-1.4.1-x86_64.zip` | Intel |

> 如需重新生成图标：`make icon` 需要 Python 3 与 Pillow（`pip3 install Pillow`）。  
> To regenerate the icon: `make icon` requires Python 3 with Pillow (`pip3 install Pillow`).

---

## 使用 / Usage

| 操作 / Action | 效果 / Result |
| --- | --- |
| 鼠标悬停黑色岛任意位置 / Hover anywhere on the island | 原地放大并展开详情 / Zoom in place and show details |
| 悬停音乐界面 / Hover the music surface | 显示歌名、歌词、封面、进度和播放控制 / Show title, lyric, artwork, progress, and controls |
| 右键黑色岛 / Right-click the island | 锁定样式、设置、刷新、隐藏、退出 / Lock style, settings, refresh, hide, quit |
| 点击菜单栏胶囊图标 / Click the menu bar icon | 显示 / 隐藏、设置、刷新频率、切换屏幕 / Show/hide, settings, refresh interval, move display |
| 连接蓝牙设备 / Connect a Bluetooth device | 显示 5 秒设备与电量提示 / Show a 5-second device and battery toast |
| 接通电源或网络 / Connect power or network | 显示 5 秒对应提示 / Show a 5-second corresponding toast |

### 设置 / Settings

- **样式 / Style**：自动、锁定系统监测、锁定音乐显示。  
  Auto, lock system monitor, or lock music display.
- **刷新频率 / Refresh interval**：0.5 秒、1 秒、2 秒、5 秒。  
  0.5s, 1s, 2s, or 5s.
- **显示在线歌词 / Online lyrics**：从 LRCLIB 匹配当前歌词。  
  Match current lyrics from LRCLIB.
- **蓝牙监测与连接提示 / Bluetooth monitoring & toast**：开启时扫描蓝牙设备并显示 5 秒提示；关闭时停止扫描。  
  When enabled, scans Bluetooth devices and shows a 5-second toast; when disabled, scanning stops.
- **开机时自动启动 / Launch at login**：通过 `SMAppService.mainApp` 注册登录项。  
  Registers a login item through `SMAppService.mainApp`.

> 开机自启要求 App 位于「应用程序」文件夹；如果系统要求确认，会显示“打开登录项设置”。  
> Launch at login expects the app to be in Applications. If macOS asks for confirmation, use “Open Login Items Settings”.

---

## 工作原理 / How it works

**中文：**  
应用使用一个无边框、非激活的 `NSPanel`，放在菜单栏上方，并加入所有空间。通过 `NSScreen.safeAreaInsets` 和 `auxiliaryTopLeftArea` / `auxiliaryTopRightArea` 计算刘海位置、摄像头间隔和黑色区域高度，使整条岛顶部贴齐屏幕。

**English:**  
The app uses a borderless, non-activating `NSPanel` above the menu bar, joined to all spaces. It reads `NSScreen.safeAreaInsets` and `auxiliaryTopLeftArea` / `auxiliaryTopRightArea` to calculate the notch position, camera gap, and bar height, keeping the island flush with the top edge.

| 数据 / Data | 来源 / Source |
| --- | --- |
| CPU | `host_statistics(HOST_CPU_LOAD_INFO)` |
| 内存 / Memory | `host_statistics64(HOST_VM_INFO64)`，公式排除 file cache / formula excludes file cache |
| 正在播放 / Now playing | Bundled MediaRemote adapter via `/usr/bin/perl` (private API) |
| 歌词 / Lyrics | [LRCLIB](https://lrclib.net/) HTTPS API |
| 蓝牙 / Bluetooth | IOBluetooth + private `batteryPercent*` methods |
| 电源 / Power | IOKit power sources |
| 网络 / Network | `NWPathMonitor` |

CPU / 内存 / 蓝牙 / 电源 / 网络均在本机读取。  
CPU, memory, Bluetooth, power, and network data are read locally.

---

## 资源占用 / Resource usage

测试环境：Apple Silicon（arm64），macOS 26.6，1470×956@2x。CPU 为整机占比（与活动监视器口径一致）。Intel 版本未做资源测试。  
Tested on Apple Silicon (arm64), macOS 26.6 at 1470×956@2x. CPU is whole-machine usage (same metric as Activity Monitor). The Intel build has not been benchmarked.

| 状态 / State | CPU | 进程 RSS / RSS | 物理内存 / Footprint |
| --- | --- | --- | --- |
| 系统监测收起 / System compact | 约 5–9% | 73–79 MB | 34–36 MB |
| 音乐展开 / Music expanded | 约 5–12% | 103–113 MB | 47–55 MB |

- CPU 主要来自每秒数值刷新、1.2 秒媒体轮询和界面动画。  
  CPU is mainly from per-second stats, 1.2s media polling, and UI animations.
- 内存包含专辑封面、歌词和 SwiftUI 缓存；测试期间未观察到持续增长。  
  Memory includes artwork, lyrics, and SwiftUI caches; no sustained growth was observed during the test.
- 实际占用会随刷新频率、播放器和歌词状态变化。  
  Actual usage varies with refresh interval, player, and lyrics state.

---

## 隐私 / Privacy

**中文：**

- CPU / 内存 / 蓝牙 / 电源 / 网络全部在本机读取。
- 不写入日志、不上传统计、不包含广告 SDK。
- 不申请辅助功能权限，不监听键盘。
- 在线歌词默认关闭，需在设置中手动开启。
- 只有在开启「显示在线歌词」且**发起请求时正在播放**，才会向 LRCLIB 发送歌曲名、歌手、专辑和时长；请求头还包含应用名/版本与系统语言（Accept-Language）。
- 播放控制只发送给当前系统正在播放的媒体应用。
- 关闭「蓝牙监测与连接提示」会同时停止蓝牙设备扫描；「隐藏灵动岛」只隐藏界面，不停止本地监测。
- 歌词请求依赖系统 TLS 信任链，未做证书固定；可信任的中间人（如企业代理）可见查询元数据。

**English:**

- CPU, memory, Bluetooth, power, and network data are read locally.
- No logs, no telemetry, no analytics, no ad SDK.
- No Accessibility permission and no keyboard monitoring.
- Online lyrics are off by default and must be enabled in Settings.
- Only when online lyrics are enabled and the track is playing when a request is initiated does the app send title, artist, album, and duration to LRCLIB. Requests also carry the app name/version and the system language (Accept-Language) as HTTP headers.
- Playback commands are sent only to the current system media app.
- Turning off “Bluetooth monitoring and connection toast” also stops Bluetooth device scanning; “Hide island” only hides the UI and does not stop local monitoring.
- Lyric requests rely on the system TLS trust store and are not certificate-pinned; a trusted intermediary (e.g. a corporate proxy) can see the query metadata.

---

## 已知限制 / Known limitations

- **私有 API**：MediaRemote 和 IOBluetooth 电量接口可能随 macOS 更新失效。  
  **Private APIs:** MediaRemote and IOBluetooth battery methods may break in future macOS releases.
- **未公证**：发布包使用 ad-hoc 签名，未经过 Apple 公证，首次启动需要右键打开。  
  **Not notarized:** The release is ad-hoc signed; first launch requires right-click → Open.
- **未启用沙盒**：应用未启用 App Sandbox，以 ad-hoc 签名运行。  
  **Not sandboxed:** The app is not sandboxed and runs ad-hoc signed.
- **播放器差异**：暂停、切歌、拖动进度依赖播放器对系统媒体接口的支持。  
  **Player differences:** Play/pause, skip, and seek depend on the player's support for system media APIs.
- **歌词匹配**：LRCLIB 可能没有对应歌词，或在纯音乐 / 现场版上匹配不准确。  
  **Lyric matching:** LRCLIB may not have a match, or may be inaccurate for instrumentals/live versions.
- **Intel 版本**：Intel DMG 为交叉编译产物，未在 Intel 真机测试；Apple Silicon 版本已实际运行验证。  
  **Intel build:** The Intel DMG is cross-compiled and has not been tested on Intel hardware; the Apple Silicon build has been run.
- **非刘海屏**：会使用模拟的中间间隔，不是真实摄像头尺寸。  
  **Non-notched displays:** A synthetic center gap is used instead of a real camera housing.
- **菜单栏遮挡**：灵动岛覆盖的菜单栏区域内的状态图标可能无法点击；菜单栏图标较多时请留意。  
  **Menu bar coverage:** Status items in the menu-bar area covered by the island may not be clickable when the menu bar is crowded.
- **名称说明**：「灵动岛 / Dynamic Island」是 Apple 的术语，本项目仅用于描述形态，与 Apple 无关。  
  **Naming:** “Dynamic Island” is Apple’s term; this project only uses it descriptively and is not affiliated with Apple.

---

## 项目结构 / Project structure

```text
.
├── Sources/
│   ├── main.swift
│   ├── AppDelegate.swift
│   ├── IslandController.swift
│   ├── IslandViewModel.swift
│   ├── WingPanel.swift
│   ├── WingView.swift
│   ├── WingUIState.swift
│   ├── StatsMonitor.swift
│   ├── NowPlayingService.swift
│   ├── MediaRemoteControl.swift
│   ├── LyricsProvider.swift
│   ├── BluetoothMonitor.swift
│   ├── PowerMonitor.swift
│   ├── NetworkMonitor.swift
│   ├── AppSettings.swift
│   ├── SettingsView.swift
│   ├── SettingsWindowController.swift
│   └── LaunchAtLoginManager.swift
├── Resources/
│   ├── Info.plist
│   ├── AppIcon.icns
│   ├── MediaRemoteMini.dylib
│   ├── mediaremote-mini.pl
│   └── dmg-background.png
├── ThirdParty/
│   ├── MediaRemoteAdapter.LICENSE
│   └── MediaRemoteAdapter.SOURCE.md
├── docs/
│   ├── preview.png
│   ├── social-preview.png
│   ├── system-compact.png
│   ├── system-expanded.png
│   └── install.png
├── scripts/
│   ├── make_dmg.sh
│   └── make_icon.py
├── build.sh
├── Makefile
├── LICENSE
├── CONTRIBUTING.md
└── README.md
```

---

## 常见问题 / FAQ

### 第一次打开提示“无法验证开发者”怎么办？ / Why can't I open the app?

右键点按 App → 打开 → 再次确认。或到 系统设置 → 隐私与安全性 → 仍要打开。  
Right-click the app → Open → confirm again. Or go to System Settings → Privacy & Security → Open Anyway.

### 支持 Intel Mac 吗？ / Does it support Intel Macs?

支持。请下载 `NotchIsland-1.4.1-x86_64.dmg`；该版本为交叉编译产物，尚未在 Intel 真机测试。  
Yes. Download `NotchIsland-1.4.1-x86_64.dmg`; it is cross-compiled and has not been tested on Intel hardware.

### 为什么音乐没有显示？ / Why is music not showing?

先确认系统正在播放，并且播放器接入了 macOS 的“正在播放”接口。部分网页播放器或特殊播放器可能不支持。  
Make sure media is playing and the player integrates with macOS Now Playing. Some web or niche players may not.

### 为什么没有歌词？ / Why are lyrics missing?

LRCLIB 没有匹配到对应版本，或歌曲是纯音乐。可以在设置中关闭在线歌词；应用不会上传音频。  
LRCLIB may not have a match, or the track may be instrumental. You can disable online lyrics; audio is never uploaded.

### 会不会收集隐私？ / Does it collect private data?

不会。只有在线歌词会向 LRCLIB 发送歌曲名、歌手、专辑和时长。  
No. Only online lyrics send title, artist, album, and duration to LRCLIB.

---

## 参与贡献 / Contributing

欢迎提交 Issue 和 Pull Request；具体约定见 [CONTRIBUTING.md](CONTRIBUTING.md)。  
Issues and pull requests are welcome; see [CONTRIBUTING.md](CONTRIBUTING.md).

提交问题时请附上 macOS 版本、Mac 型号、播放器 / 蓝牙设备、复现步骤和截图。  
When reporting a bug, include macOS version, Mac model, player / Bluetooth device, reproduction steps, and a screenshot.

修改第三方组件时，请保留其原始许可证。  
When modifying third-party components, keep their original licenses.

---

## 许可证 / License

本项目原创代码以 **MIT License** 开源，完整文本见 [LICENSE](LICENSE)。  
Original code in this project is released under the **MIT License**; see [LICENSE](LICENSE).

`Resources/MediaRemoteMini.dylib`、`Resources/mediaremote-mini.pl` 等第三方组件遵循其各自许可证，详见 [`ThirdParty/MediaRemoteAdapter.LICENSE`](ThirdParty/MediaRemoteAdapter.LICENSE)。  
Third-party components such as `Resources/MediaRemoteMini.dylib` and `Resources/mediaremote-mini.pl` follow their own licenses; see [`ThirdParty/MediaRemoteAdapter.LICENSE`](ThirdParty/MediaRemoteAdapter.LICENSE).

---

## 致谢 / Credits

- **MediaRemoteAdapter** — Jonas van den Berg，BSD 3-Clause  
  [source / 构建来源](ThirdParty/MediaRemoteAdapter.SOURCE.md)
- **LRCLIB** — 在线歌词匹配 / online lyric matching
- **Apple SF Symbols** — 图标 / icons
- 所有测试和反馈的朋友 / everyone who tested and gave feedback

---

## 免责声明 / Disclaimer

本项目是非官方、免费的开源项目，与 Apple 无关。  
This is an unofficial, free, open-source project and is not affiliated with Apple.

它使用私有系统接口，可能随 macOS 更新失效；请自行评估风险。  
It uses private system interfaces that may break with macOS updates. Use at your own risk.

---

<p align="center">
  <a href="https://github.com/shunguaiegg/notch-island/stargazers">⭐ 如果它让你的刘海更有用，点个 Star / If it makes your notch more useful, give it a star.</a>
</p>
