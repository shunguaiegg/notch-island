import AppKit
import SwiftUI

// MARK: - Palette

enum WingPalette {
    static let mint = Color(red: 0.33, green: 0.95, blue: 0.71)
    static let violet = Color(red: 0.70, green: 0.63, blue: 1.00)
    static let amber = Color(red: 1.00, green: 0.70, blue: 0.27)
    static let rose = Color(red: 1.00, green: 0.38, blue: 0.48)
    static let music = Color(red: 1.00, green: 0.46, blue: 0.58)
    static let bluetooth = Color(red: 0.38, green: 0.68, blue: 1.00)

    static func cpu(_ value: Double) -> Color {
        value > 0.86 ? rose : (value > 0.66 ? amber : mint)
    }

    static func memory(_ value: Double) -> Color {
        value > 0.90 ? rose : violet
    }

    static func battery(_ value: Int) -> Color {
        if value <= 15 { return rose }
        if value <= 35 { return amber }
        return mint
    }
}

// MARK: - Unified root

struct UnifiedIslandView: View {
    @ObservedObject var model: IslandViewModel
    @ObservedObject var monitor: StatsMonitor
    @ObservedObject var ui: WingUIState
    @ObservedObject var nowPlaying: NowPlayingService

    private var expanded: Bool {
        switch model.mode {
        case .system, .music:
            return model.showDetails
        case .bluetooth, .power, .network:
            return false
        }
    }

    private func layoutDimensions(expanded: Bool) -> IslandDimensions {
        IslandLayout.dimensions(
            mode: model.mode,
            expanded: expanded,
            cameraGap: model.cameraGap,
            barHeight: model.barHeight
        )
    }

    private var tint: Color {
        switch model.mode {
        case .system:
            return WingPalette.cpu(monitor.cpuUsage)
        case .music:
            return WingPalette.music
        case .bluetooth:
            return WingPalette.bluetooth
        case .power:
            return WingPalette.mint
        case .network:
            return WingPalette.bluetooth
        }
    }

    private var rightTint: Color {
        switch model.mode {
        case .system:
            return WingPalette.memory(monitor.memoryUsage)
        case .music:
            return WingPalette.music
        case .bluetooth:
            return WingPalette.bluetooth
        case .power:
            return WingPalette.mint
        case .network:
            return WingPalette.bluetooth
        }
    }

