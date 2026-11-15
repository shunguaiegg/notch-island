import Combine
import Foundation
import ServiceManagement

@MainActor
final class LaunchAtLoginManager: ObservableObject {

    @Published private(set) var isEnabled = false
    @Published private(set) var errorMessage: String?
    @Published private(set) var requiresApproval = false

    init() {
        refresh()
    }

    func refresh() {
        switch SMAppService.mainApp.status {
        case .enabled:
            isEnabled = true
            requiresApproval = false
            errorMessage = nil
        case .requiresApproval:
            isEnabled = true
            requiresApproval = true
            errorMessage = "需要在“系统设置 → 通用 → 登录项”中允许灵动岛。"
        case .notRegistered:
            isEnabled = false
            requiresApproval = false
            errorMessage = nil
        case .notFound:
            isEnabled = false
            requiresApproval = false
            errorMessage = "请先将应用移动到“应用程序”文件夹，再打开此开关。"
        @unknown default:
            isEnabled = false
            requiresApproval = false
            errorMessage = "无法读取开机启动状态。"
        }
    }

    func setEnabled(_ enabled: Bool) {
        guard enabled != isEnabled || requiresApproval else {
            refresh()
            return
        }

        errorMessage = nil
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            errorMessage = "设置失败：\(error.localizedDescription)"
        }

        refresh()
    }

    func openLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}
