import Foundation
import AVFoundation
import AudioToolbox
import UIKit
import Combine

/// 自定义铃声文件仓库：音频复制到 Application Support/DingBo/ 下，卸载才会清除
enum RingtoneStore {
    private static let supportedExtensions = ["m4a", "mp3", "wav", "caf", "aiff", "aif"]
    private static let maxBytes = 25 * 1024 * 1024
    private static let prefix = "custom_ringtone."

    static var directory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DingBo", isDirectory: true)
    }

    static var customURL: URL? {
        guard let files = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) else {
            return nil
        }
        return files.first {
            $0.lastPathComponent.hasPrefix(prefix)
                && supportedExtensions.contains($0.pathExtension.lowercased())
        }
    }

    static var customName: String? {
        UserDefaults.standard.string(forKey: AppConfig.customRingtoneKey)
    }

    /// 复制并校验音频，返回用于展示的文件名
    static func save(from source: URL) throws -> String {
        let scoped = source.startAccessingSecurityScopedResource()
        defer { if scoped { source.stopAccessingSecurityScopedResource() } }

        let ext = source.pathExtension.lowercased()
        guard supportedExtensions.contains(ext) else {
            throw NSError(domain: "dingbo.ringtone", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "仅支持 m4a、mp3、wav、caf、aiff 音频",
            ])
        }
        let data = try Data(contentsOf: source)
        guard data.count <= maxBytes else {
            throw NSError(domain: "dingbo.ringtone", code: 2, userInfo: [
                NSLocalizedDescriptionKey: "音频文件不能超过 25 MB",
            ])
        }
        guard !data.isEmpty else {
            throw NSError(domain: "dingbo.ringtone", code: 3, userInfo: [
                NSLocalizedDescriptionKey: "音频文件是空的",
            ])
        }

        let fm = FileManager.default
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        if let old = try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) {
            for file in old where file.lastPathComponent.hasPrefix(prefix) {
                try? fm.removeItem(at: file)
            }
        }
        let dest = directory.appendingPathComponent(prefix + ext)
        try data.write(to: dest, options: .atomic)
        do {
            let player = try AVAudioPlayer(contentsOf: dest)
            player.prepareToPlay()
        } catch {
            try? fm.removeItem(at: dest)
            throw NSError(domain: "dingbo.ringtone", code: 4, userInfo: [
                NSLocalizedDescriptionKey: "这个文件无法作为铃声播放",
            ])
        }
        let name = source.lastPathComponent
        UserDefaults.standard.set(name, forKey: AppConfig.customRingtoneKey)
        return name
    }

    static func clear() {
        if let url = customURL {
            try? FileManager.default.removeItem(at: url)
        }
        UserDefaults.standard.removeObject(forKey: AppConfig.customRingtoneKey)
    }
}

/// 声音三件事：
/// 1. 后台保活：循环播放静音 wav（mixWithOthers，不打断直播声音），切到直播 App 后宿主仍存活；
/// 2. 下播闹钟：循环播放铃声（playback 分类，静音键下也响）+ 连续振动；
///    铃声可选：内置脉冲 / 内置警笛 / 系统默认提醒音 / 用户自定义音频；
/// 3. 试听：约 4 秒后自动停，结束后恢复保活。
@MainActor
final class AlarmPlayer: ObservableObject {
    static let shared = AlarmPlayer()

    @Published private(set) var isAlarming = false
    @Published private(set) var isKeepingAlive = false
    @Published private(set) var currentRingtone: Ringtone?

    private var alarmPlayer: AVAudioPlayer?
    private var keepAlivePlayer: AVAudioPlayer?
    private var vibrateTimer: Timer?
    private var repeatToneTimer: Timer?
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
            startTone(ringtone)
        }

        if vibrate {
            AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
            vibrateTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { _ in
                AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
            }
        }
    }

    private func startTone(_ ringtone: Ringtone) {
        switch ringtone {
        case .pulse, .siren:
            playLoopingFile(Bundle.main.url(forResource: ringtone.resource, withExtension: "wav"))

        case .custom:
            if let url = RingtoneStore.customURL {
                playLoopingFile(url)
            } else {
                // 自定义文件丢失时回退到内置脉冲铃声
                playLoopingFile(Bundle.main.url(forResource: Ringtone.pulse.resource, withExtension: "wav"))
            }

        case .system:
            // iOS 不开放来电铃声；用系统默认提醒音（1007）循环代替
            AudioServicesPlaySystemSound(1007)
            repeatToneTimer = Timer.scheduledTimer(withTimeInterval: 1.15, repeats: true) { _ in
                AudioServicesPlaySystemSound(1007)
            }
        }
    }

    private func playLoopingFile(_ url: URL?) {
        if let url, let player = try? AVAudioPlayer(contentsOf: url) {
            player.numberOfLoops = -1
            player.volume = 1.0
            player.prepareToPlay()
            player.play()
            alarmPlayer = player
            return
        }
        // 找不到或无法播放：退回系统提示音循环
        AudioServicesPlaySystemSound(1005)
        repeatToneTimer = Timer.scheduledTimer(withTimeInterval: 1.4, repeats: true) { _ in
            AudioServicesPlaySystemSound(1005)
        }
    }

    func stopAlarm(reactivate: Bool = true) {
        alarmPlayer?.stop()
        alarmPlayer = nil
        repeatToneTimer?.invalidate()
        repeatToneTimer = nil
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
