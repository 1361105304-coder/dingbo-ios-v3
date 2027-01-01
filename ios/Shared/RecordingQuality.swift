import Foundation

enum RecordingQuality: String, CaseIterable, Identifiable {
    case hd = "720"
    case fullHD = "1080"
    case native = "native"
    var id: String { rawValue }
    var title: String {
        switch self {
        case .hd: return "720p"
        case .fullHD: return "1080p"
        case .native: return "跟随系统"
        }
    }
    var subtitle: String {
        switch self {
        case .hd: return "清晰 · 节省空间"
        case .fullHD: return "高清 · 更多细节"
        case .native: return "保留系统采集分辨率"
        }
    }
    func dimensions(width: Int, height: Int) -> (Int, Int) {
        let limit: Int
        switch self {
        case .hd: limit = 720
        case .fullHD: limit = 1080
        case .native: return (width / 2 * 2, height / 2 * 2)
        }
        let scale = min(1, Double(limit) / Double(max(1, min(width, height))))
        return (max(2, Int(Double(width) * scale) / 2 * 2), max(2, Int(Double(height) * scale) / 2 * 2))
    }
    var bitrate: Int {
        switch self {
        case .hd: return 3_500_000
        case .fullHD: return 6_000_000
        case .native: return 9_000_000
        }
    }
}
