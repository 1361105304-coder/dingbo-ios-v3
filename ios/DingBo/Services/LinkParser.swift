import Foundation

/// 支持的直播平台
enum Platform: String, Codable, CaseIterable, Identifiable {
    case douyin
    case kuaishou
    case xiaohongshu
    case taobao
    case channels
    case bilibili

    var id: String { rawValue }

    var name: String {
        switch self {
        case .douyin: return "抖音"
        case .kuaishou: return "快手"
        case .xiaohongshu: return "小红书"
        case .taobao: return "淘宝"
        case .channels: return "视频号"
        case .bilibili: return "哔哩哔哩"
        }
    }

    /// 头像方块里的字
    var glyph: String {
        switch self {
        case .douyin: return "抖"
        case .kuaishou: return "快"
        case .xiaohongshu: return "红"
        case .taobao: return "淘"
        case .channels: return "视"
        case .bilibili: return "哔"
        }
    }

    /// 打开 App 首页的 URL Scheme
    var schemeURL: String {
        switch self {
        case .douyin: return "snssdk1128://"
        case .kuaishou: return "kwai://"
        case .xiaohongshu: return "xhsdiscover://"
        case .taobao: return "taobao://"
        case .channels: return "weixin://"
        case .bilibili: return "bilibili://"
        }
    }

    /// 未安装时跳转 App Store 搜索的关键词
    var storeKeyword: String {
        switch self {
        case .douyin: return "抖音"
        case .kuaishou: return "快手"
        case .xiaohongshu: return "小红书"
        case .taobao: return "淘宝"
        case .channels: return "微信"
        case .bilibili: return "哔哩哔哩"
        }
    }

    var storeURL: URL? {
        var comps = URLComponents(string: "https://apps.apple.com/cn/search")
        comps?.queryItems = [URLQueryItem(name: "term", value: storeKeyword)]
        return comps?.url
    }

    var hosts: [String] {
        switch self {
        case .douyin: return ["douyin.com", "iesdouyin.com", "amemv.com"]
        case .kuaishou: return ["kuaishou.com", "gifshow.com", "chenzhongtech.com", "kwai.com"]
        case .xiaohongshu: return ["xiaohongshu.com", "xhslink.com"]
        case .taobao: return ["taobao.com", "tb.cn"]
        case .channels: return ["weixin.qq.com"]
        case .bilibili: return ["bilibili.com", "b23.tv", "bili2233.cn"]
        }
    }

    var keywords: [String] {
        switch self {
        case .douyin: return ["抖音"]
        case .kuaishou: return ["快手"]
        case .xiaohongshu: return ["小红书"]
        case .taobao: return ["淘宝"]
        case .channels: return ["视频号", "微信视频号"]
        case .bilibili: return ["哔哩哔哩", "B站", "bilibili"]
        }
    }
}

/// 一次粘贴解析的结果
struct ParsedLink: Equatable {
    let platform: Platform
    let urlString: String
    let nickname: String?
    let roomCode: String?
}

/// 最近打开过的直播间
struct RoomLink: Codable, Equatable, Identifiable {
    var id: UUID = UUID()
    var urlString: String
    var platform: Platform
    var nickname: String?
    var note: String?
    var roomCode: String?
    var lastOpenedAt: Date

    /// 列表主标题：备注 > 主播昵称 > 直播间
    var title: String {
        if let note, !note.isEmpty { return note }
        if let nickname, !nickname.isEmpty { return nickname }
        return "直播间"
    }

    var subtitle: String {
        var parts = [platform.name]
        if let nickname, !nickname.isEmpty, let note, !note.isEmpty {
            parts.append(nickname)
        } else if (nickname ?? "").isEmpty, let roomCode, !roomCode.isEmpty {
            parts.append(roomCode)
        }
        parts.append("上次打开 " + LinkParser.shortTime(lastOpenedAt))
        return parts.joined(separator: " · ")
    }
}

/// 分享文案 / 链接解析
enum LinkParser {

    private static let urlRegex = try! NSRegularExpression(
        pattern: #"https?://[A-Za-z0-9._~:/?#\[\]@!$&'()*+,;=%-]+"#,
        options: [.caseInsensitive]
    )