    var body: some View {
        let isExpanded = expanded
        let targetDimensions = layoutDimensions(expanded: true)
        let compactDimensions = layoutDimensions(expanded: false)
        let progress = min(max(model.zoomProgress, 0), 1)

        let compactScaleX = compactDimensions.width / max(targetDimensions.width, 1)
        let compactScaleY = compactDimensions.height / max(targetDimensions.height, 1)
        let scaleX = compactScaleX + (1 - compactScaleX) * progress
        let scaleY = compactScaleY + (1 - compactScaleY) * progress
        let compactOpacity = Double(max(0, 1 - progress * 2))
        let expandedOpacity = Double(min(1, progress * 2))

        Group {
            if (model.mode == .system || model.mode == .music), isExpanded {
                ZStack(alignment: .top) {
                    island(
                        expanded: true,
                        dimensions: targetDimensions,
                        contentOpacity: expandedOpacity
                    )
                    .frame(width: targetDimensions.width, height: targetDimensions.height)
                    .scaleEffect(x: scaleX, y: scaleY, anchor: .top)

                    content(expanded: false, dimensions: compactDimensions)
                        .frame(width: compactDimensions.width, height: compactDimensions.height)
                        .opacity(compactOpacity)
                }
                .frame(width: targetDimensions.width, height: targetDimensions.height, alignment: .top)
            } else {
                island(
                    expanded: isExpanded,
                    dimensions: compactDimensions,
                    contentOpacity: 1
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .contentShape(Rectangle())
        .accessibilityElement(children: .contain)
        .accessibilityLabel("灵动岛")
    }

    @ViewBuilder
    private func island(
        expanded: Bool,
        dimensions: IslandDimensions,
        contentOpacity: Double
    ) -> some View {
        let radius: CGFloat = expanded ? 24 : min(16, max(10, model.barHeight / 2))
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: 0,
            bottomLeadingRadius: radius,
            bottomTrailingRadius: radius,
            topTrailingRadius: 0,
            style: .continuous
        )

        ZStack {
            IslandSurface(tint: tint, expanded: expanded)

            // 左右两翼在外侧保留各自颜色，靠摄像头的一半渐变为纯黑，
            // 摄像头所在的中央区域保持纯黑，让整条岛连成一体。
            HStack(spacing: 0) {
                CameraEdgeBackdrop(tint: tint, side: .cpu)
                    .frame(width: dimensions.leftWidth)
                Color.black.frame(width: dimensions.cameraGap)
                CameraEdgeBackdrop(tint: rightTint, side: .memory)
                    .frame(width: dimensions.rightWidth)
            }
            .frame(maxHeight: .infinity)

            content(expanded: expanded, dimensions: dimensions)
                .opacity(contentOpacity)
        }
        .frame(width: dimensions.width, height: dimensions.height)
        .clipShape(shape)
        .overlay {
            shape.strokeBorder(
                LinearGradient(
                    colors: [
                        Color.white.opacity(0.14),
                        tint.opacity(0.10),
                        Color.white.opacity(0.05)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 0.7
            )
        }
    }

    @ViewBuilder
    private func content(expanded: Bool, dimensions: IslandDimensions) -> some View {
        switch model.mode {
        case .system:
            if expanded {
                HStack(spacing: 0) {
                    SystemExpandedCard(
                        side: .cpu,
                        monitor: monitor,
                        tint: WingPalette.cpu(monitor.cpuUsage),
                        value: monitor.cpuUsage,
                        history: monitor.cpuHistory
                    )
                    .frame(width: dimensions.leftWidth)

                    Color.clear.frame(width: dimensions.cameraGap)

                    SystemExpandedCard(
                        side: .memory,
                        monitor: monitor,
                        tint: WingPalette.memory(monitor.memoryUsage),
                        value: monitor.memoryUsage,
                        history: monitor.memoryHistory
                    )
                    .frame(width: dimensions.rightWidth)
                }
                .transition(.opacity)
            } else {
                HStack(spacing: 0) {
                    CompactWingContent(
                        side: .cpu,
                        tint: WingPalette.cpu(monitor.cpuUsage),
                        value: monitor.cpuUsage
                    )
                    .frame(width: dimensions.leftWidth)

                    Color.clear.frame(width: dimensions.cameraGap)

                    CompactWingContent(
                        side: .memory,
                        tint: WingPalette.memory(monitor.memoryUsage),
                        value: monitor.memoryUsage
                    )
                    .frame(width: dimensions.rightWidth)
                }
                .transition(.opacity)
            }

        case .music:
            if expanded {
                VStack(spacing: 0) {
                    MusicExpandedTopBar(
                        title: model.nowPlaying.title,
                        lyric: model.lyricText,
                        tint: tint,
                        dimensions: dimensions
                    )
                    .frame(height: dimensions.barHeight)

                    MusicExpandedBody(nowPlaying: nowPlaying, tint: tint)
                }
                .transition(.opacity)
            } else {
                HStack(spacing: 0) {
                    MusicTrackWing(
                        title: model.nowPlaying.title,
                        artwork: model.nowPlaying.artwork,
                        isPlaying: model.nowPlaying.isPlaying,
                        tint: tint
                    )
                    .frame(width: dimensions.leftWidth)

                    Color.clear.frame(width: dimensions.cameraGap)

                    MusicLyricsWing(
                        lyric: model.lyricText,
                        isPlaying: model.nowPlaying.isPlaying,
                        tint: tint
                    )
                    .frame(width: dimensions.rightWidth)
                }
                .transition(.opacity)
            }

        case .bluetooth:
            eventBar(dimensions: dimensions) {
                if let banner = model.bluetoothBanner {
                    EventDeviceWing(
                        symbol: banner.symbol,
                        eyebrow: "蓝牙设备已连接",
                        title: banner.name,
                        tint: tint
                    )
                    .id(banner.id)
                    .frame(width: dimensions.leftWidth)

                    Color.clear.frame(width: dimensions.cameraGap)

                    EventBatteryWing(
                        battery: banner.battery,
                        tint: banner.battery.map(WingPalette.battery) ?? Color.white.opacity(0.75),
                        unknownText: "已连接"
                    )
                    .id(banner.id)
                    .frame(width: dimensions.rightWidth)
                }
            }

        case .power:
            eventBar(dimensions: dimensions) {
                if let banner = model.powerBanner {
                    EventDeviceWing(
                        symbol: "powerplug.fill",
                        eyebrow: "电源已连接",
                        title: "正在供电",
                        tint: tint
                    )
                    .id(banner.id)
                    .frame(width: dimensions.leftWidth)

                    Color.clear.frame(width: dimensions.cameraGap)

                    EventBatteryWing(
                        battery: banner.battery,
                        tint: banner.battery.map(WingPalette.battery) ?? Color.white.opacity(0.75),
                        unknownText: "供电中"
                    )
                    .id(banner.id)
                    .frame(width: dimensions.rightWidth)
                }
            }

        case .network:
            eventBar(dimensions: dimensions) {
                if let banner = model.networkBanner {
                    EventDeviceWing(
                        symbol: banner.symbol,
                        eyebrow: "网络状态",
                        title: banner.title,
                        tint: tint
                    )
                    .id(banner.id)
                    .frame(width: dimensions.leftWidth)

                    Color.clear.frame(width: dimensions.cameraGap)

                    NetworkStatusWing(tint: tint)
                        .id(banner.id)
                        .frame(width: dimensions.rightWidth)
                }
            }
        }
    }

    @ViewBuilder
    private func eventBar<Content: View>(
        dimensions: IslandDimensions,
        @ViewBuilder content: () -> Content
    ) -> some View {
        HStack(spacing: 0) {
            content()
        }
        .frame(width: dimensions.width, height: dimensions.height)
        .transition(.opacity)
    }
}

// MARK: - Surface

private struct IslandSurface: View {
    let tint: Color
    let expanded: Bool

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.030, green: 0.032, blue: 0.040),
                    Color(red: 0.004, green: 0.004, blue: 0.007)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            RadialGradient(
                colors: [tint.opacity(expanded ? 0.13 : 0.11), .clear],
                center: UnitPoint(x: 0.10, y: 0.35),
                startRadius: 0,
                endRadius: expanded ? 240 : 180
            )

            RadialGradient(
                colors: [WingPalette.violet.opacity(expanded ? 0.10 : 0.08), .clear],
                center: UnitPoint(x: 0.90, y: 0.45),
                startRadius: 0,
                endRadius: expanded ? 240 : 180
            )

            LinearGradient(
                colors: [Color.white.opacity(0.055), .clear],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(maxHeight: 34, alignment: .top)
        }
    }
}

// MARK: - System

private struct CompactWingContent: View {
    let side: WingSide
    let tint: Color
    let value: Double

    private var percentage: Int { Int((value * 100).rounded()) }

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: side.icon)
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 12, alignment: .leading)

