import Foundation

enum AppTab: Hashable {
    case watch
    case apps
    case settings
}

enum Ringtone: String, Codable, CaseIterable, Identifiable {
    case pulse
    case siren

    var id: String { rawValue }

    var title: String {
        switch self {
        case .pulse: return "脉冲铃声"
        case .siren: return "警笛铃声"
        }
    }

    var subtitle: String {
        switch self {
        case .pulse: return "清脆三连音，由缓到急"
        case .siren: return "高低双音警报，穿透力强"
        }
    }

    var resource: String {
        switch self {
        case .pulse: return "alarm_pulse"
        case .siren: return "alarm_siren"
        }
    }
}

/// 用户设置
struct DetectionSettings: Codable, Equatable {
    var confirmCount: Int = 2            // 强信号至少连续命中次数
    var confirmSeconds: Int = 2          // 强信号至少持续秒数
    var notifyLive: Bool = true          // 看到直播画面时提醒一次
    var ringEnabled: Bool = true         // 循环响铃
    var ringtone: Ringtone = .pulse      // 铃声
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
    static let version = "3.0.0"
    static let build = "3"
    static let settingsKey = "dingbo.settings.v3"
    static let roomsKey = "dingbo.rooms.v3"
    static let didOnboardKey = "dingbo.didOnboard.v3"
}
