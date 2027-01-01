import Foundation
import CallKit
import AVFoundation
import UIKit

/// 来电式全屏提醒（CallKit）
///
/// 为什么需要它：iOS 不允许普通 App 在后台自己弹到前台。用户还在直播 App 里（或锁屏）时，
/// 普通本地通知只能出一条横幅；而 CallKit 上报的「来电」由系统在任何界面之上全屏弹出，
/// 并且用户接听时系统会把本 App 带到前台——这样下播提醒第一时间就是全屏可见的。
///
/// 设计取舍：
/// - 这是「提醒来电」，没有真实通话：接听后立刻上报结束，只借用它把 App 拉到前台；
/// - 响铃仍由 App 自己循环播放（`AlarmPlayer`，playback 分类、静音键下也响），
///   所以系统来电界面自身的铃声设为静音 `silence.wav`，避免两种铃声叠在一起；
/// - 用户点「拒绝」= 我看过了，停止本轮提醒；用户自己切回 App 则收起来电界面、保留自定义全屏页。
final class CallAlarm: NSObject, CXProviderDelegate {
    static let shared = CallAlarm()

    /// 用户点了「接听」
    var onAnswer: (() -> Void)?
    /// 用户点了「拒绝」
    var onDecline: (() -> Void)?
    /// 系统不允许上报名下来电（例如开了勿扰 / 被限制）
    var onFailed: (() -> Void)?

    private var provider: CXProvider?
    private var activeCallID: UUID?

    /// 当前是否正在以来电样式提醒
    var isRinging: Bool { activeCallID != nil }

    private override init() {
        super.init()
    }

    private func providerInstance() -> CXProvider {
        if let provider { return provider }
        let config = CXProviderConfiguration(localizedName: "盯播提醒")
        config.supportsVideo = false
        config.maximumCallGroups = 1
        config.maximumCallsPerCallGroup = 1
        config.supportedHandleTypes = [.generic]
        // 铃声由 App 自己循环播放；系统来电界面只负责「全屏弹出 + 震感」
        config.ringtoneSound = "silence.wav"
        let created = CXProvider(configuration: config)
        created.setDelegate(self, queue: .main)
        provider = created
        return created
    }

    /// 上报一个「来电」。返回是否成功发起（系统拒绝会走 onFailed）
    @discardableResult
    func reportIncoming(callerName: String) -> Bool {
        guard activeCallID == nil else { return true }
        let provider = providerInstance()
        let id = UUID()
        let update = CXCallUpdate()
        update.localizedCallerName = callerName
        update.remoteHandle = CXHandle(type: .generic, value: "盯播提醒")
        update.hasVideo = false
        update.supportsHolding = false
        update.supportsGrouping = false
        update.supportsUngrouping = false
        update.supportsDTMF = false
        activeCallID = id
        provider.reportNewIncomingCall(with: id, update: update) { [weak self] error in
            guard let error else { return }
            Task { @MainActor [weak self] in
                guard let self, self.activeCallID == id else { return }
                self.activeCallID = nil
                self.onFailed?()
                _ = error
            }
        }
        return true
    }

    /// 收起系统来电界面（用户回到 App / 停止响铃 / 开始新一轮）
    func dismiss() {
        guard let id = activeCallID else { return }
        activeCallID = nil
        provider?.reportCall(with: id, endedAt: Date(), reason: .remoteEnded)
    }

    // MARK: - CXProviderDelegate

    func providerDidReset(_ provider: CXProvider) {
        activeCallID = nil
    }

    func provider(_ provider: CXProvider, perform action: CXAnswerCallAction) {
        let id = activeCallID
        activeCallID = nil
        action.fulfill()
        if let id {
            // 提醒来电没有真实通话：接听后让系统把 App 带到前台，随即上报「已结束」
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
                self?.provider?.reportCall(with: id, endedAt: Date(), reason: .remoteEnded)
            }
        }
        onAnswer?()
    }

    func provider(_ provider: CXProvider, perform action: CXEndCallAction) {
        let wasRinging = activeCallID != nil
        activeCallID = nil
        action.fulfill()
        if wasRinging {
            onDecline?()
        }
    }

    func provider(_ provider: CXProvider, didActivate audioSession: AVAudioSession) {
        // 不用麦克风、也不走通话音频，只保证 App 自己的播放会话不被切走
        try? audioSession.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try? audioSession.setActive(true)
    }
}
