import Foundation
import AVFoundation
import AudioToolbox
import UIKit
import Combine

/// 声音三件事：
/// 1. 后台保活：循环播放静音 wav（mixWithOthers，不打断直播声音），切到直播 App 后宿主仍存活；
/// 2. 下播闹钟：循环播放铃声（playback 分类，静音键下也响）+ 连续振动；
/// 3. 测试提醒：约 4 秒后自动停，结束后恢复保活。
@MainActor
final class AlarmPlayer: ObservableObject {
    static let shared = AlarmPlayer()

    @Published private(set) var isAlarming = false
    @Published private(set) var isKeepingAlive = false
    @Published private(set) var currentRingtone: Ringtone?

    private var alarmPlayer: AVAudioPlayer?
    private var keepAlivePlayer: AVAudioPlayer?
    private var vibrateTimer: Timer?
    private var fallbackTimer: Timer?
    private var testTask: Task<Void, Never>?

    private init() {}

    // MARK: - 后台保活

    func startKeepAlive() {
        guard !isKeepingAlive, !isAlarming else { return }
        guard let url = Bundle.main.url(forResource: "silence", withExtension: "wav") else { return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
            let player = try AVAudioPlayer(contentsOf: url)
            player.numberOfLoops = -1
            player.volume = 1.0
            player.prepareToPlay()
            player.play()
            keepAlivePlayer = player
            isKeepingAlive = true
        } catch {
            isKeepingAlive = false
        }
    }

    func stopKeepAlive() {
        keepAlivePlayer?.stop()
        keepAlivePlayer = nil
        isKeepingAlive = false
    }

    // MARK: - 闹钟

    func startAlarm(ringtone: Ringtone, ring: Bool, vibrate: Bool) {
        stopKeepAlive()
        stopAlarm(reactivate: false)
        guard ring || vibrate else { return }
        isAlarming = true
        currentRingtone = ringtone

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [])
            try session.setActive(true)
        } catch {
            // 即便会话配置失败，下面的系统提示音仍会尝试发声
        }

        if ring {
            if let url = Bundle.main.url(forResource: ringtone.resource, withExtension: "wav"),
               let player = try? AVAudioPlayer(contentsOf: url) {
                player.numberOfLoops = -1
                player.volume = 1.0
                player.prepareToPlay()
                player.play()
                alarmPlayer = player
            } else {
                AudioServicesPlaySystemSound(1005)
                fallbackTimer = Timer.scheduledTimer(withTimeInterval: 1.4, repeats: true) { _ in
                    AudioServicesPlaySystemSound(1005)
                }
            }
        }

        if vibrate {
            AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
            vibrateTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { _ in
                AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
            }
        }
    }

    func stopAlarm(reactivate: Bool = true) {
        alarmPlayer?.stop()
        alarmPlayer = nil
        fallbackTimer?.invalidate()
        fallbackTimer = nil
        vibrateTimer?.invalidate()
        vibrateTimer = nil
        testTask?.cancel()
        testTask = nil
        isAlarming = false
        currentRingtone = nil
        if reactivate {
            try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
        }
    }

    /// 试听：约 4 秒后自动停；若之前正在保活则恢复保活
    func preview(ringtone: Ringtone, ring: Bool, vibrate: Bool) {
        let wasKeepingAlive = isKeepingAlive
        stopAlarm()
        startAlarm(ringtone: ringtone, ring: ring, vibrate: vibrate)
        testTask?.cancel()
        testTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard !Task.isCancelled else { return }
            guard let self else { return }
            self.stopAlarm()
            if wasKeepingAlive {
                self.startKeepAlive()
            }
        }
    }
}