            Text(side.title)
                .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                .tracking(0.2)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .foregroundStyle(Color.white.opacity(0.48))

            Spacer(minLength: 2)

            Text("\(percentage)%")
                .font(.system(size: 13.5, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Color.white)
                .contentTransition(.numericText(value: Double(percentage)))
                .animation(.easeOut(duration: 0.30), value: percentage)
                .frame(width: 35, alignment: .trailing)
        }
        .padding(.horizontal, 11)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .bottom) {
            ProgressBar(value: value, tint: tint)
                .frame(height: 2)
                .padding(.horizontal, 11)
                .padding(.bottom, 4)
        }
    }
}

private struct SystemExpandedCard: View {
    let side: WingSide
    @ObservedObject var monitor: StatsMonitor
    let tint: Color
    let value: Double
    let history: [Double]

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.072, green: 0.076, blue: 0.092),
                            Color(red: 0.018, green: 0.019, blue: 0.026)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay {
                    RadialGradient(
                        colors: [tint.opacity(0.12), .clear],
                        center: UnitPoint(x: 0.22, y: 0.25),
                        startRadius: 0,
                        endRadius: 150
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                }
                .overlay {
                    CameraEdgeBackdrop(tint: tint, side: side)
                        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.055), lineWidth: 0.7)
                }

            ExpandedWingContent(
                side: side,
                monitor: monitor,
                tint: tint,
                value: value,
                history: history
            )
            .frame(width: 260, height: 112)
        }
        .frame(width: 260, height: 112)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct ExpandedWingContent: View {
    let side: WingSide
    @ObservedObject var monitor: StatsMonitor
    let tint: Color
    let value: Double
    let history: [Double]

    private var percentage: Int { Int((value * 100).rounded()) }

    private var intervalText: String {
        monitor.updateInterval < 1
            ? String(format: "%.1fs", monitor.updateInterval)
            : "\(Int(monitor.updateInterval))s"
    }

    private var footerLeft: String {
        switch side {
        case .cpu:
            let peak = Int(((history.max() ?? 0) * 100).rounded())
            return "峰值 \(peak)%"
        case .memory:
            return "\(bytesText(monitor.memoryUsed)) / \(totalText(monitor.memoryTotal)) GB"
        }
    }

    private var footerRight: String {
        switch side {
        case .cpu:
            return "\(monitor.coreCount) 核 · \(intervalText)"
        case .memory:
            return "不含文件缓存"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                LiveDot(color: tint, size: 11)

                Text(side.detailTitle)
                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.86))

                Text("实时")
                    .font(.system(size: 8, weight: .medium, design: .rounded))
                    .tracking(0.7)
                    .foregroundStyle(Color.white.opacity(0.27))

                Spacer(minLength: 0)
            }

            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text("\(percentage)")
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Color.white)
                    .contentTransition(.numericText(value: Double(percentage)))
                    .animation(.easeOut(duration: 0.32), value: percentage)

                Text("%")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(tint.opacity(0.80))

                Spacer(minLength: 4)

                Sparkline(values: history, tint: tint)
                    .frame(width: 78, height: 30)
            }

            ProgressBar(value: value, tint: tint)
                .frame(height: 3)

            HStack(spacing: 4) {
                Text(footerLeft)
                    .foregroundStyle(Color.white.opacity(0.36))
                Spacer(minLength: 2)
                Text(footerRight)
                    .foregroundStyle(Color.white.opacity(0.22))
            }
            .font(.system(size: 8.2, weight: .medium, design: .rounded))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 12)
        .padding(.top, 10)
        .padding(.bottom, 9)
        .frame(width: 260, height: 112, alignment: .topLeading)
    }

    private func bytesText(_ bytes: UInt64) -> String {
        String(format: "%.1f", Double(bytes) / 1_073_741_824)
    }

    private func totalText(_ bytes: UInt64) -> String {
        String(format: "%.0f", Double(bytes) / 1_073_741_824)
    }
}

