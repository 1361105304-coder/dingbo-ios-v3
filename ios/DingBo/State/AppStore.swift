import Foundation
import SwiftUI
import UIKit
import Combine

@MainActor
final class AppStore: ObservableObject {

    // MARK: - 界面状态

    @Published var tab: AppTab = .watch
    @Published var settings: DetectionSettings {
        didSet {
            guard settings != oldValue else { return }
            saveSettings()
            pushConfig()
            applyIdleTimer()
        }
    }

    /// 外观模式：默认跟随系统
    @Published var themeMode: ThemeMode {
        didSet {
            guard themeMode != oldValue else { return }
            UserDefaults.standard.set(themeMode.rawValue, forKey: AppConfig.themeKey)
        }
    }

    /// 自定义铃声的文件名（保存在 App Support 里）
    @Published private(set) var customRingtoneName: String?

    /// 最近一次粘贴 / 输入的分享文案
    @Published var draft: String = ""
    /// 最近打开过的直播间
    @Published var rooms: [RoomLink] = []
    /// 当前盯的直播间
    @Published var activeRoomID: UUID?

    /// 屏幕识别是否在进行（收到扩展的 ready / scan 事件后为 true）
    @Published private(set) var monitoring = false
    /// 扩展上报的识别阶段
    @Published private(set) var phase: WatchPhase = .idle
    @Published private(set) var statusLabel = "未布防"
    @Published private(set) var scans = 0
    @Published private(set) var hits = 0
    @Published private(set) var need = 2
    @Published private(set) var lastSnippet = ""
    @Published private(set) var lastMatched = ""
    @Published private(set) var lastZone = ""
    @Published private(set) var lastScanAt: Date?
    @Published private(set) var watchStartedAt: Date?

    /// 下播闹钟是否正在响
    @Published private(set) var isAlarming = false
    @Published private(set) var logs: [LogEntry] = []

    /// 当前响的是不是「测试下播提醒」
    var isTestAlarmActive: Bool { alarmIsTest }

    /// 点了「开始盯播」后正在等待系统广播扩展启动（用于引导遮罩）
    @Published private(set) var awaitingBroadcast = false
    /// 等待超过几秒仍未收到画面，显示更详细的排查提示
    @Published private(set) var broadcastSlow = false

    /// 顶部轻提示
    @Published var banner: String?

    /// Sheet 路由
    @Published var showSelfTest = false
    @Published var showUsage = false
    @Published var showLogs = false

    /// 回到前台时自增，让「本机应用」页重新检测安装状态
    @Published var installRevision = 0

    // MARK: - 私有

    private var observation: DarwinObservation?
    private var bannerTask: Task<Void, Never>?
    private var keepAliveCancelTask: Task<Void, Never>?
    private var awaitingTask: Task<Void, Never>?
    private var alarmIsTest = false
    private var lastLoggedHits = 0
    private var loggedLive = false

    // MARK: - 生命周期

    init() {
        let defaults = UserDefaults.standard
        // 先初始化没有默认值的属性，再读取其它数据
        themeMode = ThemeMode(rawValue: defaults.string(forKey: AppConfig.themeKey) ?? "") ?? .system
        customRingtoneName = defaults.string(forKey: AppConfig.customRingtoneKey)
        if let data = defaults.data(forKey: AppConfig.settingsKey),
           let saved = try? JSONDecoder().decode(DetectionSettings.self, from: data) {
            settings = saved
        } else {
            settings = DetectionSettings()
        }
        if let data = defaults.data(forKey: AppConfig.roomsKey),
           let saved = try? JSONDecoder().decode([RoomLink].self, from: data) {
            rooms = saved
        }
        activeRoomID = rooms.first?.id
        // 自定义铃声文件丢失时回退到内置来电铃声
        if settings.ringtone == .custom && RingtoneStore.customURL == nil {
            settings.ringtone = .ringtone
        }
        startBus()
        wireCallAlarm()
    }

    // MARK: - 来电式全屏提醒（CallKit）

