import Foundation
import AVFoundation

/// One selected tone, persisted independently from detection settings.
struct RingtoneChoice: Codable, Equatable, Sendable {
    let name: String
    let fileName: String
    let duration: Double
    let isCustom: Bool

    static let reflection = RingtoneChoice(name: "倒影", fileName: "ReflectionAlert.wav", duration: 20.105578, isCustom: false)
}

/// User-imported sounds are private to the App. The notification system can read Library/Sounds.
/// A custom file is never treated as a CallKit bundle resource.
enum RingtoneLibrary {
    private static let preferenceKey = "dingbo.ringtone.v1"

    private static var soundsFolder: URL? {
        FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first?
            .appendingPathComponent("Sounds", isDirectory: true)
    }

    static func url(for choice: RingtoneChoice) -> URL? {
        if !choice.isCustom { return Bundle.main.url(forResource: "ReflectionAlert", withExtension: "wav") }
        guard choice.fileName.hasPrefix("DingBoCustom-"), choice.fileName.hasSuffix(".caf"),
              choice.fileName == (choice.fileName as NSString).lastPathComponent,
              let path = soundsFolder?.appendingPathComponent(choice.fileName),
              FileManager.default.fileExists(atPath: path.path) else { return nil }
        return path
    }

    static func load() -> RingtoneChoice {
        guard let data = UserDefaults.standard.data(forKey: preferenceKey),
              let saved = try? JSONDecoder().decode(RingtoneChoice.self, from: data),
              saved.isCustom, saved.duration.isFinite, (0...29).contains(saved.duration),
              url(for: saved) != nil else { return .reflection }
        return saved
    }

    static func save(_ choice: RingtoneChoice) {
        if let data = try? JSONEncoder().encode(choice) { UserDefaults.standard.set(data, forKey: preferenceKey) }
    }

    static func remove(_ choice: RingtoneChoice) {
        guard choice.isCustom, let url = url(for: choice) else { return }
        try? FileManager.default.removeItem(at: url)
    }

    enum ImportError: LocalizedError {
        case unsupported, empty, tooLarge, noFolder
        var errorDescription: String? {
            switch self {
            case .unsupported: return "无法读取此音频，请使用 MP3、M4A、M4R、WAV、CAF 或 AAC，单声道或双声道（8–48 kHz）。"
            case .empty: return "音频内容为空。"
            case .tooLarge: return "文件太大，请选择不超过 100 MB 的音频。"
            case .noFolder: return "无法打开本机铃声目录。"
            }
        }
    }

    /// Convert the first up to 29 seconds to 16-bit PCM CAF for foreground and notification playback.
    /// Copy M4R locally with its standard M4A extension to improve decoder compatibility.
    /// Only switch the saved preference after the complete output has been validated.
    static func importAudio(_ source: URL) throws -> RingtoneChoice {
        let granted = source.startAccessingSecurityScopedResource()
        defer { if granted { source.stopAccessingSecurityScopedResource() } }
        let manager = FileManager.default
        let ext = source.pathExtension.lowercased()
        guard ["mp3", "m4a", "m4r", "wav", "caf", "aac", "aiff", "aif"].contains(ext) else { throw ImportError.unsupported }
        if let bytes = try? source.resourceValues(forKeys: [.fileSizeKey]).fileSize, bytes > 100 * 1024 * 1024 { throw ImportError.tooLarge }
        let temp = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension(ext == "m4r" ? "m4a" : ext)
        try manager.copyItem(at: source, to: temp)
        defer { try? manager.removeItem(at: temp) }
        guard let input = try? AVAudioFile(forReading: temp, commonFormat: .pcmFormatFloat32, interleaved: false) else { throw ImportError.unsupported }
        let format = input.processingFormat
        let rate = format.sampleRate
        guard rate.isFinite, (8000...48000).contains(rate), (1...2).contains(format.channelCount) else { throw ImportError.unsupported }
        let wanted = min(input.length, AVAudioFramePosition(rate * 29))
        guard wanted > 0 else { throw ImportError.empty }
        guard let folder = soundsFolder else { throw ImportError.noFolder }
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = "DingBoCustom-\(UUID().uuidString).caf"
        let destination = folder.appendingPathComponent(name)
        var completed = false
        defer { if !completed { try? manager.removeItem(at: destination) } }
        let audioSettings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: rate,
            AVNumberOfChannelsKey: format.channelCount,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false
        ]
        // The writer is scoped so its header is finalized before the output is reopened for validation.
        var framesWritten: AVAudioFramePosition = 0
        do {
            let output = try AVAudioFile(forWriting: destination, settings: audioSettings, commonFormat: .pcmFormatFloat32, interleaved: false)
            guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4096) else { throw ImportError.unsupported }
            while framesWritten < wanted {
                let count = AVAudioFrameCount(min(4096, wanted - framesWritten))
                buffer.frameLength = 0
                try input.read(into: buffer, frameCount: count)
                guard buffer.frameLength > 0 else { break }
                try output.write(from: buffer)
                framesWritten += AVAudioFramePosition(buffer.frameLength)
            }
        }
        let validated = try AVAudioFile(forReading: destination)
        guard validated.length > 0, validated.length == framesWritten else { throw ImportError.empty }
        let duration = Double(validated.length) / validated.processingFormat.sampleRate
        guard duration.isFinite, duration > 0, duration <= 29.01 else { throw ImportError.unsupported }
        completed = true
        let title = String(source.deletingPathExtension().lastPathComponent.prefix(80))
        return RingtoneChoice(name: title.isEmpty ? "自定义铃声" : title, fileName: name, duration: duration, isCustom: true)
    }
}