// MARK: - Music

private struct MusicTrackWing: View {
    let title: String
    let artwork: NSImage?
    let isPlaying: Bool
    let tint: Color

    var body: some View {
        HStack(spacing: 8) {
            RotatingArtwork(image: artwork, isPlaying: isPlaying, tint: tint, size: 22)

            MarqueeText(
                text: title.isEmpty ? "未在播放" : title,
                fontSize: 11.5,
                weight: .semibold,
                color: Color.white.opacity(title.isEmpty ? 0.42 : 0.92),
                animating: isPlaying
            )
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct MusicLyricsWing: View {
    let lyric: String
    let isPlaying: Bool
    let tint: Color

    var body: some View {
        HStack(spacing: 8) {
            Capsule()
                .fill(tint.opacity(0.80))
                .frame(width: 2, height: 12)

            MarqueeText(
                text: lyric.isEmpty ? "暂无歌词" : lyric,
                fontSize: 10.5,
                weight: .medium,
                color: Color.white.opacity(0.72),
                animating: isPlaying
            )
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct MusicExpandedTopBar: View {
    let title: String
    let lyric: String
    let tint: Color
    let dimensions: IslandDimensions

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: "music.note")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(tint)

                MarqueeText(
                    text: title.isEmpty ? "未在播放" : title,
                    fontSize: 11.5,
                    weight: .semibold,
                    color: Color.white.opacity(title.isEmpty ? 0.42 : 0.92),
                    animating: !title.isEmpty
                )
            }
            .padding(.horizontal, 12)
            .frame(width: dimensions.leftWidth, height: dimensions.barHeight)

            Color.clear.frame(width: dimensions.cameraGap)

            HStack(spacing: 8) {
                Capsule()
                    .fill(tint.opacity(0.80))
                    .frame(width: 2, height: 12)

                MarqueeText(
                    text: lyric.isEmpty ? "暂无歌词" : lyric,
                    fontSize: 10.5,
                    weight: .medium,
                    color: Color.white.opacity(0.72),
                    animating: true
                )
            }
            .padding(.horizontal, 10)
            .frame(width: dimensions.rightWidth, height: dimensions.barHeight)
        }
    }
}

private struct MusicExpandedBody: View {
    @ObservedObject var nowPlaying: NowPlayingService
    let tint: Color

    var body: some View {
        VStack(spacing: 8) {
            RotatingArtwork(
                image: nowPlaying.state.artwork,
                isPlaying: nowPlaying.state.isPlaying,
                tint: tint,
                size: 62
            )

            MusicScrubber(nowPlaying: nowPlaying, tint: tint)
                .frame(width: 340)

            HStack(spacing: 22) {
                MediaControlButton(
                    systemName: "backward.fill",
                    size: 27,
                    tint: tint
                ) {
                    nowPlaying.previousTrack()
                }

                MediaControlButton(
                    systemName: nowPlaying.state.isPlaying ? "pause.fill" : "play.fill",
                    size: 34,
                    tint: tint,
                    prominent: true
                ) {
                    nowPlaying.togglePlayback()
                }

                MediaControlButton(
                    systemName: "forward.fill",
                    size: 27,
                    tint: tint
                ) {
                    nowPlaying.nextTrack()
                }
            }
            .disabled(!nowPlaying.state.hasTrack)
            .opacity(nowPlaying.state.hasTrack ? 1 : 0.4)
        }
        .padding(.top, 10)
        .padding(.bottom, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct MusicScrubber: View {
    @ObservedObject var nowPlaying: NowPlayingService
    let tint: Color

    @State private var draggingFraction: Double?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { _ in
            let duration = nowPlaying.state.duration
            let position = min(max(nowPlaying.state.currentPosition, 0), max(duration, 0))
            let fraction = draggingFraction ?? (duration > 0 ? position / duration : 0)

            VStack(spacing: 4) {
                GeometryReader { proxy in
                    let width = max(proxy.size.width, 1)
                    let thumbX = min(max(width * fraction, 0), width)

                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.white.opacity(0.12))
                            .frame(height: 4)

                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [tint.opacity(0.55), tint],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: max(2, thumbX), height: 4)

                        Circle()
                            .fill(Color.white)
                            .frame(width: 10, height: 10)
                            .shadow(color: tint.opacity(0.7), radius: 3)
                            .offset(x: min(max(thumbX - 5, 0), width - 10))
                    }
                    .frame(height: 12)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                guard duration > 0 else { return }
                                draggingFraction = ScrubberMath.fraction(x: value.location.x, width: width)
                            }
                            .onEnded { _ in
                                guard duration > 0, let fraction = draggingFraction else {
                                    draggingFraction = nil
                                    return
                                }
                                nowPlaying.seek(to: ScrubberMath.time(fraction: fraction, duration: duration))
                                draggingFraction = nil
                            }
                    )
                }
                .frame(height: 12)

                HStack {
                    Text(formatTime(draggingFraction.map { $0 * duration } ?? position))
                    Spacer()
                    Text(formatTime(duration))
                }
                .font(.system(size: 8, weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Color.white.opacity(0.32))
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("播放进度")
    }

    private func formatTime(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0:00" }
        let total = Int(seconds.rounded())
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

private struct MediaControlButton: View {
    let systemName: String
    let size: CGFloat
    let tint: Color
    var prominent: Bool = false
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(prominent ? tint.opacity(0.20) : Color.white.opacity(hovering ? 0.10 : 0.045))
                    .overlay {
                        Circle()
                            .strokeBorder(
                                prominent ? tint.opacity(0.55) : Color.white.opacity(0.08),
                                lineWidth: 0.8
                            )
                    }

                Image(systemName: systemName)
                    .font(.system(size: size * 0.38, weight: .semibold))
                    .foregroundStyle(prominent ? tint : Color.white.opacity(0.82))
                    .contentTransition(.symbolEffect(.replace))
                    .animation(.spring(response: 0.25, dampingFraction: 0.7), value: systemName)
                    .offset(x: systemName == "play.fill" ? 1 : 0)
            }
            .frame(width: size, height: size)
            .contentShape(Circle())
            .scaleEffect(hovering ? 1.06 : 1.0)
            .shadow(color: prominent ? tint.opacity(hovering ? 0.36 : 0.16) : .clear, radius: 6)
            .animation(.spring(response: 0.26, dampingFraction: 0.7), value: hovering)
        }
        .buttonStyle(MusicControlButtonStyle())
        .onHover { hovering = $0 }
        .accessibilityLabel(accessibilityName)
    }

    private var accessibilityName: String {
        switch systemName {
        case "backward.fill": return "上一首"
        case "forward.fill": return "下一首"
        case "pause.fill": return "暂停"
        default: return "播放"
        }
    }
}

private struct MusicControlButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.86 : 1.0)
            .animation(.spring(response: 0.20, dampingFraction: 0.62), value: configuration.isPressed)
    }
}

