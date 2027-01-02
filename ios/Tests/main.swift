import Foundation
import CoreGraphics

// 纯 Swift 自检：在 macOS / Linux 上直接编译 Shared/DetectionEngine.swift + 本文件运行。
// 用法：swiftc Shared/DetectionEngine.swift Tests/main.swift -o /tmp/engine-check && /tmp/engine-check

var failures = 0
var checks = 0

func expect(_ condition: Bool, _ message: String) {
    checks += 1
    if !condition {
        failures += 1
        print("  FAIL: \(message)")
    }
}

func line(_ text: String, midY: CGFloat, height: CGFloat = 0.03, x: CGFloat = 0.2, width: CGFloat = 0.6) -> OCRLine {
    OCRLine(text: text, box: CGRect(x: x, y: midY - height / 2, width: width, height: height))
}

print("== 规则层 ==")

// 1. 抖音下播页：顶部大字横幅 + 1人看过 + 多人想看 → 强信号（即使有「人想看」「人看过」）
let douyinEnded: [OCRLine] = [
    line("13:53", midY: 0.975, height: 0.012, x: 0.08, width: 0.12),
    line("直播已结束", midY: 0.93, height: 0.035, x: 0.36, width: 0.28),
    line("Bas Studio & 商艺社", midY: 0.83, height: 0.022, x: 0.2, width: 0.45),
    line("1人看过", midY: 0.80, height: 0.016, x: 0.2, width: 0.16),
    line("提前预约，锁定下场精彩直播~", midY: 0.67, height: 0.018, x: 0.08, width: 0.6),
    line("多人想看", midY: 0.59, height: 0.018, x: 0.08, width: 0.2),
]
var v = DetectionRules.classify(lines: douyinEnded)
expect(v.kind == .strongEnded, "抖音顶部横幅应为强信号，实际 \(v.kind.rawValue)")
expect(v.zone == "top", "抖音横幅区域应为 top")
expect(v.matched?.contains("直播已结束") == true, "命中文案应包含 直播已结束")

// 2. 评论里的疑问句不算下播
let commentOnly: [OCRLine] = [
    line("直播结束了吗", midY: 0.3, height: 0.02),
    line("1.2万人看过", midY: 0.6, height: 0.016),
]
v = DetectionRules.classify(lines: commentOnly)
expect(v.kind == .live, "评论区的「直播结束了吗」不应误判，实际 \(v.kind.rawValue)")

// 3. 顶部但字很小 → 不算强信号，降为普通信号
let smallTop = [line("直播已结束", midY: 0.95, height: 0.01, x: 0.4, width: 0.15)]
v = DetectionRules.classify(lines: smallTop)
expect(v.kind == .ended && v.zone == "full", "顶部小字应为普通信号，实际 \(v.kind.rawValue)/\(v.zone ?? "-")")

// 4. 画面中部的「直播已结束」→ 普通信号
let centerEnded = [line("直播已结束", midY: 0.5, height: 0.04, x: 0.3, width: 0.4)]
v = DetectionRules.classify(lines: centerEnded)
expect(v.kind == .ended && v.zone == "full", "画面中部结束提示应为普通信号")

// 5. OCR 把一句话拆成两行 → 拼接后仍能识别
let splitEnded = [
    line("直播已结", midY: 0.5, height: 0.035),
    line("束了", midY: 0.45, height: 0.035, x: 0.2, width: 0.1),
]
v = DetectionRules.classify(lines: splitEnded)
expect(v.kind == .ended, "跨行拆分应能识别，实际 \(v.kind.rawValue)")

