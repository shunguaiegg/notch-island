import Foundation
import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var launchAtLogin: LaunchAtLoginManager

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.4.0"
    }

    var body: some View {
        Form {
            Section("显示样式") {
                Picker("模式", selection: $settings.styleMode) {
                    ForEach(DisplayStyle.allCases) { style in
                        Text(style.title).tag(style)
                    }
                }
                .pickerStyle(.segmented)

                Text(settings.styleMode.detail)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            Section("显示内容") {
                Toggle("蓝牙监测与连接提示（5 秒）", isOn: $settings.bluetoothBannerEnabled)
                Toggle("显示在线歌词", isOn: $settings.lyricsEnabled)

                Text("歌词查询只发送歌曲名、歌手、专辑和时长到 lrclib.net。")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
            }

            Section("开机启动") {
                Toggle(
                    "开机时自动启动",
                    isOn: Binding(
                        get: { launchAtLogin.isEnabled },
                        set: { launchAtLogin.setEnabled($0) }
                    )
                )

                Text("需要将灵动岛放在“应用程序”文件夹中。")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)

                if let message = launchAtLogin.errorMessage {
                    Text(message)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)

                    if launchAtLogin.requiresApproval {
                        Button("打开登录项设置") {
                            launchAtLogin.openLoginItemsSettings()
                        }
                        .buttonStyle(.link)
                        .font(.system(size: 10.5))
                    }
                }
            }

            Section("系统监测") {
                Picker("刷新频率", selection: $settings.refreshInterval) {
                    Text("0.5 秒").tag(0.5)
                    Text("1 秒").tag(1.0)
                    Text("2 秒").tag(2.0)
                    Text("5 秒").tag(5.0)
                }

                Text("当前歌词自动匹配，时间轴来自 LRCLIB；没有匹配时会显示纯音乐或暂无歌词。")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
            }

            Section {
                HStack {
                    Text("灵动岛 \(appVersion)")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.tertiary)
                    Spacer()
                    Text("macOS 14+")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 430, height: 660)
        .preferredColorScheme(.dark)
    }
}
