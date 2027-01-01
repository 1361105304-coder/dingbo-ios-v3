import Foundation
import CoreGraphics

// MARK: - 单帧识别结果

/// 一条 OCR 结果。`box` 为 Vision 归一化坐标（原点左下角，0…1）。
struct OCRLine: Equatable {
    let text: String
    let box: CGRect
    let confidence: Float

    init(text: String, box: CGRect, confidence: Float = 1) {
        self.text = text
        self.box = box
        self.confidence = confidence
    }
}

/// 一帧画面的信号强度
enum SignalKind: String, Equatable {
    case strongEnded   // 顶部大字号「直播已结束」横幅：强信号
    case ended         // 画面其他位置出现下播提示：普通信号，需要更严格的复核
    case live          // 「N 人看过 / 观看了直播」等直播信号
    case notLive       // 「N 人想看」等未开播 / 预约信号
    case unclear       // 没读到有效信号
}

struct Verdict: Equatable {
    let kind: SignalKind
    let matched: String?
    let zone: String?       // "top" = 顶部横幅，"full" = 整屏兜底
    let lineText: String?

    static let unclear = Verdict(kind: .unclear, matched: nil, zone: nil, lineText: nil)
    var isEnded: Bool { kind == .strongEnded || kind == .ended }
}

/// 带上下文的识别结论（自检页展示用）
struct Analysis: Equatable {
    let verdict: Verdict
    let topText: String
    let allText: String
}

// MARK: - 规则层

/// 判定规则（纯逻辑，不依赖 Vision，可单独跑测试）
///
/// 只识别实时 OCR 文字：不匹配截图模板、不依赖平台、背景或主播头像。
/// 重点匹配「直播已结束」及明确等价状态，位置仅用于决定复核强度。
/// 因此把提示分成两档：
/// 1. 强信号：顶部 32% 区域内、字高足够、短句命中下播文案 → 按用户设置的次数 / 时长复核；
/// 2. 普通信号：其他位置命中 → 次数 +1、时长 +1.5 秒，降低评论/弹幕里「直播结束了吗」的误报。
enum DetectionRules {

    /// 顶部区域阈值（Vision 坐标，原点在左下角：midY ≥ 0.68 即画面最上方 32%）
    static let topZoneMinY: CGFloat = 0.68
    /// 顶部横幅的字高阈值：太小的字视为普通文字，不算强信号
    static let strongMinHeight: CGFloat = 0.018
    /// 顶部横幅的字数上限：长句视为评论/文案，不算强信号
    static let strongMaxLength = 24

    /// 下播文案（覆盖「直播已结束 / 本场直播结束 / 主播已下播 / 已下播 / 直播已关闭」等）
    static let endedPattern =
        #"(?:(?:本场|此场|该场|本次|这场|本|该|此|当前)?直播(?:间)?(?:已经|已|刚刚|正式)?(?:结束|关闭|下播|停止)|(?:该|本场|本)?主播(?:已经|已)?(?:下播|结束直播|结束了直播|关闭直播|停止直播|不在播)|已下播)(?:了|啦|咯|哦|喽)?(?:感谢(?:您的?|大家的?)?观看|谢谢观看|期待下次相见|去看回放|查看回放|观看回放|看看其他直播|去看看其他直播)?"#

    static let livePattern = #"[0-9]+(?:\.[0-9]+)?[万亿wW]?人(?:看过|观看过|观看了直播|正在看|在线)"#

    static let wantPattern = #"[0-9]+(?:\.[0-9]+)?[万亿wW]?人想看"#

    private static let endedRegex = try! NSRegularExpression(pattern: endedPattern)
    private static let liveRegex = try! NSRegularExpression(pattern: livePattern)
    private static let wantRegex = try! NSRegularExpression(pattern: wantPattern)

    /// 评论 / 弹幕里常见的疑问句，命中这些词就不当作下播提示
    private static let questionWords = ["吗", "？", "?", "没", "什么时候", "啥时候", "是不是", "不是吧", "尚未", "未结束", "未下播", "没有结束", "即将", "快要", "将要", "结束后", "下播后", "如果", "假如", "是否", "请勿", "识别到", "检测到", "关键词", "出现", "示例", "样例", "测试", "提示文字"]