// 6. 各类信号
expect(DetectionRules.classify(lines: [line("3.2万人看过", midY: 0.3, height: 0.016)]).kind == .live, "3.2万人看过 → live")
expect(DetectionRules.classify(lines: [line("485人想看", midY: 0.3, height: 0.016)]).kind == .notLive, "485人想看 → notLive")
expect(DetectionRules.classify(lines: [line("主播已下播", midY: 0.5, height: 0.04)]).kind == .ended, "主播已下播 → ended")
expect(DetectionRules.classify(lines: [line("本场直播已结束，感谢观看", midY: 0.9, height: 0.03)]).kind == .strongEnded, "本场直播已结束，感谢观看 → strongEnded")
expect(DetectionRules.classify(lines: [line("今天天气不错", midY: 0.5, height: 0.02)]).kind == .unclear, "无关文字 → unclear")

// 3.2.0: keywords work across the whole screen; nearby OCR fragments only.
expect(DetectionRules.classify(lines: [line("本场直播已结束", midY: 0.17)]).isEnded, "底部明确结束文字也要识别")
expect(!DetectionRules.classify(lines: [line("如果直播已结束怎么办", midY: 0.9)]).isEnded, "不应误判假设文案")
expect(!DetectionRules.classify(lines: [line("识别到直播已结束", midY: 0.9)]).isEnded, "不应误判识别测试自身的说明")
expect(!DetectionRules.classify(lines: [line("直播已结", midY: 0.9), line("束", midY: 0.15)]).isEnded, "不拼接相隔很远的 OCR 行")
expect(LinkParser.isXiaohongshuURL(URL(string: "https://xhslink.com/a/test")!), "合法小红书分享域名")
expect(!LinkParser.isXiaohongshuURL(URL(string: "https://xhslink.com.example.org/a/test")!), "拒绝伪造小红书域名")

print("== 状态机 ==")

let t0 = Date(timeIntervalSince1970: 1_000)

// 7. 强信号：默认 2 次 + 2 秒
let engine = WatchEngine(config: EngineConfig(confirmCount: 2, confirmSeconds: 2))
engine.arm(at: t0)
var events = engine.process(lines: douyinEnded, at: t0)
expect(events.contains(.reviewing(hits: 1, need: 2, strong: true)), "首次命中应进入复核 1/2")
expect(engine.phase == .reviewing, "首次命中后 phase 应为 reviewing")
events = engine.process(lines: douyinEnded, at: t0.addingTimeInterval(1.0))
expect(!events.contains(.endedConfirmed(strong: true)), "未满确认时长不应确认")
events = engine.process(lines: douyinEnded, at: t0.addingTimeInterval(2.1))
expect(events.contains(.endedConfirmed(strong: true)), "2 次 + 2 秒后应确认下播")
expect(engine.phase == .ended, "确认后 phase 应为 ended")
expect(engine.statusLabel == "已下播", "状态文案应为 已下播")

// 8. 已下播后不再重复触发
events = engine.process(lines: douyinEnded, at: t0.addingTimeInterval(3.0))
expect(events.isEmpty, "ended 状态不应再次触发事件")

// 9. 进房时主播已下播（从未见过直播中）→ 仍然触发（修复旧版永不提醒的问题）
let engine2 = WatchEngine(config: EngineConfig(confirmCount: 2, confirmSeconds: 2))
engine2.arm(at: t0)
_ = engine2.process(lines: douyinEnded, at: t0)
events = engine2.process(lines: douyinEnded, at: t0.addingTimeInterval(2.5))
expect(events.contains(.endedConfirmed(strong: true)), "未见过直播中也要能在结束页触发")

// 10. 普通信号更严格：3 次 + 3.5 秒
let engine3 = WatchEngine(config: EngineConfig(confirmCount: 2, confirmSeconds: 2))
engine3.arm(at: t0)
events = engine3.process(lines: centerEnded, at: t0)
expect(events.contains(.reviewing(hits: 1, need: 3, strong: false)), "普通信号首次复核应为 1/3")
_ = engine3.process(lines: centerEnded, at: t0.addingTimeInterval(1.5))
events = engine3.process(lines: centerEnded, at: t0.addingTimeInterval(3.0))
expect(!events.contains(.endedConfirmed(strong: false)), "普通信号 3 秒内不应确认")
events = engine3.process(lines: centerEnded, at: t0.addingTimeInterval(3.6))
expect(events.contains(.endedConfirmed(strong: false)), "普通信号 3 次 + 3.5 秒后应确认")