    private static let bareURLRegex = try! NSRegularExpression(
        pattern: #"(?:[A-Za-z0-9-]+\.)*(?:douyin\.com|kuaishou\.com|gifshow\.com|xiaohongshu\.com|xhslink\.com|taobao\.com|tb\.cn|weixin\.qq\.com|bilibili\.com|b23\.tv)/[A-Za-z0-9._~:/?#\[\]@!$&'()*+,;=%\-]*"#,
        options: [.caseInsensitive]
    )

    private static let trailingJunk = CharacterSet(charactersIn: " \t\r\n，。；;、！!？?）)】》」』\"'”’")

    private static let nicknamePatterns: [String] = [
        #"【\s*([^【】\n]{1,24}?)\s*的直播间\s*】"#,
        #"【\s*([^【】\n]{1,24}?)\s*正在直播"#,
        #"【\s*([^【】\n]{1,24}?)\s*的直播\s*】"#,
        #"([^\s，。,.!！?？:：【】\n]{1,20}?)\s*正在直播"#,
        #"(?:主播|昵称|博主|作者|直播账号)\s*[:：]\s*([^\s，。,;；\n]{1,20})"#,
        #"【\s*([^【】\n]{1,20}?)\s*】"#,
    ]

    private static let nicknameRegexes: [NSRegularExpression] = nicknamePatterns.compactMap {
        try? NSRegularExpression(pattern: $0)
    }

    private static let nicknameBlacklist: Set<String> = [
        "抖音", "快手", "小红书", "淘宝", "视频号", "微信", "哔哩哔哩", "bilibili", "B站",
        "直播", "直播间", "直播中", "直播回放", "回放", "分享", "视频", "主播", "TA", "ta",
        "新的直播", "一场直播", "精彩直播", "预约", "提前预约", "多人想看",
    ]

