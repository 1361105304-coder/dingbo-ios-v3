import Foundation

/// 扩展进程 ⇄ 宿主 App 的轻量消息（Darwin 通知，名称里带 base64 JSON 负载，不依赖 App Group）
///
/// 事件类型 t：
/// - 扩展 → 宿主：`ready`（广播已启动）、`cfgReq`（请求配置）、`scan`（每帧快照）、
///   `live`（确认在播）、`ended`（确认下播）、`stopped`（广播已结束）、`paused` / `resumed`
/// - 宿主 → 扩展：`cfg`（下发设置）、`stop`（要求结束广播）
struct BusEvent: Codable {
    var t: String
    var phase: String?
    var label: String?
    var snippet: String?
    var matched: String?
    var zone: String?
    var scans: Int?
    var hits: Int?
    var need: Int?
    var count: Int?
    var seconds: Double?
    var ts: Double?

    init(t: String,
         phase: String? = nil,
         label: String? = nil,
         snippet: String? = nil,
         matched: String? = nil,
         zone: String? = nil,
         scans: Int? = nil,
         hits: Int? = nil,
         need: Int? = nil,
         count: Int? = nil,
         seconds: Double? = nil,
         ts: Double? = nil) {
        self.t = t
        self.phase = phase
        self.label = label
        self.snippet = snippet
        self.matched = matched
        self.zone = zone
        self.scans = scans
        self.hits = hits
        self.need = need
        self.count = count
        self.seconds = seconds
        self.ts = ts
    }
}

enum Bus {
    /// 扩展 → 宿主
    static func toHost(_ event: BusEvent) {
        var e = event
        e.ts = Date().timeIntervalSince1970
        DarwinBus.post(prefix: DarwinBus.eventPrefix, payload: DarwinBus.encode(e))
    }

    /// 宿主 → 扩展
    static func toExtension(_ event: BusEvent) {
        var e = event
        e.ts = Date().timeIntervalSince1970
        DarwinBus.post(prefix: DarwinBus.controlPrefix, payload: DarwinBus.encode(e))
    }
}

enum DarwinBus {
    static let eventPrefix = "gb.dingbo3.evt."
    static let controlPrefix = "gb.dingbo3.ctl."

    static func encode<T: Encodable>(_ value: T) -> String {
        let encoder = JSONEncoder()
        guard let data = try? encoder.encode(value) else { return "" }
        return data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    static func decode<T: Decodable>(_ type: T.Type, _ payload: String) -> T? {
        var s = payload
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        while s.count % 4 != 0 { s.append("=") }
        guard let data = Data(base64Encoded: s) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    static func post(prefix: String, payload: String) {
        guard !payload.isEmpty else { return }
        let full = prefix + payload
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        CFNotificationCenterPostNotification(center, CFNotificationName(full as CFString), nil, nil, true)
    }

    static func observe(prefix: String, handler: @escaping (String) -> Void) -> DarwinObservation {
        let obs = DarwinObservation(prefix: prefix, handler: handler)
        obs.start()
        return obs
    }
}

/// Darwin 通知监听句柄（回调里只提供去掉前缀后的负载）
final class DarwinObservation {
    private let prefix: String
    private let handler: (String) -> Void
    private var registered = false

    init(prefix: String, handler: @escaping (String) -> Void) {
        self.prefix = prefix
        self.handler = handler
    }

    func start() {
        guard !registered else { return }
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        CFNotificationCenterAddObserver(
            center,
            Unmanaged.passUnretained(self).toOpaque(),
            darwinBusCallback,
            nil,
            nil,
            .deliverImmediately
        )
        registered = true
    }

    func invalidate() {
        guard registered else { return }
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        CFNotificationCenterRemoveObserver(
            center,
            Unmanaged.passUnretained(self).toOpaque(),
            nil,
            nil
        )
        registered = false
    }

    fileprivate func receive(_ name: String) {
        guard name.hasPrefix(prefix) else { return }
        handler(String(name.dropFirst(prefix.count)))
    }

    deinit {
        invalidate()
    }
}

private let darwinBusCallback: CFNotificationCallback = { _, observer, name, _, _ in
    guard let observer = observer, let name = name else { return }
    let obs = Unmanaged<DarwinObservation>.fromOpaque(observer).takeUnretainedValue()
    obs.receive(name.rawValue as String)
}