// 11. 复核途中出现「N 人想看」→ 撤销复核
let engine4 = WatchEngine(config: EngineConfig(confirmCount: 2, confirmSeconds: 2))
engine4.arm(at: t0)
_ = engine4.process(lines: centerEnded, at: t0)
_ = engine4.process(lines: [line("12人想看", midY: 0.5, height: 0.016)], at: t0.addingTimeInterval(1))
expect(engine4.pendingHits == 0 && engine4.phase == .armed, "人想看应撤销复核")
_ = engine4.process(lines: centerEnded, at: t0.addingTimeInterval(2))
events = engine4.process(lines: centerEnded, at: t0.addingTimeInterval(3))
expect(!events.contains(.endedConfirmed(strong: false)), "撤销后计数应重新计算")

// 12. 直播中 + 开播事件
let engine5 = WatchEngine(config: EngineConfig(confirmCount: 2, confirmSeconds: 2))
engine5.arm(at: t0)
events = engine5.process(lines: [line("1.2万人看过", midY: 0.25, height: 0.016)], at: t0)
expect(events.contains(.liveStarted), "首次看到 N人看过 应触发 liveStarted")
expect(engine5.phase == .live && engine5.statusLabel == "直播中", "状态应为 直播中")
events = engine5.process(lines: [line("1.3万人看过", midY: 0.25, height: 0.016)], at: t0.addingTimeInterval(1))
expect(events.isEmpty, "持续直播中不应重复触发 liveStarted")

// 13. 复核期间画面持续读不到字超过阈值 → 撤销复核
let engine6 = WatchEngine(config: EngineConfig(confirmCount: 2, confirmSeconds: 2))
engine6.arm(at: t0)
_ = engine6.process(lines: centerEnded, at: t0)
_ = engine6.process(lines: [], at: t0.addingTimeInterval(1))
expect(engine6.phase == .reviewing, "偶尔空帧不应立即撤销")
_ = engine6.process(lines: [], at: t0.addingTimeInterval(7))
expect(engine6.phase == .armed && engine6.pendingHits == 0, "长时间无有效信号应撤销复核")

// 14. 配置边界
let engine7 = WatchEngine()
engine7.setConfig(EngineConfig(confirmCount: 99, confirmSeconds: -3))
expect(engine7.config.confirmCount == 5 && engine7.config.confirmSeconds == 0, "配置应被钳制到合法范围")


print("== 链接与昵称解析 ==")