    /// 解析分享文案 / 链接；识别不到直播平台链接时返回 nil
    static func parse(_ raw: String) -> ParsedLink? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }

        guard let bare = extractURLString(from: text) else { return nil }
        let urlString = bare.lowercased().hasPrefix("http") ? bare : "https://" + bare
        guard let url = URL(string: urlString), let host = url.host?.lowercased(), !host.isEmpty else {
            return nil
        }
        guard let platform = detectPlatform(host: host, text: text) else { return nil }

        return ParsedLink(
            platform: platform,
            urlString: urlString,
            nickname: extractNickname(from: text),
            roomCode: extractRoomCode(from: url)
        )
    }

    /// Strict host check, used before native routing / short-link resolution.
    static func isXiaohongshuURL(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased(), ["https", "http"].contains(url.scheme?.lowercased() ?? ""),
              url.user == nil, url.password == nil else { return false }
        return Platform.xiaohongshu.hosts.contains { host == $0 || host.hasSuffix("." + $0) }
    }

    /// 仅测试昵称解析（自检 / 单元测试用）
    static func nickname(from text: String) -> String? {
        extractNickname(from: text)
    }

    // MARK: - URL

    private static func extractURLString(from text: String) -> String? {
        let ns = text as NSString
        let full = NSRange(location: 0, length: ns.length)

        if let m = urlRegex.firstMatch(in: text, options: [], range: full) {
            return trimURL(ns.substring(with: m.range))
        }
        if let m = bareURLRegex.firstMatch(in: text, options: [], range: full) {
            return trimURL(ns.substring(with: m.range))
        }
        return nil
    }

    private static func trimURL(_ raw: String) -> String {
        var s = raw
        while let last = s.unicodeScalars.last, trailingJunk.contains(last) {
            s.unicodeScalars.removeLast()
        }
        return s
    }

    private static func detectPlatform(host: String, text: String) -> Platform? {
        for platform in [Platform.channels, .taobao, .xiaohongshu, .kuaishou, .bilibili, .douyin] {
            for domain in platform.hosts where host == domain || host.hasSuffix("." + domain) {
                return platform
            }
        }
        for platform in [Platform.channels, .taobao, .xiaohongshu, .kuaishou, .bilibili, .douyin] {
            if platform.keywords.contains(where: { text.localizedCaseInsensitiveContains($0) }) {
                return platform
            }
        }
        return nil
    }

    private static func extractRoomCode(from url: URL) -> String? {
        // 优先取查询参数里的房间号（如视频号 /?roomid=123）
        if let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems {
            for item in items {
                let name = item.name.lowercased()
                if name.contains("room") || name == "id" || name == "eid" || name == "streamid" {
                    if let value = item.value, !value.isEmpty, value.count <= 28 { return value }
                }
            }
        }
        let comps = url.pathComponents.filter { $0 != "/" && !$0.isEmpty && $0 != "index.html" }
        if let last = comps.last, last.count <= 28, last.rangeOfCharacter(from: .letters.union(.decimalDigits)) != nil {
            return last
        }
        return nil
    }

    // MARK: - 昵称

    private static func extractNickname(from text: String) -> String? {
        let clean = stripURLs(from: text)
        let ns = clean as NSString
        let full = NSRange(location: 0, length: ns.length)

        for (index, regex) in nicknameRegexes.enumerated() {
            guard let m = regex.firstMatch(in: clean, options: [], range: full), m.numberOfRanges > 1 else {
                continue
            }
            let raw = ns.substring(with: m.range(at: 1))
            // 最后一个兜底规则「【...】」最容易误伤：里面带标点或活动文案就不当作昵称
            if index == nicknameRegexes.count - 1 {
                let banned = ["，", ",", "。", "~", "～", "！", "!", "？", "?", "预约", "直播", "关注", "福利"]
                if banned.contains(where: { raw.contains($0) }) { continue }
            }
            if let name = sanitizeNickname(raw) {
                return name
            }
        }
        return nil
    }

    private static func stripURLs(from text: String) -> String {
        var result = text
        for regex in [urlRegex, bareURLRegex] {
            let ns = result as NSString
            result = regex.stringByReplacingMatches(
                in: result,
                options: [],
                range: NSRange(location: 0, length: ns.length),
                withTemplate: " "
            )
        }
        return result
    }

    private static func sanitizeNickname(_ raw: String) -> String? {
        var name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        name = name.trimmingCharacters(in: CharacterSet(charactersIn: "【】[]（）()「」『』\"'“”‘’ "))
        // 「快手直播：老王」取冒号后的部分
        for sep in ["：", ":", "｜", "|"] {
            if let range = name.range(of: sep, options: .backwards) {
                let tail = String(name[range.upperBound...]).trimmingCharacters(in: .whitespaces)
                if !tail.isEmpty { name = tail }
            }
        }
        var stripping = true
        while stripping {
            stripping = false
            for prefix in ["来看", "快来看"] {
                if name.hasPrefix(prefix), name.count > prefix.count + 1 {
                    name.removeFirst(prefix.count)
                    stripping = true
                }
            }
        }
        for suffix in ["的直播间", "的直播", "正在直播", "直播间", "的"] {
            if name.hasSuffix(suffix), name.count > suffix.count {
                name.removeLast(suffix.count)
                break
            }
        }
        name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let lowered = name.lowercased()
        guard name.count >= 1, name.count <= 20 else { return nil }
        if nicknameBlacklist.contains(name) || nicknameBlacklist.contains(lowered) { return nil }
        if name.contains("人想看") || name.contains("人看过") { return nil }
        if name.hasPrefix("直播") && name.count <= 5 { return nil }
        // 至少包含一个文字或数字或字母（过滤纯符号）
        let hasMeaningful = name.unicodeScalars.contains { scalar in
            CharacterSet.alphanumerics.contains(scalar) || scalar.value >= 0x4E00
        }
        return hasMeaningful ? name : nil
    }

    // MARK: - 时间

    static func shortTime(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        let cal = Calendar.current
        if cal.isDateInToday(date) {
            f.dateFormat = "HH:mm"
            return "今天 " + f.string(from: date)
        }
        if cal.isDateInYesterday(date) {
            f.dateFormat = "HH:mm"
            return "昨天 " + f.string(from: date)
        }
        f.dateFormat = "MM/dd HH:mm"
        return f.string(from: date)
    }
}