    /// 去掉空白与零宽字符：OCR 经常把一句话拆成多行，或插入不可见字符
    static func normalize(_ text: String) -> String {
        var out = ""
        out.reserveCapacity(text.count)
        for scalar in text.unicodeScalars {
            switch scalar.value {
            case 0x20, 0x09, 0x0A, 0x0D, 0x0B, 0x0C, 0x3000, 0xA0,
                 0x200B, 0x200C, 0x200D, 0x2060, 0xFEFF:
                continue
            default:
                out.unicodeScalars.append(scalar)
            }
        }
        return out
    }

    static func looksLikeQuestion(_ text: String) -> Bool {
        for word in questionWords where text.contains(word) { return true }
        return false
    }

    private static func firstMatch(_ regex: NSRegularExpression, in text: String) -> String? {
        guard !text.isEmpty else { return nil }
        let ns = text as NSString
        let range = NSRange(location: 0, length: ns.length)
        guard let m = regex.firstMatch(in: text, options: [], range: range) else { return nil }
        return ns.substring(with: m.range)
    }

    /// 逐行 + 跨行分析整帧文字
    static func analyze(lines: [OCRLine]) -> Analysis {
        var strong: Verdict?
        var weak: Verdict?
        var topParts: [String] = []
        var allParts: [String] = []

        for line in lines {
            let norm = normalize(line.text)
            guard !norm.isEmpty else { continue }
            allParts.append(norm)

            let inTopZone = line.box.midY >= topZoneMinY && line.box.height > 0
            if inTopZone { topParts.append(norm) }

            guard let hit = firstMatch(endedRegex, in: norm) else { continue }
            if looksLikeQuestion(norm) { continue }

            let isBanner = inTopZone
                && line.box.height >= strongMinHeight
                && line.box.midY + line.box.height / 2 >= 0.74
                && norm.count <= strongMaxLength

            if isBanner {
                if strong == nil {
                    strong = Verdict(kind: .strongEnded, matched: hit, zone: "top", lineText: line.text)
                }
            } else if weak == nil {
                weak = Verdict(kind: .ended, matched: hit, zone: "full", lineText: line.text)
            }
        }

        let allText = allParts.joined(separator: " / ")
        let topText = topParts.joined(separator: " / ")

        if let strong {
            return Analysis(verdict: strong, topText: topText, allText: allText)
        }
        if let weak {
            return Analysis(verdict: weak, topText: topText, allText: allText)
        }

        // OCR 有时将「直播已结束」拆成两段；仅拼接相邻且空间接近的行，
        // 不把画面中毫不相关的文字任意连成下播信号。文字自检无坐标时允许相邻行。
        for (a, b) in zip(lines, lines.dropFirst()) {
            let va = normalize(a.text), vb = normalize(b.text)
            guard !va.isEmpty, !vb.isEmpty, va.count + vb.count <= strongMaxLength else { continue }
            let xOverlap = min(a.box.maxX, b.box.maxX) - max(a.box.minX, b.box.minX)
            let vGap = max(0, max(a.box.minY, b.box.minY) - min(a.box.maxY, b.box.maxY))
            let hGap = max(0, max(a.box.minX, b.box.minX) - min(a.box.maxX, b.box.maxX))
            let nearby = (a.box == .zero && b.box == .zero) ||
                (xOverlap > 0 && vGap <= 0.035) ||
                (abs(a.box.midY - b.box.midY) <= 0.02 && hGap <= 0.035)
            let merged = va + vb
            if nearby, let hit = firstMatch(endedRegex, in: merged), !looksLikeQuestion(merged) {
                let v = Verdict(kind: .ended, matched: hit, zone: "full", lineText: nil)
                return Analysis(verdict: v, topText: topText, allText: allText)
            }
        }
        let joined = allParts.joined()
        if let hit = firstMatch(liveRegex, in: joined) {
            let v = Verdict(kind: .live, matched: hit, zone: nil, lineText: nil)
            return Analysis(verdict: v, topText: topText, allText: allText)
        }
        if let hit = firstMatch(wantRegex, in: joined) {
            let v = Verdict(kind: .notLive, matched: hit, zone: nil, lineText: nil)
            return Analysis(verdict: v, topText: topText, allText: allText)
        }
        return Analysis(verdict: .unclear, topText: topText, allText: allText)
    }

    /// 只需要信号类型的快捷入口
    static func classify(lines: [OCRLine]) -> Verdict {
        analyze(lines: lines).verdict
    }
}

// MARK: - 状态机

enum WatchPhase: String, Equatable {
    case idle       // 未布防
    case armed      // 已布防，等待画面 / 等待下播信号
    case live       // 已看到直播信号
    case reviewing  // 命中下播提示，复核中
    case ended      // 已确认下播
}

