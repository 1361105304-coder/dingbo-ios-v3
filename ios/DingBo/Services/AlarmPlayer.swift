import Foundation
import AVFoundation
import AudioToolbox
import Combine

/// A single armed audio player is kept running silently while monitoring.
/// At the end event, unmute that same player immediately; no foreground transition is needed.
@MainActor
final class AlarmPlayer: ObservableObject {
    static let shared = AlarmPlayer()

    @Published private(set) var isAlarming = false
    @Published private(set) var isKeepingAlive = false

    private var armedPlayer: AVAudioPlayer?
    private var armedChoice: RingtoneChoice?
    private var armedAudible = false
    private var tonePlayer: AVAudioPlayer?
    private var toneIsPreview = false
    private var vibrateTimer: Timer?

    private init() {}

    var isTonePlaying: Bool {
        (armedAudible && armedPlayer?.isPlaying == true) || (!toneIsPreview && tonePlayer?.isPlaying == true)
    }

    private func activateAudioSession() throws {
        let session = AVAudioSession.sharedInstance()
        // Do not reconfigure the live audio session on every event.
        if session.category != .playback || !session.categoryOptions.contains(.mixWithOthers) {
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        }
        try session.setActive(true)
    }

    // MARK: - Armed monitoring audio

    func startKeepAlive(_ choice: RingtoneChoice) {
        // A capture event or scene transition must not mute an ongoing alarm.
        if isAlarming { return }
        if armedChoice == choice, armedPlayer?.isPlaying == true { return }
        stopKeepAlive()
        guard let url = RingtoneLibrary.url(for: choice) ?? RingtoneLibrary.url(for: .reflection) else { return }
        do {
            try activateAudioSession()
            let player = try AVAudioPlayer(contentsOf: url)
            player.numberOfLoops = -1
            player.volume = 0
            player.prepareToPlay()
            isKeepingAlive = player.play()
            armedPlayer = player
            armedChoice = choice
        } catch { isKeepingAlive = false }
    }

    func stopKeepAlive() {
        armedPlayer?.stop()
        armedPlayer = nil
        armedChoice = nil
        armedAudible = false
        isKeepingAlive = false
        if tonePlayer?.isPlaying != true { try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation]) }
    }

    // MARK: - Audible alert, independent of applicationState

    @discardableResult
    func playTone(_ choice: RingtoneChoice, preview: Bool = false) -> Bool {
        if !preview, isTonePlaying { return true }
        if !preview, armedChoice == choice, let player = armedPlayer, player.isPlaying {
            // The audio track is already running in the background. Reset/unmute it atomically
            // from this event instead of asking CallKit or starting a new background session.
            player.volume = 0
            player.currentTime = 0
            player.volume = 1
            armedAudible = true
            return player.isPlaying
        }
        stopTone()
        guard let url = RingtoneLibrary.url(for: choice) ?? RingtoneLibrary.url(for: .reflection) else { return false }
        do {
            try activateAudioSession()
            let player = try AVAudioPlayer(contentsOf: url)
            player.numberOfLoops = preview ? 0 : -1
            player.volume = 1
            player.prepareToPlay()
            tonePlayer = player
            toneIsPreview = preview
            return player.play()
        } catch { return false }
    }

    func stopTone() {
        if armedAudible {
            armedPlayer?.volume = 0
            armedAudible = false
        }
        let hadTone = tonePlayer != nil
        tonePlayer?.stop()
        tonePlayer = nil
        toneIsPreview = false
        if hadTone && armedPlayer?.isPlaying != true {
            try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
        }
    }

    /// Start the configured audio and the first vibration in one dispatch of the detection event.
    /// If the player cannot start, return false so the caller can submit an audible notification immediately.
    @discardableResult
    func startAlarm(choice: RingtoneChoice, ring: Bool, vibrate: Bool) -> Bool {
        stopAlarm()
        isAlarming = true
        let playing = ring && playTone(choice)
        if vibrate {
            AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
            let timer = Timer(timeInterval: 1.0, repeats: true) { _ in
                AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
            }
            RunLoop.main.add(timer, forMode: .common)
            vibrateTimer = timer
        }
        return playing
    }

    func stopAlarm() {
        stopTone()
        vibrateTimer?.invalidate()
        vibrateTimer = nil
        isAlarming = false
    }
}
