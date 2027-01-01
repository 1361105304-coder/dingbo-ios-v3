import Foundation
import SwiftUI
import UIKit
import Combine
import Photos

@MainActor
final class AppStore: ObservableObject {

    // MARK: - 界面状态

    @Published var tab: AppTab = .watch
    @Published private(set) var ringtone = RingtoneLibrary.load()
    @Published private(set) var importingRingtone = false
    @Published private(set) var isPreviewingRingtone = false
    @Published var recordingEnabled = false
    @Published var recordingQuality: RecordingQuality = .hd
    @Published private(set) var recordingStatus: String? = nil

    func enableRecording(_ quality: RecordingQuality) async {
        guard !monitoring, !awaitingBroadcast else { return }
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            recordingEnabled = false
            showBanner("未授权相册写入，仍可仅盯播")
            return
        }
        guard !monitoring, !awaitingBroadcast else { return }
        recordingQuality = quality
        recordingEnabled = true
        recordingStatus = nil
    }

    private func pushRecordingConfig() {
        DarwinBus.post(recordingEnabled ? BusName.recordMode(recordingQuality) : BusName.recordOff)
    }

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
    @Published private(set) var alarmStartedAt: Date?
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
    private var systemRingTask: Task<Void, Never>?
    private var roomOpenTask: Task<Void, Never>?
    private var previewStopTask: Task<Void, Never>?
    private var callRequestedForAlarm = false
    private var alarmNotificationTitle = ""
    private var alarmNotificationBody = ""
    private var lastLoggedHits = 0
    private var loggedLive = false

    // MARK: - 生命周期

    init() {
        let defaults = UserDefaults.standard
        // 先初始化没有默认值的属性，再读取其它数据
        themeMode = ThemeMode(rawValue: defaults.string(forKey: AppConfig.themeKey) ?? "") ?? .system
        var loadedSettings = DetectionSettings()
        if let data = defaults.data(forKey: AppConfig.settingsKey),
           let saved = try? JSONDecoder().decode(DetectionSettings.self, from: data) {
            loadedSettings = saved
        }
        // 3.1.2 首次启动按本次要求启用全屏优先，其余设置保留。
        if !defaults.bool(forKey: "dingbo.priorityAlarm.migrated.v312") {
            loadedSettings.fullScreenAlarm = true
            loadedSettings.callStyleAlert = true
            if let data = try? JSONEncoder().encode(loadedSettings) {
                defaults.set(data, forKey: AppConfig.settingsKey)
                defaults.set(true, forKey: "dingbo.priorityAlarm.migrated.v312")
            }
        }
        settings = loadedSettings
        if let data = defaults.data(forKey: AppConfig.roomsKey),
           let saved = try? JSONDecoder().decode([RoomLink].self, from: data) {
            rooms = saved
        }
        activeRoomID = rooms.first?.id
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
        CallAlarm.shared.onPresented = { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.isAlarming, CallAlarm.shared.isRinging else { return }
                // 系统优先：系统接受来电请求后才补充无声通知，方便返回盯播。
                NotificationService.shared.post(id: "dingbo.end", title: self.alarmNotificationTitle,
                                                body: self.alarmNotificationBody, ring: false)
                self.addLog(.info, "系统来电已请求", "全屏或横幅由 iOS 决定")
            }
        }
        CallAlarm.shared.onFailed = { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.isAlarming else { return }
                self.addLog(.warning, "来电式提醒未完成", "已切换至长音通知")
                self.routeAlarmAudio()
            }
        }
    }

    /// 系统来电接听后收起来电；若未返回盯播，用户可点通知进入自定义全屏提醒
    private func handleCallAnswered() {
        guard isAlarming else { return }
        addLog(.info, "已响应系统提醒", "在盯播内向右滑动即可关闭")
        CallAlarm.shared.dismiss()
        routeAlarmAudio(delayFirst: true)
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
            pushRecordingConfig()

        case BusName.recordStarted:
            recordingStatus = "录像中"
        case BusName.recordSaving:
            recordingStatus = "正在保存"
        case BusName.recordSaved:
            recordingStatus = "已保存到相册"
            showBanner("录像已保存到相册")
        case BusName.recordFailed:
            recordingStatus = "录像未保存"
            showBanner("录像失败，盯播不受影响")
            addLog(.warning, "录像失败", "请检查相册权限及剩余空间")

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
            pushRecordingConfig()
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
                        ring: false,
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
            // 每轮只触发一次。关闭后忽略扩展在停止过程中送达的旧下播事件。
            guard monitoring, phase != .ended, !isAlarming else { return }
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
            recordingEnabled = false
            recordingQuality = .hd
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
        recordingStatus = recordingEnabled ? "等待录像" : nil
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
        if isAlarming {
            stopAlarm()
            if !monitoring { return }
        }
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
        recordingEnabled = false
        recordingQuality = .hd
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
        addLog(.review, "测试下播提醒", "使用当前所选铃声，滑动停止后结束")
        triggerAlarm(test: true)
    }

    private func triggerAlarm(test: Bool) {
        guard !isAlarming else { return }
        alarmIsTest = test
        alarmStartedAt = Date()
        callRequestedForAlarm = false
        isAlarming = true
        NotificationService.shared.requestAuthorization()
        stopRingtonePreview()
        NotificationService.shared.cancel(id: "dingbo.preview")
        AlarmPlayer.shared.startAlarm(vibrate: settings.vibrateEnabled)

        let title = test ? "测试提醒：直播已结束" : "直播已结束"
        let body: String
        if let room = activeRoom {
            body = "\(room.title) 已下播，点按打开盯播"
        } else if !lastMatched.isEmpty {
            body = "检测到「\(lastMatched)」，点按停止提醒"
        } else {
            body = "主播已下播，点按打开盯播"
        }
        alarmNotificationTitle = title
        alarmNotificationBody = body

        // 前台持续播放；其他 App 前台时优先请求系统来电。
        if UIApplication.shared.applicationState != .active, requestPriorityCallIfNeeded() {
            // 由系统来电回调决定是否需要长音通知。
        } else {
            routeAlarmAudio()
        }
        applyIdleTimer()
    }

    /// 每轮最多尝试一次系统来电；不强制系统显示全屏，不让普通铃声叠加。
    @discardableResult
    private func requestPriorityCallIfNeeded() -> Bool {
        guard isAlarming, !alarmIsTest, settings.callStyleAlert, !callRequestedForAlarm else { return false }
        // CallKit cannot play audio imported into Library/Sounds. For an audible custom choice,
        // prefer its real sound via the local notification path rather than an incorrect ringtone.
        guard !settings.ringEnabled || !ringtone.isCustom else { return false }
        callRequestedForAlarm = true
        AlarmPlayer.shared.stopTone()
        systemRingTask?.cancel()
        systemRingTask = nil
        NotificationService.shared.cancel(id: "dingbo.end")
        let callerName = "盯播 · 直播已结束"
        return CallAlarm.shared.reportIncoming(callerName: callerName, ring: settings.ringEnabled)
    }

    /// 如果提醒开始于盯播前台，之后用户切去其他 App，仍优先尝试系统来电。
    func handleBackground() {
        stopRingtonePreview()
        guard isAlarming else { return }
        AlarmPlayer.shared.stopTone()
        if !CallAlarm.shared.isRinging, !requestPriorityCallIfNeeded() {
            beginNotificationRinging()
        }
    }

    /// 前台持续播放所选铃声；后台使用所选通知音作为备用路径。
    private func routeAlarmAudio(delayFirst: Bool = false) {
        guard isAlarming, !CallAlarm.shared.isRinging else { return }
        if UIApplication.shared.applicationState == .active {
            systemRingTask?.cancel()
            systemRingTask = nil
            NotificationService.shared.cancel(id: "dingbo.end")
            if settings.ringEnabled {
                if !AlarmPlayer.shared.playTone(ringtone) { beginNotificationRinging(delayFirst: delayFirst) }
            } else {
                AlarmPlayer.shared.stopTone()
            }
        } else {
            beginNotificationRinging(delayFirst: delayFirst)
        }
    }

    /// 使用所选铃声通知；宿主仍运行时按铃声长度间隔重发。已开始的系统声音由 iOS 控制。
    private func beginNotificationRinging(delayFirst: Bool = false) {
        guard isAlarming, systemRingTask == nil else { return }
        let title = alarmNotificationTitle
        let body = alarmNotificationBody
        if !settings.ringEnabled {
            NotificationService.shared.post(id: "dingbo.end", title: title, body: body, ring: false)
        }
        systemRingTask = Task { @MainActor [weak self] in
            if delayFirst { try? await Task.sleep(nanoseconds: 1_000_000_000) }
            while !Task.isCancelled {
                guard let self, self.isAlarming else { return }
                // 来电期间只允许 CallKit 发声，避免系统铃声叠加。
                if self.settings.ringEnabled && !CallAlarm.shared.isRinging {
                    NotificationService.shared.post(id: "dingbo.end", title: title, body: body, ring: true, soundName: self.ringtone.fileName)
                }
                try? await Task.sleep(nanoseconds: UInt64(max(12, min(30, self.ringtone.duration + 1)) * 1_000_000_000))
            }
        }
    }

    /// 停止响铃；真实的盯播提醒停止后会自动结束本轮盯播
    func stopAlarm() {
        guard isAlarming else { return }
        CallAlarm.shared.dismiss()
        let wasTest = alarmIsTest
        isAlarming = false
        alarmStartedAt = nil
        alarmIsTest = false
        callRequestedForAlarm = false
        systemRingTask?.cancel()
        systemRingTask = nil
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

    // MARK: - 铃声选择

    /// 从系统文件选择器导入后转换为通知可播放的 PCM 文件；失败不改变当前选择。
    func importRingtone(from url: URL) async {
        guard !isAlarming, !importingRingtone else { return }
        stopRingtonePreview()
        importingRingtone = true
        defer { importingRingtone = false }
        do {
            let choice = try await Task.detached(priority: .userInitiated) {
                try RingtoneLibrary.importAudio(url)
            }.value
            guard !isAlarming else { RingtoneLibrary.remove(choice); return }
            let old = ringtone
            RingtoneLibrary.save(choice)
            ringtone = choice
            RingtoneLibrary.remove(old)
            showBanner("已选择：\(choice.name)")
        } catch {
            showBanner("导入失败：\(error.localizedDescription)")
        }
    }

    func restoreDefaultRingtone() {
        guard !isAlarming, !importingRingtone else { return }
        stopRingtonePreview()
        let old = ringtone
        RingtoneLibrary.save(.reflection)
        ringtone = .reflection
        RingtoneLibrary.remove(old)
        showBanner("已恢复倒影")
    }

    /// 再次点击停止；最多试听前十秒，不发送通知。
    func previewRingtone() {
        guard !isAlarming, !importingRingtone else { return }
        if isPreviewingRingtone { stopRingtonePreview(); return }
        if AlarmPlayer.shared.playTone(ringtone, preview: true) {
            isPreviewingRingtone = true
            let seconds = min(10.1, ringtone.duration)
            previewStopTask = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
                guard !Task.isCancelled, let self, !self.isAlarming else { return }
                self.stopRingtonePreview()
            }
        } else { showBanner("无法播放，请检查音量") }
    }

    func stopRingtonePreview() {
        previewStopTask?.cancel()
        previewStopTask = nil
        guard isPreviewingRingtone else { return }
        isPreviewingRingtone = false
        AlarmPlayer.shared.stopTone()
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
        openURL(parsed.urlString, platform: parsed.platform)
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
        openURL(room.urlString, platform: room.platform)
    }

    /// 盯播中：切回直播间
    func returnToRoom() {
        if let room = activeRoom {
            openURL(room.urlString, platform: room.platform)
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

    private func openURL(_ string: String, platform: Platform) {
        guard let url = URL(string: string), ["https", "http"].contains(url.scheme?.lowercased() ?? "") else { return }
        roomOpenTask?.cancel()
        guard platform == .xiaohongshu, LinkParser.isXiaohongshuURL(url) else {
            UIApplication.shared.open(url)
            return
        }
        roomOpenTask = Task { @MainActor [weak self] in
            // 第一优先：分享链接直接进入已安装的 App，不先打开浏览器。
            var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
            components?.scheme = "https"
            let nativeURL = components?.url ?? url
            if await UIApplication.shared.open(nativeURL, options: [.universalLinksOnly: true]) { return }
            guard !Task.isCancelled else { return }
            // 短链（xhslink.com）先尝试解析公开 HTTP 跳转，确保目标仍为小红书域名。
            if let resolved = await XHSLinkResolver.resolve(nativeURL), resolved != nativeURL {
                guard !Task.isCancelled else { return }
                if await UIApplication.shared.open(resolved, options: [.universalLinksOnly: true]) { return }
            }
            guard !Task.isCancelled, UIApplication.shared.applicationState == .active else { return }
            self?.showBanner("该链接暂不支持原生直达，正在打开网页")
            _ = await UIApplication.shared.open(url)
        }
    }

    // MARK: - 前台 / 计时器

    func handleForeground() {
        installRevision += 1
        if CallAlarm.shared.isRinging {
            // 回到前台时先收起系统来电界面，再由通知接续提示。
            CallAlarm.shared.dismiss()
            if isAlarming { routeAlarmAudio(delayFirst: true) }
        }
        if monitoring { AlarmPlayer.shared.startKeepAlive() }
        if isAlarming { routeAlarmAudio() }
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

