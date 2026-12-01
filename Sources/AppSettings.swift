import Combine
import Foundation

enum DisplayStyle: String, CaseIterable, Identifiable {
    case auto
    case system
    case music

    var id: String { rawValue }

    var title: String {
        switch self {
        case .auto: return "自动"
        case .system: return "系统监测"
        case .music: return "音乐显示"
        }
    }

    var menuTitle: String {
        switch self {
        case .auto: return "自动（歌曲优先）"
        case .system: return "锁定系统监测"
        case .music: return "锁定音乐显示"
        }
    }

    var detail: String {
        switch self {
        case .auto: return "播放音乐时显示歌曲与歌词，否则显示 CPU / 内存。"
        case .system: return "始终显示 CPU / 内存，不被音乐播放打断。"
        case .music: return "始终显示歌曲与歌词；没有播放时显示待机状态。"
        }
    }
}

@MainActor
final class AppSettings: ObservableObject {

    @Published var styleMode: DisplayStyle {
        didSet { defaults.set(styleMode.rawValue, forKey: Keys.styleMode) }
    }

    @Published var bluetoothBannerEnabled: Bool {
        didSet { defaults.set(bluetoothBannerEnabled, forKey: Keys.bluetoothBanner) }
    }

    @Published var lyricsEnabled: Bool {
        didSet { defaults.set(lyricsEnabled, forKey: Keys.lyrics) }
    }

    @Published var refreshInterval: Double {
        didSet { defaults.set(refreshInterval, forKey: Keys.refreshInterval) }
    }

    private let defaults: UserDefaults

    private enum Keys {
        static let styleMode = "styleMode"
        static let bluetoothBanner = "bluetoothBannerEnabled"
        static let lyrics = "lyricsEnabled"
        static let refreshInterval = "refreshInterval"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        styleMode = DisplayStyle(rawValue: defaults.string(forKey: Keys.styleMode) ?? "") ?? .auto
        bluetoothBannerEnabled = defaults.object(forKey: Keys.bluetoothBanner) as? Bool ?? true
        lyricsEnabled = defaults.object(forKey: Keys.lyrics) as? Bool ?? false

        let storedInterval = defaults.double(forKey: Keys.refreshInterval)
        refreshInterval = storedInterval > 0 ? storedInterval : 1.0
    }
}
