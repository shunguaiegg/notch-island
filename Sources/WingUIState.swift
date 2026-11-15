import Combine
import Foundation

/// 单侧翼片（CPU 或内存）的悬停展开状态。
/// 只响应鼠标悬停，不固定、不抢焦点。
@MainActor
final class WingUIState: ObservableObject {

    @Published private(set) var isExpanded = false

    var onExpansionChanged: ((Bool) -> Void)?

    private var isHovering = false
    private var collapseWorkItem: DispatchWorkItem?
    private let collapseDelay: TimeInterval = 0.14

    func setHovering(_ hovering: Bool) {
        guard hovering != isHovering else { return }
        isHovering = hovering

        if hovering {
            cancelScheduledCollapse()
            setExpanded(true)
        } else {
            scheduleCollapse()
        }
    }

    func resetInteraction() {
        isHovering = false
        cancelScheduledCollapse()
        setExpanded(false)
    }

    private func setExpanded(_ expanded: Bool) {
        guard expanded != isExpanded else { return }
        isExpanded = expanded
        onExpansionChanged?(expanded)
    }

    private func scheduleCollapse() {
        cancelScheduledCollapse()
        let work = DispatchWorkItem { [weak self] in
            self?.setExpanded(false)
        }
        collapseWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + collapseDelay, execute: work)
    }

    private func cancelScheduledCollapse() {
        collapseWorkItem?.cancel()
        collapseWorkItem = nil
    }
}
