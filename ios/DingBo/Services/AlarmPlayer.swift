import Foundation
import AVFoundation
import AudioToolbox
import UIKit
import Combine

/// 自定义铃声文件仓库：音频复制到 Application Support/DingBo/ 下，卸载才会清除
enum RingtoneStore {
    private static let supportedExtensions = ["m4a", "mp3", "wav", "caf", "aiff", "aif"]
    private static let notificationExtensions: Set<String> = ["wav", "caf", "aiff", "aif"]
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

    /// 通知中心只认 App 的 Library/Sounds 目录（wav / caf / aiff）
    static var soundsDirectory: URL {
        URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Sounds", isDirectory: true)
    }

    /// 自定义铃声若可被通知中心使用，返回 Library/Sounds 里的文件名
    static var notificationSoundName: String? {
        guard let ext = customURL?.pathExtension.lowercased(),
              notificationExtensions.contains(ext) else { return nil }
        let name = prefix + ext
        let path = soundsDirectory.appendingPathComponent(name).path
        return FileManager.default.fileExists(atPath: path) ? name : nil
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
        // 同步一份到 Library/Sounds，供通知中心作为铃声播放（仅 wav / caf / aiff）
        if let old = try? fm.contentsOfDirectory(at: soundsDirectory, includingPropertiesForKeys: nil) {
            for file in old where file.lastPathComponent.hasPrefix(prefix) {
                try? fm.removeItem(at: file)
            }
        }
        if notificationExtensions.contains(ext) {
            try? fm.createDirectory(at: soundsDirectory, withIntermediateDirectories: true)
            try? data.write(to: soundsDirectory.appendingPathComponent(prefix + ext), options: .atomic)
        }
        let name = source.lastPathComponent
        UserDefaults.standard.set(name, forKey: AppConfig.customRingtoneKey)
        return name
    }

    static func clear() {
        if let url = customURL {
            try? FileManager.default.removeItem(at: url)
        }
        if let old = try? FileManager.default.contentsOfDirectory(at: soundsDirectory, includingPropertiesForKeys: nil) {
            for file in old where file.lastPathComponent.hasPrefix(prefix) {
                try? FileManager.default.removeItem(at: file)
            }
        }
        UserDefaults.standard.removeObject(forKey: AppConfig.customRingtoneKey)
    }
}

/// 声音三件事：
/// 1. 后台保活：循环播放静音 wav（mixWithOthers，不打断直播声音），切到直播 App 后宿主仍存活；
/// 2. 下播闹钟：循环播放铃声（playback 分类，静音键下也响）+ 连续振动；
///    铃声可选：来电铃声 / 经典电话铃 / 警笛 / 用户自定义音频；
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
    private var audioWatchdog: Timer?
    private var alarmRing = false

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
        alarmRing = ring

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [])
            try session.setActive(true)
        } catch {
            // 即便会话配置失败，下面的系统提示音仍会尝试发声
        }

        if ring {
            startTone(ringtone)
            startAudioWatchdog()
        }

        if vibrate {
            AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
            vibrateTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { _ in
                AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
            }
        }
    }

    // MARK: - 音频自愈

    /// 系统来电（CallKit）/ 真正的电话 / Siri 都可能打断 App 的播放。
    /// 每 1.2 秒检查一次：发现铃声被掐了就换 mixWithOthers 重新起播，直到用户停止。
    private func startAudioWatchdog() {
        audioWatchdog?.invalidate()
        let timer = Timer(timeInterval: 1.2, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.healAudioIfNeeded()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        audioWatchdog = timer
    }

    private func healAudioIfNeeded() {
        guard isAlarming, alarmRing, repeatToneTimer == nil else { return }
        if let player = alarmPlayer, player.isPlaying { return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
        } catch {
            // 继续用原来的会话尝试
        }
        if let ringtone = currentRingtone {
            startTone(ringtone)
        }
    }

    /// 接听来电 / 回到前台后确保还在响（系统来电接听时音频会话会被切走）
    func ensureRinging(ringtone: Ringtone, ring: Bool, vibrate: Bool) {
        guard isAlarming else { return }
        stopAlarm(reactivate: false)
        startAlarm(ringtone: ringtone, ring: ring, vibrate: vibrate)
    }

    private func startTone(_ ringtone: Ringtone) {
        switch ringtone {
        case .ringtone, .classic, .siren:
            playLoopingFile(Bundle.main.url(forResource: ringtone.resource, withExtension: "wav"))

        case .custom:
            if let url = RingtoneStore.customURL {
                playLoopingFile(url)
            } else {
                // 自定义文件丢失时回退到内置来电铃声
                playLoopingFile(Bundle.main.url(forResource: Ringtone.ringtone.resource, withExtension: "wav"))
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
        audioWatchdog?.invalidate()
        audioWatchdog = nil
        alarmRing = false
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