private struct RotatingArtwork: View {
    let image: NSImage?
    let isPlaying: Bool
    let tint: Color
    let size: CGFloat

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: !isPlaying)) { context in
            let angle = isPlaying
                ? context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 8) / 8 * 360
                : 0

            ZStack {
                if let image {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [tint.opacity(0.65), tint.opacity(0.16)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .overlay {
                            Image(systemName: "music.note")
                                .font(.system(size: size * 0.42, weight: .bold))
                                .foregroundStyle(Color.white.opacity(0.9))
                        }
                }

                Circle()
                    .fill(Color.black.opacity(0.72))
                    .frame(width: max(3, size * 0.16), height: max(3, size * 0.16))
            }
            .frame(width: size, height: size)
            .clipShape(Circle())
            .overlay {
                Circle()
                    .strokeBorder(Color.white.opacity(0.15), lineWidth: 0.7)
            }
            .rotationEffect(.degrees(angle))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Bluetooth

private struct EventDeviceWing: View {
    let symbol: String
    let eyebrow: String
    let title: String
    let tint: Color

    var body: some View {
        HStack(spacing: 8) {
            PulsingDeviceIcon(symbol: symbol, tint: tint)

            VStack(alignment: .leading, spacing: 1) {
                Text(eyebrow)
                    .font(.system(size: 8, weight: .medium, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.36))
                MarqueeText(
                    text: title,
                    fontSize: 11,
                    weight: .semibold,
                    color: Color.white.opacity(0.9),
                    animating: true
                )
            }
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct NetworkStatusWing: View {
    let tint: Color
    @State private var appeared = false

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(tint)
                .scaleEffect(appeared ? 1 : 0.55)
                .opacity(appeared ? 1 : 0.2)

            Text("已联网")
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.72))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.65)) {
                appeared = true
            }
        }
    }
}

