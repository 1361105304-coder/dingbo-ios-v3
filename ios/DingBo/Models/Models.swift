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

enum Ringtone: String, Codable, CaseIterable, Identifiable {
    case ringtone
    case classic
    case siren
    case custom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .ringtone: return "来电铃声"
        case .classic: return "经典电话铃"
        case .siren: return "警笛"
        case .custom: return "自定义"
        }
    }

    var subtitle: String {
        switch self {
        case .ringtone: return "通知响系统来电铃声，App 内循环来电铃音"
        case .classic: return "老式座机双铃，复古响亮"
        case .siren: return "高低双音警报，穿透力强"
        case .custom: return "从「文件」里选一段音频（m4a / mp3 / wav 等）"
        }
    }

    var resource: String {
        switch self {
        case .ringtone: return "alarm_ring"
        case .classic: return "alarm_classic"
        case .siren: return "alarm_siren"
        case .custom: return ""
        }
    }
}

/// 用户设置
struct DetectionSettings: Codable, Equatable {
    var confirmCount: Int = 2            // 强信号至少连续命中次数
    var confirmSeconds: Int = 2          // 强信号至少持续秒数
    var notifyLive: Bool = true          // 看到直播画面时提醒一次
    var ringEnabled: Bool = true         // 循环响铃
    var ringtone: Ringtone = .ringtone   // 铃声
    var vibrateEnabled: Bool = true      // 振动
    var fullScreenAlarm: Bool = true     // 前台时全屏提醒
    var keepScreenOn: Bool = true        // 盯播期间保持亮屏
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
    static let version = "3.0.1"
    static let build = "4"
    static let settingsKey = "dingbo.settings.v4"
    static let roomsKey = "dingbo.rooms.v3"
    static let themeKey = "dingbo.themeMode.v3"
    static let customRingtoneKey = "dingbo.customRingtoneName.v3"
}
