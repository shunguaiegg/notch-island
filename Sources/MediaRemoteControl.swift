import CoreFoundation
import Foundation

/// 通过 MediaRemote 的播放控制函数发送「上一首 / 播放暂停 / 下一首 / 跳转」。
/// 读取正在播放信息走 Perl 适配器；控制命令可以直接在本进程调用。
/// 仅由 @MainActor 的 NowPlayingService 使用，这里同样隔离到主线程。
@MainActor
final class MediaRemoteControl {

    static let shared = MediaRemoteControl()

    private var bundle: CFBundle?
    private var sendCommand: (@convention(c) (Int32, CFDictionary?) -> UInt8)?
    private var setElapsedTime: (@convention(c) (Double) -> Void)?

    private init() {
        let path = "/System/Library/PrivateFrameworks/MediaRemote.framework"
        guard
            let bundle = CFBundleCreate(
                kCFAllocatorDefault,
                URL(fileURLWithPath: path) as CFURL
            )
        else { return }

        self.bundle = bundle

        if let pointer = CFBundleGetFunctionPointerForName(
            bundle,
            "MRMediaRemoteSendCommand" as CFString
        ) {
            sendCommand = unsafeBitCast(
                pointer,
                to: (@convention(c) (Int32, CFDictionary?) -> UInt8).self
            )
        }

        if let pointer = CFBundleGetFunctionPointerForName(
            bundle,
            "MRMediaRemoteSetElapsedTime" as CFString
        ) {
            setElapsedTime = unsafeBitCast(
                pointer,
                to: (@convention(c) (Double) -> Void).self
            )
        }
    }

    func togglePlayPause() {
        _ = sendCommand?(2, nil)
    }

    func nextTrack() {
        _ = sendCommand?(4, nil)
    }

    func previousTrack() {
        _ = sendCommand?(5, nil)
    }

    func seek(to seconds: TimeInterval) {
        setElapsedTime?(max(0, seconds))
    }
}
