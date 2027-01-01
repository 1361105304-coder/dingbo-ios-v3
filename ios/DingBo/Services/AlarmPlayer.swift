import Foundation
import AVFoundation
import AudioToolbox
import Combine

/// 只处理原来的后台保活与振动，不再播放 App 自制铃音。
/// 真正的系统铃声由 CallKit 或本地通知播放。
@MainActor
final class AlarmPlayer: ObservableObject {
    static let shared = AlarmPlayer()

    @Published private(set) var isAlarming = false
    @Published private(set) var isKeepingAlive = false

    private var keepAlivePlayer: AVAudioPlayer?
    private var vibrateTimer: Timer?

    private init() {}

    // MARK: - 后台保活（静音，不作为提醒铃声）

    func startKeepAlive() {
        if let player = keepAlivePlayer, player.isPlaying { return }
        guard let url = Bundle.main.url(forResource: "silence", withExtension: "wav") else { return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
            let player = try AVAudioPlayer(contentsOf: url)
            player.numberOfLoops = -1
            player.volume = 1
            player.prepareToPlay()
            isKeepingAlive = player.play()
            keepAlivePlayer = player
        } catch {
            isKeepingAlive = false
        }
    }

    func stopKeepAlive() {
        keepAlivePlayer?.stop()
        keepAlivePlayer = nil
        isKeepingAlive = false
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
    }

    // MARK: - 振动

    func startAlarm(vibrate: Bool) {
        stopAlarm()
        isAlarming = true
        guard vibrate else { return }
        AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
        let timer = Timer(timeInterval: 1.0, repeats: true) { _ in
            AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
        }
        RunLoop.main.add(timer, forMode: .common)
        vibrateTimer = timer
    }

    func stopAlarm() {
        vibrateTimer?.invalidate()
        vibrateTimer = nil
        isAlarming = false
    }
}