private struct PulsingDeviceIcon: View {
    let symbol: String
    let tint: Color
    @State private var pulse = false

    var body: some View {
        ZStack {
            Circle()
                .stroke(tint.opacity(0.35), lineWidth: 1)
                .frame(width: 25, height: 25)
                .scaleEffect(pulse ? 1.35 : 0.82)
                .opacity(pulse ? 0 : 0.8)

            Circle()
                .fill(tint.opacity(0.14))
                .frame(width: 22, height: 22)

            Image(systemName: symbol)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(tint)
                .scaleEffect(pulse ? 1.04 : 0.96)
        }
        .frame(width: 22, height: 22)
        .onAppear {
            withAnimation(.easeOut(duration: 1.15).repeatForever(autoreverses: false)) {
                pulse = true
            }
        }
        .accessibilityHidden(true)
    }
}

private struct EventBatteryWing: View {
    let battery: Int?
    let tint: Color
    let unknownText: String

    @State private var animatedBattery: Double = 0

    private var target: Double {
        Double(battery ?? 0)
    }

    var body: some View {
        Group {
            if battery == nil {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 11, weight: .semibold))
                        // 未知电量时使用中性色，避免被传入的告警色染成红色
                        .foregroundStyle(Color.white.opacity(0.75))
                    Text(unknownText)
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color.white.opacity(0.62))
                }
            } else {
                HStack(spacing: 8) {
                    BatteryGlyph(level: animatedBattery / 100, tint: tint)
                    AnimatedBatteryText(value: animatedBattery, tint: tint)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onAppear {
            animatedBattery = 0
            withAnimation(.easeOut(duration: 1.4)) {
                animatedBattery = target
            }
        }
        .onChange(of: battery) { _, newValue in
            guard let newValue else { return }
            withAnimation(.easeOut(duration: 0.7)) {
                animatedBattery = Double(newValue)
            }
        }
    }
}