struct EngineConfig: Equatable {
    var confirmCount: Int = 2        // 强信号至少连续命中的次数
    var confirmSeconds: Double = 2   // 强信号首次命中后至少持续的秒数
}

enum WatchEvent: Equatable {
    case liveStarted
    case reviewing(hits: Int, need: Int, strong: Bool)
    case endedConfirmed(strong: Bool)
}

/// 盯播状态机：扩展与宿主自检共用
///
/// 和旧版最大的区别：**不再要求先看到「直播中」才允许触发下播**。
/// 用户是在进入直播间之后才点「开始盯播」的，进房时主播可能刚好下播（页面直接是结束页），
/// 所以布防后一旦顶部结束横幅稳定命中就应当提醒；「直播中」只作为状态展示与开播提醒。
final class WatchEngine {

    private(set) var config: EngineConfig
    private(set) var phase: WatchPhase = .idle
    private(set) var scans = 0
    private(set) var pendingHits = 0
    private(set) var pendingFirstAt: Date?
    private(set) var lastVerdict: Verdict = .unclear
    private(set) var lastAnalysis: Analysis?
    private(set) var needForCurrentSignal = 2

    init(config: EngineConfig = EngineConfig()) {
        self.config = config
    }

    func setConfig(_ newConfig: EngineConfig) {
        config = EngineConfig(
            confirmCount: max(1, min(newConfig.confirmCount, 5)),
            confirmSeconds: max(0, min(newConfig.confirmSeconds, 10))
        )
    }

    /// 布防（用户点「开始盯播」/ 广播刚开始）
    func arm(at date: Date = Date()) {
        phase = .armed
        scans = 0
        resetPending()
        lastVerdict = .unclear
        lastAnalysis = nil
        needForCurrentSignal = config.confirmCount
    }

    func disarm() {
        phase = .idle
        resetPending()
    }

    private func resetPending() {
        pendingHits = 0
        pendingFirstAt = nil
    }

    var statusLabel: String {
        switch phase {
        case .idle: return "未布防"
        case .armed: return scans == 0 ? "等待画面" : "盯播中"
        case .live: return "直播中"
        case .reviewing: return "复核中"
        case .ended: return "已下播"
        }
    }

    private func thresholdHits(strong: Bool) -> Int {
        strong ? config.confirmCount : max(3, config.confirmCount + 1)
    }

    private func thresholdSeconds(strong: Bool) -> Double {
        strong ? config.confirmSeconds : config.confirmSeconds + 1.5
    }

    /// 处理一帧 OCR 结果
    func process(lines: [OCRLine], at date: Date = Date()) -> [WatchEvent] {
        scans += 1
        let analysis = DetectionRules.analyze(lines: lines)
        lastAnalysis = analysis
        lastVerdict = analysis.verdict

        guard phase == .armed || phase == .live || phase == .reviewing else { return [] }

        var events: [WatchEvent] = []
        let verdict = analysis.verdict

        switch verdict.kind {
        case .unclear:
            // 偶尔一两帧读不到字不清零，避免 OCR 抖动导致迟迟不确认；
            // 但长时间（超过所需时长 2.5 秒）没有任何下播信号，就撤销复核。
            if let first = pendingFirstAt, phase == .reviewing {
                let limit = thresholdSeconds(strong: true) + 2.5
                if date.timeIntervalSince(first) > limit {
                    resetPending()
                    phase = .armed
                }
            }

        case .live:
            resetPending()
            if phase != .live {
                phase = .live
                events.append(.liveStarted)
            }

        case .notLive:
            resetPending()
            if phase == .live || phase == .reviewing {
                phase = .armed
            }

        case .ended, .strongEnded:
            let strong = verdict.kind == .strongEnded
            if pendingFirstAt == nil {
                pendingFirstAt = date
                pendingHits = 0
            }
            pendingHits += 1
            let need = thresholdHits(strong: strong)
            let needSeconds = thresholdSeconds(strong: strong)
            needForCurrentSignal = need
            phase = .reviewing
            events.append(.reviewing(hits: pendingHits, need: need, strong: strong))

            let elapsed = date.timeIntervalSince(pendingFirstAt ?? date)
            if pendingHits >= need && elapsed >= needSeconds {
                phase = .ended
                events.append(.endedConfirmed(strong: strong))
            }
        }

        return events
    }
}