do {
    let text = "7.62 复制打开抖音，看看【Bas Studio & 商艺社的直播间】 https://v.douyin.com/_rcstr0KySI/"
    let p = LinkParser.parse(text)
    expect(p?.platform == .douyin, "抖音分享文案应识别为抖音")
    expect(p?.nickname == "Bas Studio & 商艺社", "应解析出主播昵称，实际 \(p?.nickname ?? "nil")")
    expect(p?.urlString == "https://v.douyin.com/_rcstr0KySI/", "应提取完整链接，实际 \(p?.urlString ?? "nil")")
    expect(p?.roomCode == "_rcstr0KySI", "应提取房间短码")
}
do {
    let p = LinkParser.parse("快手直播：老王正在直播 https://v.kuaishou.com/abc123，快来看")
    expect(p?.platform == .kuaishou, "快手链接应识别为快手")
    expect(p?.nickname == "老王", "应解析出快手主播昵称，实际 \(p?.nickname ?? "nil")")
}
do {
    let p = LinkParser.parse("来小红书看【雪千寻的直播】 http://xhslink.com/a/xyz")
    expect(p?.platform == .xiaohongshu, "小红书链接应识别为小红书")
    expect(p?.nickname == "雪千寻", "应解析出小红书昵称，实际 \(p?.nickname ?? "nil")")
}
do {
    let p = LinkParser.parse("【直播中】 https://live.douyin.com/123456?enter_from=share")
    expect(p?.platform == .douyin, "直播间链接应识别为抖音")
    expect(p?.nickname == nil, "【直播中】不应被当作昵称，实际 \(p?.nickname ?? "nil")")
    expect(p?.roomCode == "123456", "应提取房间号")
}
do {
    let p = LinkParser.parse("v.douyin.com/abcDEF/")
    expect(p?.platform == .douyin, "裸域名也应识别为抖音")
    expect(p?.urlString == "https://v.douyin.com/abcDEF/", "裸域名应补全 https")
}
do {
    let p = LinkParser.parse("微信视频号直播：小雅正在直播 https://channels.weixin.qq.com/web/pages/live?roomid=123")
    expect(p?.platform == .channels, "视频号链接应识别为视频号，实际 \(p?.platform.rawValue ?? "nil")")
    expect(p?.nickname == "小雅", "视频号文案应解析出主播昵称，实际 \(p?.nickname ?? "nil")")
}
do {
    let p = LinkParser.parse("https://channels.weixin.qq.com/web/pages/live?roomid=888")
    expect(p?.platform == .channels, "channels.weixin.qq.com 应识别为视频号")
    expect(p?.roomCode == "888", "应能从链接查询参数提取房间号，实际 \(p?.roomCode ?? "nil")")
}
expect(LinkParser.parse("https://example.com/abc") == nil, "非直播平台链接应返回 nil")
expect(LinkParser.parse("随便一段没有链接的文字") == nil, "没有链接应返回 nil")
expect(LinkParser.nickname(from: "【提前预约，锁定下场精彩直播~】") == nil, "带标点的活动文案不应被当作昵称")

print("== 录像画质 ==")
let hd = RecordingQuality.hd.dimensions(width: 1290, height: 2796)
expect(hd.0 == 720 && hd.1 == 1560, "720p 竖屏短边限制")
let fhd = RecordingQuality.fullHD.dimensions(width: 2796, height: 1290)
expect(fhd.0 == 2340 && fhd.1 == 1080, "1080p 横屏短边限制")
let smaller = RecordingQuality.fullHD.dimensions(width: 640, height: 1136)
expect(smaller.0 == 640 && smaller.1 == 1136, "不放大低分辨率输入")
let native = RecordingQuality.native.dimensions(width: 1290, height: 2796)
expect(native.0 == 1290 && native.1 == 2796, "保留系统分辨率")
let padHD = RecordingQuality.hd.dimensions(width: 2048, height: 2732)
expect(padHD.0 == 720 && padHD.1 == 960, "iPad 4:3 竖屏 720p")
let padFullHD = RecordingQuality.fullHD.dimensions(width: 2732, height: 2048)
expect(padFullHD.0 == 1440 && padFullHD.1 == 1080, "iPad 4:3 横屏 1080p")
let padNative = RecordingQuality.native.dimensions(width: 2732, height: 2048)
expect(padNative.0 == 2732 && padNative.1 == 2048, "iPad 系统分辨率不裁切")
print("== 系统铃声升级迁移 ==")
do {
    let old = Data(#"{"confirmCount":4,"ringEnabled":false,"ringtone":"classic","vibrateEnabled":false}"#.utf8)
    let migrated = try JSONDecoder().decode(DetectionSettings.self, from: old)
    expect(migrated.confirmCount == 4 && !migrated.ringEnabled && !migrated.vibrateEnabled, "旧铃声字段应忽略，保留其他设置")
    let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(migrated)) as? [String: Any]
    expect(json?["ringtone"] == nil, "不保存旧铃声选项")
} catch {
    expect(false, "旧铃声设置迁移失败")
}
print(failures == 0 ? "ALL PASSED (\(checks) checks)" : "FAILED: \(failures)/\(checks)")
exit(failures == 0 ? 0 : 1)

