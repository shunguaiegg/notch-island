import Combine
import Foundation
import Network

struct NetworkBanner: Identifiable, Equatable {
    let id = UUID()
    let title: String
    let symbol: String
    let startedAt = Date()
}

@MainActor
final class NetworkMonitor: ObservableObject {

    @Published private(set) var banner: NetworkBanner?

    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "dynamic-island.network-monitor")
    private var lastSatisfied: Bool?
    private var clearWorkItem: DispatchWorkItem?

    init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let satisfied = path.status == .satisfied
            let symbol: String
            let title: String

            if path.usesInterfaceType(.wifi) {
                symbol = "wifi"
                title = "Wi-Fi 已连接"
            } else if path.usesInterfaceType(.wiredEthernet) {
                symbol = "network"
                title = "以太网已连接"
            } else if path.usesInterfaceType(.cellular) {
                symbol = "cellularbars"
                title = "蜂窝网络已连接"
            } else {
                symbol = "network"
                title = "网络已连接"
            }

            DispatchQueue.main.async {
                self?.handle(satisfied: satisfied, title: title, symbol: symbol)
            }
        }
        monitor.start(queue: queue)
    }

    func stop() {
        monitor.cancel()
        clearWorkItem?.cancel()
    }

    private func handle(satisfied: Bool, title: String, symbol: String) {
        let previous = lastSatisfied
        lastSatisfied = satisfied

        // 第一次回调只记录当前状态，不在启动时弹出提示。
        guard let previous else { return }
        guard satisfied, !previous else { return }

        showBanner(title: title, symbol: symbol)
    }

    private func showBanner(title: String, symbol: String) {
        clearWorkItem?.cancel()

        let banner = NetworkBanner(title: title, symbol: symbol)
        self.banner = banner

        let work = DispatchWorkItem { [weak self] in
            guard let self, self.banner?.id == banner.id else { return }
            self.banner = nil
        }
        clearWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 5.0, execute: work)
    }
}
