import Foundation

/// 扩展 ⇄ 宿主 的固定名通知协议
///
/// 为什么不用「前缀 + base64 负载」那一套：
/// Darwin 通知中心的观察者**必须**指定具体通知名（`CFNotificationCenterAddObserver` 文档写明
/// name 不能为 NULL，传 nil 永远收不到任何回调），所以只能预先约定一组有限的固定名字，
/// 负载也不进通知名；状态靠「事件名 + 宿主侧计数」还原。
enum BusName {
    private static let domain = "gdb3."

    // MARK: 扩展 → 宿主

    /// 屏幕广播扩展真正启动了
    static let ready = domain + "ready"
    /// 完成一次画面扫描
    static let scan = domain + "scan"
    /// 确认看到直播画面
    static let live = domain + "live"
    /// 命中下播信号（顶部横幅 / 整屏兜底），每命中一次发一条，宿主靠条数计数
    static let reviewTop = domain + "rv.top"
    static let reviewFull = domain + "rv.full"
    /// 复核撤销（画面里已经没有稳定信号）
    static let reviewCancel = domain + "rv.cancel"
    /// 确认下播（每 2 秒重发一次，直到宿主下达停止指令）
    static let endedTop = domain + "end.top"
    static let endedFull = domain + "end.full"
    static let paused = domain + "paused"
    static let resumed = domain + "resumed"
    static let stopped = domain + "stopped"
    /// 扩展启动后请宿主下发一次当前设置
    static let configRequest = domain + "cfgreq"

    // MARK: 宿主 → 扩展

    static let commandStop = domain + "cmd.stop"
    static let recordOff = domain + "rec.off"
    static let recordStarted = domain + "rec.started"
    static let recordSaving = domain + "rec.saving"
    static let recordSaved = domain + "rec.saved"
    static let recordFailed = domain + "rec.failed"
    static func recordMode(_ q: RecordingQuality) -> String { domain + "rec.mode." + q.rawValue }
    static func parseRecordMode(_ name: String) -> RecordingQuality? {
        RecordingQuality.allCases.first { recordMode($0) == name }
    }

    static let countRange = 1...5
    static let secondsRange = 0...8

    private static let countPrefix = domain + "cfg.cnt."
    private static let secondsPrefix = domain + "cfg.sec."

    static func configCount(_ n: Int) -> String { countPrefix + String(n) }
    static func configSeconds(_ n: Int) -> String { secondsPrefix + String(n) }

    static func parseConfigCount(_ name: String) -> Int? {
        guard name.hasPrefix(countPrefix) else { return nil }
        return Int(name.dropFirst(countPrefix.count))
    }

    static func parseConfigSeconds(_ name: String) -> Int? {
        guard name.hasPrefix(secondsPrefix) else { return nil }
        return Int(name.dropFirst(secondsPrefix.count))
    }

    /// 宿主需要监听的全部通知名
    static let hostObserved: [String] = [
        ready, scan, live,
        reviewTop, reviewFull, reviewCancel,
        endedTop, endedFull,
        paused, resumed, stopped,
        configRequest, recordStarted, recordSaving, recordSaved, recordFailed,
    ]

    /// 扩展需要监听的全部通知名
    static let extensionObserved: [String] = {
        var names = [commandStop, recordOff] + RecordingQuality.allCases.map { recordMode($0) }
        for n in countRange { names.append(configCount(n)) }
        for n in secondsRange { names.append(configSeconds(n)) }
        return names
    }()
}

/// 跨进程 Darwin 通知的收发
enum DarwinBus {
    static func post(_ name: String) {
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(),
            CFNotificationName(name as CFString),
            nil,
            nil,
            true
        )
    }

    /// 监听一组固定通知名。返回的对象必须被持有，释放即注销。
    static func observe(_ names: [String], handler: @escaping (String) -> Void) -> DarwinObservation {
        let obs = DarwinObservation(names: names, handler: handler)
        obs.start()
        return obs
    }
}

/// Darwin 通知监听句柄：逐个注册固定名字，回调里只把命中的名字交给上层
final class DarwinObservation {
    private let names: Set<String>
    private let handler: (String) -> Void
    private var registered = false

    init(names: [String], handler: @escaping (String) -> Void) {
        self.names = Set(names)
        self.handler = handler
    }

    func start() {
        guard !registered else { return }
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        let observer = Unmanaged.passUnretained(self).toOpaque()
        for name in names {
            CFNotificationCenterAddObserver(
                center,
                observer,
                darwinBusCallback,
                name as CFString,
                nil,
                .deliverImmediately
            )
        }
        registered = true
    }

    func invalidate() {
        guard registered else { return }
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        CFNotificationCenterRemoveEveryObserver(center, Unmanaged.passUnretained(self).toOpaque())
        registered = false
    }

    fileprivate func receive(_ name: String) {
        guard names.contains(name) else { return }
        handler(name)
    }

    deinit {
        invalidate()
    }
}

private let darwinBusCallback: CFNotificationCallback = { _, observer, name, _, _ in
    guard let observer, let name else { return }
    let obs = Unmanaged<DarwinObservation>.fromOpaque(observer).takeUnretainedValue()
    obs.receive(name.rawValue as String)
}