private struct BatteryGlyph: View {
    let level: Double
    let tint: Color

    var body: some View {
        HStack(spacing: 1.5) {
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.24), lineWidth: 1)
                    RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                        .fill(tint)
                        .frame(width: max(1, (proxy.size.width - 4) * min(max(level, 0), 1)))
                        .padding(2)
                }
            }
            .frame(width: 25, height: 12)

            Capsule()
                .fill(Color.white.opacity(0.22))
                .frame(width: 2, height: 5)
        }
        .frame(width: 29, height: 14)
        .accessibilityHidden(true)
    }
}

#if compiler(>=6.2)
// 隔离一致性（Swift 6.2+）：避免 Swift 6 严格并发下的跨 actor 一致性错误。
private struct AnimatedBatteryText: View, @MainActor Animatable {
    var value: Double
    let tint: Color

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        Text("\(Int(value.rounded()))%")
            .font(.system(size: 13.5, weight: .bold, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(tint)
    }
}
#else
// 旧工具链（Swift 5.x）：沿用普通一致性，保持源码可构建。
private struct AnimatedBatteryText: View, Animatable {
    var value: Double
    let tint: Color

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        Text("\(Int(value.rounded()))%")
            .font(.system(size: 13.5, weight: .bold, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(tint)
    }
}
#endif

// MARK: - Marquee

private struct MarqueeText: View {
    let text: String
    let fontSize: CGFloat
    let weight: Font.Weight
    let color: Color
    let animating: Bool

    @State private var offset: CGFloat = 0
    private let gap: CGFloat = 28

    private var displayText: String {
        text.replacingOccurrences(of: "\n", with: " ")
    }

    var body: some View {
        GeometryReader { proxy in
            let width = max(proxy.size.width, 1)
            let measured = measuredWidth
            let scrolling = animating && measured > width
            let distance = measured + gap

            Group {
                if scrolling {
                    HStack(spacing: gap) {
                        label.fixedSize()
                        label.fixedSize()
                    }
                    .offset(x: offset)
                    .onAppear {
                        guard distance > 0 else { return }
                        offset = 0
                        DispatchQueue.main.async {
                            withAnimation(
                                .linear(duration: max(4, Double(distance) / 34))
                                .repeatForever(autoreverses: false)
                            ) {
                                offset = -distance
                            }
                        }
                    }
                } else {
                    label
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(width: width, alignment: .leading)
                }
            }
            .frame(width: width, height: proxy.size.height, alignment: .leading)
            .clipped()
        }
        .id(displayText + (animating ? "|on" : "|off"))
        .accessibilityHidden(false)
    }

    private var label: some View {
        Text(displayText)
            .font(.system(size: fontSize, weight: weight, design: .rounded))
            .foregroundStyle(color)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
    }

    // 实际渲染使用 .rounded 设计，与 NSFont 的系统字体不同，测量宽度只是近似值。
    private var measuredWidth: CGFloat {
        let font = NSFont.systemFont(ofSize: fontSize, weight: nsWeight)
        let width = (displayText as NSString).size(withAttributes: [.font: font]).width
        return ceil(width) + 6
    }

