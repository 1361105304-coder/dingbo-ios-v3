import Foundation
import AVFoundation
import AudioToolbox
import Combine

/// 前台持续播放警报；后台由 CallKit 或长音通知负责。
@MainActor
final class AlarmPlayer: ObservableObject {
    static let shared = AlarmPlayer()

    @Published private(set) var isAlarming = false
    @Published private(set) var isKeepingAlive = false

    private var keepAlivePlayer: AVAudioPlayer?
    private var tonePlayer: AVAudioPlayer?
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
        if tonePlayer?.isPlaying != true { try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation]) }
    }

    // MARK: - 提醒铃声

    @discardableResult
    func playTone(_ choice: RingtoneChoice, preview: Bool = false) -> Bool {
        if !preview, tonePlayer?.isPlaying == true { return true }
        stopTone()
        guard let url = RingtoneLibrary.url(for: choice) ?? RingtoneLibrary.url(for: .reflection) else { return false }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
            let player = try AVAudioPlayer(contentsOf: url)
            player.numberOfLoops = preview ? 0 : -1
            player.volume = 1
            player.prepareToPlay()
            tonePlayer = player
            return player.play()
        } catch { return false }
    }

    func stopTone() {
        guard tonePlayer != nil else { return }
        tonePlayer?.stop()
        tonePlayer = nil
        if !isKeepingAlive {
            try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
        }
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
        stopTone()
        vibrateTimer?.invalidate()
        vibrateTimer = nil
        isAlarming = false
    }
}
