import Foundation
import CallKit
import AVFoundation
import UIKit

/// 来电式全屏提醒（CallKit）
///
/// 系统来电式提醒使用已有的 CallKit 路径。来电样式由 iOS 决定，
/// 可能是全屏或横幅，App 无法设定全屏优先级；也不能在其他 App 上自定义滑动控件。
/// 该项目为本机自签测试；CallKit 原本设计用于真实通话，非通话使用可能受系统或审核限制。
final class CallAlarm: NSObject, CXProviderDelegate {
    static let shared = CallAlarm()

    /// 用户点了「接听」
    var onAnswer: (() -> Void)?
    /// 用户点了「拒绝」
    var onDecline: (() -> Void)?
    /// 系统不允许上报名下来电（例如开了勿扰 / 被限制）
    var onFailed: (() -> Void)?
    var onPresented: (() -> Void)?

    private var provider: CXProvider?
    private var providerUsesRingtone: Bool?
    private var activeCallID: UUID?

    /// 当前是否正在以来电样式提醒
    var isRinging: Bool { activeCallID != nil }

    private override init() {
        super.init()
    }

    private func providerInstance(ring: Bool) -> CXProvider {
        if let provider, providerUsesRingtone == ring { return provider }
        let previous = provider
        provider = nil
        previous?.invalidate()
        let config = CXProviderConfiguration(localizedName: "盯播提醒")
        config.supportsVideo = false
        config.includesCallsInRecents = false
        config.maximumCallGroups = 1
        config.maximumCallsPerCallGroup = 1
        config.supportedHandleTypes = [.generic]
        // CallKit 官方仅支持 App bundle 铃声资源；导入的自定义铃声改走通知。
        config.ringtoneSound = ring ? RingtoneChoice.reflection.fileName : "silence.wav"
        let created = CXProvider(configuration: config)
        created.setDelegate(self, queue: .main)
        provider = created
        providerUsesRingtone = ring
        return created
    }

    /// 上报一个「来电」。返回是否成功发起（系统拒绝会走 onFailed）
    @discardableResult
    func reportIncoming(callerName: String, ring: Bool) -> Bool {
        guard activeCallID == nil else { return true }
        let provider = providerInstance(ring: ring)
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
            Task { @MainActor [weak self] in
                guard let self, self.activeCallID == id else { return }
                if error != nil {
                    self.activeCallID = nil
                    self.onFailed?()
                } else {
                    self.onPresented?()
                }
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
        guard self.provider === provider else { return }
        let hadCall = activeCallID != nil
        activeCallID = nil
        if hadCall { onFailed?() }
    }

    func provider(_ provider: CXProvider, perform action: CXAnswerCallAction) {
        guard self.provider === provider, activeCallID == action.callUUID else {
            action.fail()
            return
        }
        let id = action.callUUID
        activeCallID = nil
        action.fulfill()
        // 无真实通话，接听后结束系统来电；iOS 并不保证自动打开盯播。
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak provider] in
            provider?.reportCall(with: id, endedAt: Date(), reason: .remoteEnded)
        }
        onAnswer?()
    }

    func provider(_ provider: CXProvider, perform action: CXEndCallAction) {
        guard self.provider === provider, activeCallID == action.callUUID else {
            action.fulfill()
            return
        }
        activeCallID = nil
        action.fulfill()
        onDecline?()
    }

    func provider(_ provider: CXProvider, didActivate audioSession: AVAudioSession) {
        // 没有真实通话内容；不接管系统的铃声或通话音频会话。
    }
}

