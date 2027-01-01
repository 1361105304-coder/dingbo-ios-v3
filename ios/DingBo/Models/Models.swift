import Foundation

enum AppTab: Hashable {
    case watch
    case apps
    case settings
}

/// 外观模式：默认跟随系统，也可强制浅色 / 深色
enum ThemeMode: String, Codable, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "跟随系统"
        case .light: return "浅色"
        case .dark: return "深色"
        }
    }

    var symbol: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .light: return "sun.max.fill"
        case .dark: return "moon.stars.fill"
        }
    }
}

/// 用户设置
struct DetectionSettings: Codable, Equatable {
    var confirmCount: Int = 2            // 强信号至少连续命中次数
    var confirmSeconds: Int = 2          // 强信号至少持续秒数
    var notifyLive: Bool = true          // 看到直播画面时提醒一次
    var ringEnabled: Bool = true         // 系统响铃
    var vibrateEnabled: Bool = true      // 振动
    var fullScreenAlarm: Bool = true     // 前台时全屏提醒
    var callStyleAlert: Bool = true      // 在别的 App / 锁屏时：来电式全屏提醒（CallKit）
    var keepScreenOn: Bool = true        // 盯播期间保持亮屏

    init() {}

    /// 逐项 decodeIfPresent：以后新增设置项时，老版本存下来的设置不会整份丢失
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        confirmCount = try c.decodeIfPresent(Int.self, forKey: .confirmCount) ?? 2
        confirmSeconds = try c.decodeIfPresent(Int.self, forKey: .confirmSeconds) ?? 2
        notifyLive = try c.decodeIfPresent(Bool.self, forKey: .notifyLive) ?? true
        ringEnabled = try c.decodeIfPresent(Bool.self, forKey: .ringEnabled) ?? true
        vibrateEnabled = try c.decodeIfPresent(Bool.self, forKey: .vibrateEnabled) ?? true
        fullScreenAlarm = try c.decodeIfPresent(Bool.self, forKey: .fullScreenAlarm) ?? true
        callStyleAlert = try c.decodeIfPresent(Bool.self, forKey: .callStyleAlert) ?? true
        keepScreenOn = try c.decodeIfPresent(Bool.self, forKey: .keepScreenOn) ?? true
    }
}

struct LogEntry: Identifiable, Equatable {
    enum Kind: Equatable {
        case info
        case live
        case review
        case ended
        case warning

        var symbol: String {
            switch self {
            case .info: return "circle.fill"
            case .live: return "dot.radiowaves.left.and.right"
            case .review: return "exclamationmark.triangle.fill"
            case .ended: return "bell.fill"
            case .warning: return "stop.circle.fill"
            }
        }
    }

    let id = UUID()
    let date: Date
    let kind: Kind
    let title: String
    let detail: String?
}

enum AppConfig {
    static let broadcastExtensionID = "com.example.dingbo.broadcast"
    static let version = "3.2.1"
    static let build = "11"
    static let settingsKey = "dingbo.settings.v4"
    static let roomsKey = "dingbo.rooms.v3"
    static let themeKey = "dingbo.themeMode.v3"
}