    private func wireCallAlarm() {
        CallAlarm.shared.onAnswer = { [weak self] in
            Task { @MainActor [weak self] in
                self?.handleCallAnswered()
            }
        }
        CallAlarm.shared.onDecline = { [weak self] in
            Task { @MainActor [weak self] in
                self?.handleCallDeclined()
            }
        }
        CallAlarm.shared.onFailed = { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.addLog(.warning, "来电式提醒没弹出来", "系统不允许上报名下来电（勿扰 / 限制），已改用通知提醒")
            }
        }
    }

    /// 用户在系统来电界面点了「接听」：系统把 App 带到前台，继续用自定义全屏提醒
    private func handleCallAnswered() {
        guard isAlarming else { return }
        addLog(.info, "已接听提醒", "回到盯播，把滑块拖到最右即可停止响铃")
        CallAlarm.shared.dismiss()
        AlarmPlayer.shared.ensureRinging(
            ringtone: settings.ringtone,
            ring: settings.ringEnabled,
            vibrate: settings.vibrateEnabled
        )
        applyIdleTimer()
    }

    /// 用户在系统来电界面点了「拒绝」：视为已处理，停止本轮提醒
    private func handleCallDeclined() {
        guard isAlarming else { return }
        addLog(.info, "已拒绝来电提醒", "不再响铃")
        stopAlarm()
    }

    // MARK: - 与广播扩展通信

    private func startBus() {
        // Darwin 通知必须逐个注册固定名字（不能监听「全部通知」），名字清单见 BusName
        observation = DarwinBus.observe(BusName.hostObserved) { [weak self] name in
            Task { @MainActor [weak self] in
                self?.handle(name: name)
            }
        }
    }

    /// 把当前的确认次数 / 确认时长下发给扩展
    func pushConfig() {
        let count = min(max(settings.confirmCount, BusName.countRange.lowerBound), BusName.countRange.upperBound)
        let seconds = min(max(settings.confirmSeconds, BusName.secondsRange.lowerBound), BusName.secondsRange.upperBound)
        DarwinBus.post(BusName.configCount(count))
        DarwinBus.post(BusName.configSeconds(seconds))
    }

    // MARK: - 扩展事件

    private func handle(name: String) {
        switch name {
        case BusName.configRequest:
            pushConfig()

        case BusName.ready:
            awaitingBroadcast = false
            broadcastSlow = false
            awaitingTask?.cancel()
            awaitTaskCancelled()
            monitoring = true
            phase = .armed
            scans = 0
            hits = 0
            need = settings.confirmCount
            lastMatched = ""
            lastZone = ""
            lastScanAt = nil
            watchStartedAt = Date()
            lastLoggedHits = 0
            loggedLive = false
            statusLabel = "等待画面"
            keepAliveCancelTask?.cancel()
            AlarmPlayer.shared.startKeepAlive()
            applyIdleTimer()
            pushConfig()
            addLog(.info, "屏幕识别已启动", "切回直播 App，保持画面可见")

        case BusName.resumed:
            monitoring = true
            if phase == .idle { phase = .armed }
            if watchStartedAt == nil { watchStartedAt = Date() }
            refreshStatusLabel()
            AlarmPlayer.shared.startKeepAlive()
            applyIdleTimer()

        case BusName.scan:
            if awaitingBroadcast {
                awaitingBroadcast = false
                broadcastSlow = false
                awaitingTask?.cancel()
            }
            if !monitoring {
                // 扩展已经在跑但宿主不知道（比如 App 被系统重启过）：收到画面就接管
                monitoring = true
                if phase == .idle { phase = .armed }
                watchStartedAt = Date()
                lastLoggedHits = 0
                loggedLive = false
                AlarmPlayer.shared.startKeepAlive()
                applyIdleTimer()
                addLog(.info, "已接管进行中的屏幕识别", "收到屏幕画面，继续盯播")
            }
            scans += 1
            lastScanAt = Date()
            refreshStatusLabel()

        case BusName.live:
            hits = 0
            lastLoggedHits = 0
            phase = .live
            lastScanAt = Date()
            refreshStatusLabel()
            if !loggedLive {
                loggedLive = true
                addLog(.live, "看到直播画面", "画面确认在播，继续盯下播信号")
                if settings.notifyLive && !isAlarming {
                    showBanner("已看到直播画面，开始盯下播信号")
                    NotificationService.shared.post(
                        id: "dingbo.live",
                        title: "直播画面正常",
                        body: "盯播已看到直播画面，直播结束时会立刻提醒你",
                        ringtone: nil,
                        timeSensitive: false
                    )
                }
            }

        case BusName.reviewTop, BusName.reviewFull:
            let zone = (name == BusName.reviewTop) ? "top" : "full"
            hits += 1
            lastZone = zone
            lastMatched = "直播已结束"
            need = zone == "top" ? settings.confirmCount : max(3, settings.confirmCount + 1)
            phase = .reviewing
            lastScanAt = Date()
            refreshStatusLabel()
            if lastLoggedHits != hits {
                lastLoggedHits = hits
                addLog(.review, "发现下播信号 · 复核中",
                       "\(zoneText) · 命中「\(lastMatched)」· \(hits)/\(need) 次")
            }

        case BusName.reviewCancel:
            if phase == .reviewing {
                hits = 0
                lastLoggedHits = 0
                phase = loggedLive ? .live : .armed
                refreshStatusLabel()
                addLog(.info, "复核撤销，继续盯播", "画面中已没有稳定的下播提示")
            }

        case BusName.endedTop, BusName.endedFull:
            // 扩展确认下播后会每 2 秒重发一次；已经在响铃就忽略重复的
            guard !isAlarming else { return }
            let zone = (name == BusName.endedTop) ? "top" : "full"
            lastZone = zone
            lastMatched = "直播已结束"
            need = zone == "top" ? settings.confirmCount : max(3, settings.confirmCount + 1)
            hits = max(hits, need)
            phase = .ended
            statusLabel = "已下播"
            lastScanAt = Date()
            addLog(.ended, "确认下播", "\(zoneText) · 命中「\(lastMatched)」")
            triggerAlarm(test: false)

        case BusName.paused:
            statusLabel = "已暂停"
            addLog(.warning, "屏幕识别已暂停", "在控制中心点继续录屏即可恢复")

        case BusName.stopped:
            let wasMonitoring = monitoring
            awaitingBroadcast = false
            broadcastSlow = false
            awaitingTask?.cancel()
            monitoring = false
            phase = .idle
            statusLabel = "未布防"
            hits = 0
            watchStartedAt = nil
            lastLoggedHits = 0
            loggedLive = false
            AlarmPlayer.shared.stopKeepAlive()
            applyIdleTimer()
            if wasMonitoring {
                addLog(.warning, "屏幕识别已停止", "本次共扫描 \(scans) 次")
            }

        default:
            break
        }
    }

    /// 宿主侧的阶段文案，和扩展里 WatchEngine.statusLabel 保持一致
    private func refreshStatusLabel() {
        switch phase {
        case .idle:
            statusLabel = "未布防"
        case .armed:
            statusLabel = scans == 0 ? "等待画面" : "盯播中"
        case .live:
            statusLabel = "直播中"
        case .reviewing:
            statusLabel = "复核中"
        case .ended:
            statusLabel = "已下播"
        }
    }

    private var zoneText: String {
        lastZone == "top" ? "顶部横幅" : "整屏识别"
    }

    // MARK: - 开始 / 停止

    /// 点「我已进房，开始盯播」时调用：清空上一轮记录、启动保活并唤起系统广播弹窗
    func prepareForStart() {
        guard !monitoring else { return }
        scans = 0
        hits = 0
        need = settings.confirmCount
        lastSnippet = ""
        lastMatched = ""
        lastZone = ""
        lastScanAt = nil
        watchStartedAt = nil
        lastLoggedHits = 0
        loggedLive = false

        NotificationService.shared.requestAuthorization()
        AlarmPlayer.shared.startKeepAlive()
        pushConfig()
        addLog(.info, "准备开启屏幕识别", "在系统弹窗中选择「盯播」，再点「开始直播」")

        awaitingBroadcast = true
        broadcastSlow = false
        awaitingTask?.cancel()
        awaitingTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 4_500_000_000)
            guard !Task.isCancelled else { return }
            guard let self else { return }
            if self.awaitingBroadcast && !self.monitoring {
                self.broadcastSlow = true
            }
        }

        // 若一直没开始，20 秒后停掉保活，避免白耗电
        keepAliveCancelTask?.cancel()
        keepAliveCancelTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 20_000_000_000)
            guard !Task.isCancelled else { return }
            guard let self else { return }
            if !self.monitoring && !self.isAlarming {
                AlarmPlayer.shared.stopKeepAlive()
            }
        }
    }

    /// 遮罩里点「重新打开系统弹窗」
    func reopenBroadcastPicker() {
        broadcastSlow = false
        addLog(.info, "再次打开系统弹窗", "请选中「盯播」再点「开始直播」")
        BroadcastStarter.start()
    }

    /// 遮罩里点「取消」
    func cancelAwaitingBroadcast() {
        awaitingBroadcast = false
        broadcastSlow = false
        awaitingTask?.cancel()
        keepAliveCancelTask?.cancel()
        if !monitoring {
            AlarmPlayer.shared.stopKeepAlive()
        }
        addLog(.info, "已取消开始屏幕识别", nil)
    }

    private func awaitTaskCancelled() {
        awaitingTask = nil
    }

    /// 主动停止盯播（通知扩展结束屏幕广播，并立即更新界面）
    func stopMonitoring() {
        let wasMonitoring = monitoring
        keepAliveCancelTask?.cancel()
        awaitingTask?.cancel()
        awaitingBroadcast = false
        broadcastSlow = false
        monitoring = false
        phase = .idle
        statusLabel = "未布防"
        hits = 0
        watchStartedAt = nil
        lastLoggedHits = 0
        loggedLive = false
        CallAlarm.shared.dismiss()
        DarwinBus.post(BusName.commandStop)
        AlarmPlayer.shared.stopKeepAlive()
        applyIdleTimer()
        if wasMonitoring {
            addLog(.warning, "已停止盯播", "屏幕录制将在约 1 秒内结束")
        }
    }

    // MARK: - 提醒

    /// 测试下播提醒（不影响正在进行的盯播）
    func testAlarm() {
        guard !isAlarming else { return }
        addLog(.review, "测试下播提醒", "按当前铃声循环响铃并振动，滑动停止后结束")
        triggerAlarm(test: true)
    }

    private func triggerAlarm(test: Bool) {
        guard !isAlarming else { return }
        alarmIsTest = test
        isAlarming = true
        NotificationService.shared.requestAuthorization()
        AlarmPlayer.shared.startAlarm(
            ringtone: settings.ringtone,
            ring: settings.ringEnabled,
            vibrate: settings.vibrateEnabled
        )

        let title = test ? "测试提醒：直播已结束" : "直播已结束"
        let body: String
        if let room = activeRoom {
            body = "\(room.title) 已下播，点按打开盯播"
        } else if !lastMatched.isEmpty {
            body = "检测到「\(lastMatched)」，点按停止提醒"
        } else {
            body = "主播已下播，点按打开盯播"
        }
        NotificationService.shared.post(
            id: "dingbo.end",
            title: title,
            body: body,
            ringtone: settings.ringEnabled ? settings.ringtone : nil,
            timeSensitive: true
        )

        // 人在别的 App 里或锁屏时：普通通知只能出一条横幅，
        // 这里再用系统来电样式（CallKit）全屏弹一次，接听即回到盯播
        if !test, settings.callStyleAlert, UIApplication.shared.applicationState != .active {
            CallAlarm.shared.reportIncoming(callerName: "直播已结束")
            addLog(.info, "来电式全屏提醒", "已用系统来电样式弹出，接听进入盯播 / 拒绝停止提醒")
        }
        applyIdleTimer()
    }

    /// 停止响铃；真实的盯播提醒停止后会自动结束本轮盯播
    func stopAlarm() {
        guard isAlarming else { return }
        CallAlarm.shared.dismiss()
        let wasTest = alarmIsTest
        isAlarming = false
        alarmIsTest = false
        AlarmPlayer.shared.stopAlarm()
        NotificationService.shared.cancel(id: "dingbo.end")
        if wasTest {
            if monitoring { AlarmPlayer.shared.startKeepAlive() }
            applyIdleTimer()
        } else if monitoring {
            stopMonitoring()
        } else {
            applyIdleTimer()
        }
    }

    /// 试听当前铃声（约 4 秒）
    func previewRingtone() {
        guard !isAlarming else { return }
        AlarmPlayer.shared.preview(
            ringtone: settings.ringtone,
            ring: true,
            vibrate: settings.vibrateEnabled
        )
    }

    // MARK: - 直播间链接

    /// 界面展示用的阶段：不在盯播时一律为 idle
    var watchPhase: WatchPhase {
        guard monitoring else { return .idle }
        return phase == .idle ? .armed : phase
    }

    var parsedDraft: ParsedLink? {
        LinkParser.parse(draft)
    }

    /// 当前盯的直播间：只认「用链接打开过」的那一个；手动进房时没有主播昵称
    var activeRoom: RoomLink? {
        guard let id = activeRoomID else { return nil }
        return rooms.first(where: { $0.id == id })
    }

    /// 粘贴板里如果有内容，填入输入框
    func pasteFromPasteboard() {
        if let text = UIPasteboard.general.string,
           !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            draft = text
        }
    }

    func clearDraft() {
        draft = ""
    }

    /// 用链接打开过之后才有主播昵称：只回查历史记录，不提前展示解析结果
    func openedNickname(for parsed: ParsedLink) -> String? {
        guard let room = rooms.first(where: { $0.urlString == parsed.urlString }) else { return nil }
        guard let name = room.nickname, !name.isEmpty else { return nil }
        return name
    }

    /// 用已识别的链接打开直播 App
    func openDraft() {
        guard let parsed = parsedDraft else { return }
        let room = upsertRoom(parsed)
        activeRoomID = room.id
        openURL(parsed.urlString)
    }

    /// 从最近记录打开
    func openRoom(_ room: RoomLink) {
        draft = room.urlString
        activeRoomID = room.id
        if let idx = rooms.firstIndex(where: { $0.id == room.id }) {
            var updated = rooms.remove(at: idx)
            updated.lastOpenedAt = Date()
            rooms.insert(updated, at: 0)
            saveRooms()
        }
        openURL(room.urlString)
    }

    /// 盯播中：切回直播间
    func returnToRoom() {
        if let room = activeRoom {
            openURL(room.urlString)
        } else if let platform = parsedDraft?.platform {
            openApp(platform)
        }
    }

    func upsertRoom(_ parsed: ParsedLink) -> RoomLink {
        if let idx = rooms.firstIndex(where: { $0.urlString == parsed.urlString }) {
            var room = rooms.remove(at: idx)
            room.lastOpenedAt = Date()
            room.platform = parsed.platform
            if let name = parsed.nickname, !name.isEmpty { room.nickname = name }
            if room.roomCode == nil { room.roomCode = parsed.roomCode }
            rooms.insert(room, at: 0)
            saveRooms()
            return room
        }
        let room = RoomLink(
            urlString: parsed.urlString,
            platform: parsed.platform,
            nickname: parsed.nickname,
            note: nil,
            roomCode: parsed.roomCode,
            lastOpenedAt: Date()
        )
        rooms.insert(room, at: 0)
        if rooms.count > 30 { rooms = Array(rooms.prefix(30)) }
        saveRooms()
        return room
    }

    func renameRoom(_ room: RoomLink, to newName: String) {
        guard let idx = rooms.firstIndex(where: { $0.id == room.id }) else { return }
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        rooms[idx].note = trimmed.isEmpty ? nil : String(trimmed.prefix(24))
        saveRooms()
    }

    func removeRoom(_ room: RoomLink) {
        rooms.removeAll(where: { $0.id == room.id })
        if activeRoomID == room.id { activeRoomID = rooms.first?.id }
        saveRooms()
    }

    func clearRooms() {
        rooms.removeAll()
        activeRoomID = nil
        saveRooms()
        showBanner("已清空最近链接")
    }

    private func saveRooms() {
        if let data = try? JSONEncoder().encode(rooms) {
            UserDefaults.standard.set(data, forKey: AppConfig.roomsKey)
        }
    }

    // MARK: - 本机应用

    func isInstalled(_ platform: Platform) -> Bool {
        guard let url = URL(string: platform.schemeURL) else { return false }
        return UIApplication.shared.canOpenURL(url)
    }

    func openApp(_ platform: Platform) {
        // 从「本机应用」手动进房：不沿用上一个链接带来的主播昵称
        activeRoomID = nil
        if let url = URL(string: platform.schemeURL), UIApplication.shared.canOpenURL(url) {
            UIApplication.shared.open(url)
        } else if let store = platform.storeURL {
            UIApplication.shared.open(store)
        }
    }

    // MARK: - 自定义铃声

    /// 从「文件」里选的音频：复制到 App Support 并设为当前铃声
    func importCustomRingtone(from url: URL) {
        do {
            let name = try RingtoneStore.save(from: url)
            customRingtoneName = name
            settings.ringtone = .custom
            showBanner("已设为自定义铃声：\(name)")
        } catch {
            showBanner("无法使用这个音频：\(error.localizedDescription)")
        }
    }

    func clearCustomRingtone() {
        RingtoneStore.clear()
        customRingtoneName = nil
        if settings.ringtone == .custom {
            settings.ringtone = .ringtone
        }
        showBanner("已清除自定义铃声")
    }

    private func openURL(_ string: String) {
        guard let url = URL(string: string) else { return }
        UIApplication.shared.open(url)
    }

    // MARK: - 前台 / 计时器

    func handleForeground() {
        installRevision += 1
        if CallAlarm.shared.isRinging {
            // 用户自己切回 App / 点了通知：系统来电界面收起，交给自定义全屏页
            CallAlarm.shared.dismiss()
        }
        if isAlarming {
            AlarmPlayer.shared.ensureRinging(
                ringtone: settings.ringtone,
                ring: settings.ringEnabled,
                vibrate: settings.vibrateEnabled
            )
        }
        applyIdleTimer()
    }

    private func applyIdleTimer() {
        UIApplication.shared.isIdleTimerDisabled = (monitoring && settings.keepScreenOn) || isAlarming
    }

    // MARK: - 提示与日志

    func showBanner(_ text: String) {
        banner = text
        bannerTask?.cancel()
        bannerTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_800_000_000)
            guard !Task.isCancelled else { return }
            guard let self else { return }
            if self.banner == text { self.banner = nil }
        }
    }

    private func addLog(_ kind: LogEntry.Kind, _ title: String, _ detail: String? = nil) {
        logs.insert(LogEntry(date: Date(), kind: kind, title: title, detail: detail), at: 0)
        if logs.count > 60 { logs.removeLast(logs.count - 60) }
    }

    func clearLogs() {
        logs.removeAll()
    }

    // MARK: - 设置持久化

    private func saveSettings() {
        if let data = try? JSONEncoder().encode(settings) {
            UserDefaults.standard.set(data, forKey: AppConfig.settingsKey)
        }
    }

    func resetSettings() {
        settings = DetectionSettings()
        showBanner("已恢复默认设置")
    }
}
