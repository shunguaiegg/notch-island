import AppKit
import SwiftUI

enum WingSide: String, CaseIterable, Identifiable {
    case cpu
    case memory

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cpu: return "CPU"
        case .memory: return "内存"
        }
    }

    var detailTitle: String {
        switch self {
        case .cpu: return "处理器"
        case .memory: return "内存"
        }
    }

    var icon: String {
        switch self {
        case .cpu: return "cpu"
        case .memory: return "memorychip"
        }
    }
}

struct IslandDimensions {
    let leftWidth: CGFloat
    let rightWidth: CGFloat
    let cameraGap: CGFloat
    let barHeight: CGFloat
    let height: CGFloat

    var width: CGFloat { leftWidth + cameraGap + rightWidth }
}

enum IslandLayout {
    static let systemCompactSide: CGFloat = 128
    static let musicSide: CGFloat = 228
    static let bluetoothLeft: CGFloat = 218
    static let bluetoothRight: CGFloat = 154
    static let systemExpandedSide: CGFloat = 268
    static let systemExpandedHeight: CGFloat = 112
    static let musicExpandedHeight: CGFloat = 200

    static func dimensions(
        mode: IslandMode,
        expanded: Bool,
        cameraGap: CGFloat,
        barHeight: CGFloat
    ) -> IslandDimensions {
        switch mode {
        case .system:
            if expanded {
                return IslandDimensions(
                    leftWidth: systemExpandedSide,
                    rightWidth: systemExpandedSide,
                    cameraGap: cameraGap,
                    barHeight: barHeight,
                    height: systemExpandedHeight
                )
            }
            return IslandDimensions(
                leftWidth: systemCompactSide,
                rightWidth: systemCompactSide,
                cameraGap: cameraGap,
                barHeight: barHeight,
                height: barHeight
            )

        case .music:
            return IslandDimensions(
                leftWidth: musicSide,
                rightWidth: musicSide,
                cameraGap: cameraGap,
                barHeight: barHeight,
                height: expanded ? musicExpandedHeight : barHeight
            )

        case .bluetooth, .power, .network:
            return IslandDimensions(
                leftWidth: bluetoothLeft,
                rightWidth: bluetoothRight,
                cameraGap: cameraGap,
                barHeight: barHeight,
                height: barHeight
            )
        }
    }
}

enum ScreenGeometry {

    static func hasCameraHousing(_ screen: NSScreen) -> Bool {
        let inset = screen.safeAreaInsets.top
        guard inset > 0 else { return false }
        return screen.auxiliaryTopLeftArea != nil && screen.auxiliaryTopRightArea != nil
    }

    static func screenID(_ screen: NSScreen) -> CGDirectDisplayID? {
        let key = NSDeviceDescriptionKey("NSScreenNumber")
        return (screen.deviceDescription[key] as? NSNumber).map { CGDirectDisplayID($0.uint32Value) }
    }

    static func screen(withID id: CGDirectDisplayID?) -> NSScreen? {
        guard let id else { return nil }
        return NSScreen.screens.first { screenID($0) == id }
    }

    static func screenUnderMouse() -> NSScreen? {
        let location = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(location, $0.frame, false) }
    }
}

/// 一整条贴着屏幕顶部的黑色区域：左右两侧内容，中间与摄像头黑色区域重合。
struct IslandGeometry {
    let screen: NSScreen
    let hasNotch: Bool
    let cameraGap: CGFloat
    let barHeight: CGFloat
    let centerX: CGFloat

    static func current(for screen: NSScreen) -> IslandGeometry {
        if
            ScreenGeometry.hasCameraHousing(screen),
            let left = screen.auxiliaryTopLeftArea,
            let right = screen.auxiliaryTopRightArea
        {
            let gap = max(40, right.minX - left.maxX)
            let barHeight = max(30, screen.safeAreaInsets.top)
            return IslandGeometry(
                screen: screen,
                hasNotch: true,
                cameraGap: gap,
                barHeight: barHeight,
                centerX: (left.maxX + right.minX) / 2
            )
        }

        return IslandGeometry(
            screen: screen,
            hasNotch: false,
            cameraGap: 160,
            barHeight: 32,
            centerX: screen.frame.midX
        )
    }

    func frame(mode: IslandMode, expanded: Bool) -> NSRect {
        let dimensions = IslandLayout.dimensions(
            mode: mode,
            expanded: expanded,
            cameraGap: cameraGap,
            barHeight: barHeight
        )

        let width = dimensions.width
        let gapOffset = dimensions.leftWidth + dimensions.cameraGap / 2
        let minX = screen.frame.minX + 2
        let maxX = screen.frame.maxX - width - 2
        let x = min(max(centerX - gapOffset, minX), maxX)

        return NSRect(
            x: x,
            y: screen.frame.maxY - dimensions.height,
            width: width,
            height: dimensions.height
        )
    }
}

final class IslandPanel: NSPanel {

    init(size: CGSize) {
        super.init(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isFloatingPanel = true
        // 压住覆盖菜单栏的全屏应用，同时低于系统菜单、通知与弹窗。
        level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 2)
        becomesKeyOnlyIfNeeded = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isMovable = false
        isMovableByWindowBackground = false
        animationBehavior = .none
        collectionBehavior = [
            .canJoinAllSpaces,
            .stationary,
            .fullScreenAuxiliary,
            .ignoresCycle
        ]
        ignoresMouseEvents = false
        isExcludedFromWindowsMenu = true
        acceptsMouseMovedEvents = true
    }

    // 展开音乐时包含可点击的播放控制，需要可以成为 key window；
    // .nonactivatingPanel 仍然不会把 App 带到前台。
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }
}

/// 保证第一次点击就到达 SwiftUI 控件，而不是只激活窗口。
final class IslandHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }
}
