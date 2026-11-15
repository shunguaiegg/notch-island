import AppKit
import Combine
import Foundation

enum IslandMode: Equatable {
    case system
    case music
    case bluetooth
    case power
    case network
}

@MainActor
final class IslandViewModel: ObservableObject {
    @Published var mode: IslandMode = .system
    @Published var nowPlaying = NowPlayingState()
    @Published var lyricText = "暂无歌词"
    @Published var bluetoothBanner: BluetoothBanner?
    @Published var powerBanner: PowerBanner?
    @Published var networkBanner: NetworkBanner?
    @Published var lyricsEnabled = true
    @Published var showDetails = false
    @Published var zoomProgress: CGFloat = 0
    @Published var cameraGap: CGFloat = 179
    @Published var barHeight: CGFloat = 32

    let monitor: StatsMonitor
    let ui: WingUIState

    var isExpanded: Bool {
        switch mode {
        case .system, .music:
            return ui.isExpanded
        case .bluetooth, .power, .network:
            return false
        }
    }

    init(monitor: StatsMonitor, ui: WingUIState) {
        self.monitor = monitor
        self.ui = ui
        lyricsEnabled = true
    }
}