    private var nsWeight: NSFont.Weight {
        switch weight {
        case .ultraLight: return .ultraLight
        case .thin: return .thin
        case .light: return .light
        case .regular: return .regular
        case .medium: return .medium
        case .semibold: return .semibold
        case .bold: return .bold
        case .heavy: return .heavy
        case .black: return .black
        default: return .regular
        }
    }
}

// MARK: - Camera edge gradient

/// 靠近摄像头的一侧渐变为黑色，外侧保留当前界面的强调色。
private struct CameraEdgeBackdrop: View {
    let tint: Color
    let side: WingSide

    var body: some View {
        ZStack {
            LinearGradient(
                stops: stops,
                startPoint: .leading,
                endPoint: .trailing
            )

            RadialGradient(
                colors: [tint.opacity(0.10), .clear],
                center: side == .cpu
                    ? UnitPoint(x: 0.16, y: 0.35)
                    : UnitPoint(x: 0.84, y: 0.35),
                startRadius: 0,
                endRadius: 160
            )
        }
    }

    private var stops: [Gradient.Stop] {
        switch side {
        case .cpu:
            return [
                .init(color: tint.opacity(0.24), location: 0.00),
                .init(color: tint.opacity(0.20), location: 0.24),
                .init(color: .black, location: 0.76),
                .init(color: .black, location: 1.00)
            ]
        case .memory:
            return [
                .init(color: .black, location: 0.00),
                .init(color: .black, location: 0.24),
                .init(color: tint.opacity(0.20), location: 0.76),
                .init(color: tint.opacity(0.24), location: 1.00)
            ]
        }
    }
}

// MARK: - Small components

private struct LiveDot: View {
    let color: Color
    let size: CGFloat

    var body: some View {
        ZStack {
            Circle()
                .fill(color.opacity(0.16))
                .frame(width: size, height: size)
            Circle()
                .fill(color)
                .frame(width: size * 0.38, height: size * 0.38)
                .shadow(color: color.opacity(0.8), radius: 3)
        }
        .accessibilityHidden(true)
    }
}

private struct ProgressBar: View {
    let value: Double
    let tint: Color

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.08))
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [tint.opacity(0.45), tint],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: max(2, proxy.size.width * min(max(value, 0), 1)))
            }
        }
        .accessibilityHidden(true)
    }
}

private struct Sparkline: View {
    let values: [Double]
    let tint: Color

    var body: some View {
        GeometryReader { proxy in
            let points = makePoints(in: proxy.size)

            ZStack {
                if points.count > 1 {
                    Path { path in
                        path.move(to: CGPoint(x: 0, y: proxy.size.height - 1))
                        path.addLine(to: CGPoint(x: proxy.size.width, y: proxy.size.height - 1))
                    }
                    .stroke(Color.white.opacity(0.055), style: StrokeStyle(lineWidth: 0.6, dash: [2, 3]))

                    linePath(points: points)
                        .stroke(
                            LinearGradient(
                                colors: [tint.opacity(0.45), tint],
                                startPoint: .leading,
                                endPoint: .trailing
                            ),
                            style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round)
                        )

                    if let last = points.last {
                        Circle()
                            .fill(tint)
                            .frame(width: 3.5, height: 3.5)
                            .position(last)
                            .shadow(color: tint.opacity(0.8), radius: 3)
                    }
                }
            }
        }
        .animation(.easeOut(duration: 0.35), value: values)
        .accessibilityHidden(true)
    }

    private func makePoints(in size: CGSize) -> [CGPoint] {
        let visible = Array(values.suffix(44))
        guard visible.count > 1 else { return [] }

        let step = size.width / CGFloat(visible.count - 1)
        let usableHeight = max(1, size.height - 4)

        return visible.enumerated().map { index, value in
            let normalized = min(max(value, 0), 1)
            return CGPoint(
                x: CGFloat(index) * step,
                y: size.height - CGFloat(normalized) * usableHeight - 2
            )
        }
    }

    private func linePath(points: [CGPoint]) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: first)
        for point in points.dropFirst() {
            path.addLine(to: point)
        }
        return path
    }
}
